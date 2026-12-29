"""Adapters integrating Members 1–3 CV, Depth, and RL pipelines.

Source branches audited:
- Member 1 (`origin/main:ObjectDetection/`):
  - `yolo26n.pt` (general detection, conf=0.25, imgsz=640)
  - Optional custom pothole model (`runs/.../pothole_yolo26n/weights/best.pt`)
- Member 2 (`origin/member-2-vision:depth_estimation/`):
  - `depth-anything/Depth-Anything-V2-Small-hf` (relative depth, median bbox depth)
- Member 3 (`origin/main:ReinforcementLearning/`):
  - `NavigationEnv` 8-float observation:
    `[front, front_left, front_right, left, right, goal_sin, goal_cos, goal_distance]`
  - Discrete(4) actions: `0=FORWARD, 1=LEFT, 2=RIGHT, 3=STOP`
  - Optional PPO checkpoint (`ppo_navigation_v2.zip` / `ppo_random_navigation.zip`)

Important:
- Heavy ML packages (`torch`, `ultralytics`, `transformers`, `stable-baselines3`)
  are imported lazily only when `AI_ENGINE=real`, keeping `AI_ENGINE=dummy` and
  API unit tests fast and lightweight.
- Depth Anything V2 outputs **relative** depth (not metric metres), so we never
  mislabel raw relative depth as `distance_m`.
"""

from dataclasses import dataclass
from pathlib import Path
from typing import Any, Optional, Protocol

from app.schemas.navigation import Direction, LocationContext


@dataclass(frozen=True)
class DetectionItem:
    """Normalized detection returned by Member 1's YOLO adapter."""

    label: str
    confidence: float
    bbox: tuple[int, int, int, int]  # (x1, y1, x2, y2)
    position: str  # "left" | "center" | "right"
    is_hazard: bool = False


class ObjectDetectorProtocol(Protocol):
    model_version: str

    def detect(self, image: Any) -> list[DetectionItem]: ...


class DepthEstimatorProtocol(Protocol):
    model_version: str

    def estimate_closeness(self, image: Any) -> Any: ...


class PolicyProtocol(Protocol):
    model_version: str

    def predict_action(
        self,
        observation: list[float],
        sector_closeness: dict[str, float],
    ) -> Direction: ...


# Action mapping matching Member 3's ReinforcementLearning/environment.py
RL_ACTION_TO_DIRECTION: dict[int, Direction] = {
    0: Direction.FORWARD,
    1: Direction.LEFT,
    2: Direction.RIGHT,
    3: Direction.STOP,
}

# Exact 5 obstacle sectors expected by Member 3's NavigationEnv observation vector.
SECTOR_ORDER: tuple[str, ...] = (
    "front",
    "front_left",
    "front_right",
    "left",
    "right",
)

HAZARD_LABELS = {"pothole", "pit", "hole", "stairs", "staircase", "curb"}


def resolve_device(preferred: str = "auto") -> str:
    """Resolve PyTorch/Ultralytics device cleanly across Windows/macOS/Linux."""
    norm = preferred.strip().lower()
    if norm and norm != "auto":
        return norm
    try:
        import torch

        if torch.cuda.is_available():
            return "cuda"
        if hasattr(torch.backends, "mps") and torch.backends.mps.is_available():
            return "mps"
    except ImportError:
        pass
    return "cpu"


def bbox_horizontal_position(x1: int, x2: int, image_width: int) -> str:
    """Classify a bounding box center as left, center, or right."""
    if image_width <= 0:
        return "center"
    center_x = (x1 + x2) / 2.0
    ratio = center_x / float(image_width)
    if ratio < 1.0 / 3.0:
        return "left"
    if ratio > 2.0 / 3.0:
        return "right"
    return "center"


def get_object_closeness(
    closeness_map: Any,
    x1: int,
    y1: int,
    x2: int,
    y2: int,
) -> Optional[float]:
    """Safe median region closeness adapted from Member 2's `get_object_depth`.

    Expects `closeness_map` as a 2D array normalized to `[0.0, 1.0]` where
    `1.0` is closest and `0.0` is farthest. Clamps bounds to prevent empty/bad slices.
    """
    import numpy as np

    if closeness_map is None or getattr(closeness_map, "ndim", 0) != 2:
        return None
    height, width = closeness_map.shape
    cx1 = max(0, min(int(x1), width))
    cx2 = max(0, min(int(x2), width))
    cy1 = max(0, min(int(y1), height))
    cy2 = max(0, min(int(y2), height))
    if cx2 <= cx1 or cy2 <= cy1:
        return None
    region = closeness_map[cy1:cy2, cx1:cx2]
    if region.size == 0:
        return None
    value = float(np.median(region))
    if not np.isfinite(value):
        return None
    return max(0.0, min(1.0, value))


def compute_sector_closeness(closeness_map: Any) -> dict[str, float]:
    """Compute relative closeness `[0..1]` for Member 3's 5 directional sectors.

    Uses the lower-center walking corridor (`40%..95%` height) so sky/buildings
    overhead do not trigger false obstacle stops.
    """
    import numpy as np

    if closeness_map is None or getattr(closeness_map, "ndim", 0) != 2:
        return {sector: 0.0 for sector in SECTOR_ORDER}

    h, w = closeness_map.shape
    y1 = int(h * 0.40)
    y2 = max(y1 + 1, int(h * 0.95))

    slices = {
        "left": (0, max(1, int(w * 0.22))),
        "front_left": (int(w * 0.18), max(int(w * 0.18) + 1, int(w * 0.42))),
        "front": (int(w * 0.35), max(int(w * 0.35) + 1, int(w * 0.65))),
        "front_right": (int(w * 0.58), max(int(w * 0.58) + 1, int(w * 0.82))),
        "right": (int(w * 0.78), max(int(w * 0.78) + 1, w)),
    }

    result: dict[str, float] = {}
    for sector in SECTOR_ORDER:
        x1, x2 = slices[sector]
        region = closeness_map[y1:y2, x1:x2]
        if region.size == 0:
            result[sector] = 0.0
            continue
        # 85th percentile captures prominent nearby obstacles without single-pixel noise.
        val = float(np.percentile(region, 85))
        result[sector] = max(0.0, min(1.0, val)) if np.isfinite(val) else 0.0
    return result


def build_rl_observation(
    sector_closeness: dict[str, float],
    location: Optional[LocationContext] = None,
) -> list[float]:
    """Build Member 3's exact 8-float `NavigationEnv` observation vector.

    - Obstacle distances `[0..10]` (10 = clear, 0 = blocked) derived from
      normalized closeness `[0..1]`: `distance = 10 * (1 - closeness)`.
    - Relative goal vector defaults to straight ahead (`sin=0, cos=1, dist=5`)
      when no relative destination vector is supplied by the route layer yet.
    """
    distances = [
        round(max(0.0, min(10.0, 10.0 * (1.0 - sector_closeness.get(sector, 0.0)))), 3)
        for sector in SECTOR_ORDER
    ]
    goal_sin = 0.0
    goal_cos = 1.0
    goal_distance = 5.0 if location is not None else 10.0
    return distances + [goal_sin, goal_cos, goal_distance]


class YoloObjectDetectorAdapter:
    """Member 1 adapter loading `yolo26n.pt` + optional custom pothole `best.pt`."""

    def __init__(
        self,
        model_path: str = "yolo26n.pt",
        pothole_model_path: str = "",
        confidence: float = 0.25,
        device: str = "auto",
    ) -> None:
        try:
            from ultralytics import YOLO
        except ImportError as exc:
            raise RuntimeError(
                "ultralytics is required for AI_ENGINE=real. "
                "Install backend/requirements-ai.txt."
            ) from exc

        self.device = resolve_device(device)
        self.confidence = confidence
        self._model = YOLO(model_path)
        self._pothole_model = None
        version_parts = [Path(model_path).stem]

        if pothole_model_path and Path(pothole_model_path).is_file():
            self._pothole_model = YOLO(pothole_model_path)
            version_parts.append(f"pothole:{Path(pothole_model_path).stem}")

        self.model_version = "+".join(version_parts)

    def _run_model(self, model: Any, image: Any, *, force_hazard: bool = False) -> list[DetectionItem]:
        width = getattr(image, "width", 0)
        results = model.predict(
            source=image,
            imgsz=640,
            conf=self.confidence,
            device=self.device,
            verbose=False,
        )
        items: list[DetectionItem] = []
        for result in results:
            names = getattr(result, "names", getattr(model, "names", {}))
            for box in getattr(result, "boxes", []):
                class_id = int(box.cls[0])
                conf = float(box.conf[0])
                label = str(names.get(class_id, class_id))
                x1, y1, x2, y2 = (int(v) for v in box.xyxy[0])
                items.append(
                    DetectionItem(
                        label=label,
                        confidence=max(0.0, min(1.0, conf)),
                        bbox=(x1, y1, x2, y2),
                        position=bbox_horizontal_position(x1, x2, width),
                        is_hazard=force_hazard or label.lower() in HAZARD_LABELS,
                    )
                )
        return items

    def detect(self, image: Any) -> list[DetectionItem]:
        detections = self._run_model(self._model, image)
        if self._pothole_model is not None:
            detections.extend(
                self._run_model(self._pothole_model, image, force_hazard=True)
            )
        detections.sort(key=lambda d: d.confidence, reverse=True)
        return detections


class DepthAnythingV2Adapter:
    """Member 2 adapter wrapping `depth-anything/Depth-Anything-V2-Small-hf`."""

    def __init__(
        self,
        model_name: str = "depth-anything/Depth-Anything-V2-Small-hf",
        device: str = "auto",
    ) -> None:
        try:
            import torch
            from transformers import AutoImageProcessor, AutoModelForDepthEstimation
        except ImportError as exc:
            raise RuntimeError(
                "torch and transformers are required for AI_ENGINE=real. "
                "Install backend/requirements-ai.txt."
            ) from exc

        self._torch = torch
        self.device = resolve_device(device)
        self._processor = AutoImageProcessor.from_pretrained(model_name)
        self._model = AutoModelForDepthEstimation.from_pretrained(model_name).to(
            self.device
        )
        self._model.eval()
        self.model_version = model_name.split("/")[-1]

    def estimate_closeness(self, image: Any) -> Any:
        import numpy as np
        import torch.nn.functional as F

        inputs = self._processor(images=image, return_tensors="pt")
        inputs = {k: v.to(self.device) for k, v in inputs.items()}
        with self._torch.no_grad():
            outputs = self._model(**inputs)

        prediction = F.interpolate(
            outputs.predicted_depth.unsqueeze(1),
            size=(image.height, image.width),
            mode="bicubic",
            align_corners=False,
        )
        depth = prediction.squeeze().cpu().numpy()
        d_min = float(np.min(depth))
        d_max = float(np.max(depth))
        if not np.isfinite(d_min) or not np.isfinite(d_max) or d_max - d_min < 1e-8:
            return np.zeros((image.height, image.width), dtype=np.float32)

        # Depth Anything V2 relative inverse depth: higher value => closer surface.
        normalized = (depth - d_min) / (d_max - d_min)
        return np.clip(normalized, 0.0, 1.0).astype(np.float32)


class PpoPolicyAdapter:
    """Member 3 adapter loading a trained Stable-Baselines3 PPO `.zip` model.

    If `model_path` is empty or missing on disk, falls back transparently to a
    conservative deterministic rule policy over the real Member 1+2 sectors.
    """

    def __init__(
        self,
        model_path: str = "",
        close_threshold: float = 0.78,
    ) -> None:
        self.close_threshold = close_threshold
        self._model = None
        if model_path and Path(model_path).is_file():
            try:
                from stable_baselines3 import PPO
            except ImportError as exc:
                raise RuntimeError(
                    "stable-baselines3 is required to load RL_MODEL_PATH. "
                    "Install backend/requirements-ai.txt."
                ) from exc
            self._model = PPO.load(model_path)
            self.model_version = Path(model_path).stem
        else:
            self.model_version = "rules-fallback(no-rl-zip)"

    def predict_action(
        self,
        observation: list[float],
        sector_closeness: dict[str, float],
    ) -> Direction:
        if self._model is not None:
            import numpy as np

            obs_array = np.array(observation, dtype=np.float32)
            action, _ = self._model.predict(obs_array, deterministic=True)
            return RL_ACTION_TO_DIRECTION.get(int(action), Direction.STOP)

        # Honest fallback when Member 3's ppo_navigation_v2.zip hasn't been shared yet.
        front = sector_closeness.get("front", 0.0)
        left_block = max(
            sector_closeness.get("left", 0.0),
            sector_closeness.get("front_left", 0.0),
        )
        right_block = max(
            sector_closeness.get("right", 0.0),
            sector_closeness.get("front_right", 0.0),
        )
        if front >= self.close_threshold:
            if left_block < self.close_threshold and left_block <= right_block:
                return Direction.LEFT
            if right_block < self.close_threshold:
                return Direction.RIGHT
            return Direction.STOP
        return Direction.FORWARD

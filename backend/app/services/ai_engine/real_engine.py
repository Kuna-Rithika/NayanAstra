"""Integrated Vision + Depth + RL navigation engine (Members 1–3).

Combines:
1. Member 1 (`origin/main:ObjectDetection/`): YOLO object & optional pothole detection
2. Member 2 (`origin/member-2-vision:depth_estimation/`): Depth Anything V2 relative depth
3. Member 3 (`origin/main:ReinforcementLearning/`): PPO policy (or transparent sector
   fallback when `ppo_navigation_v2.zip` has not been dropped into `backend/models/`)
4. Safety guardrail: critically close center obstacles/hazards force `STOP`.

Activate with `AI_ENGINE=real` after installing `backend/requirements-ai.txt`.
"""

from io import BytesIO
from typing import Optional

from app.schemas.navigation import (
    SPOKEN_INSTRUCTIONS,
    DetectedObstacle,
    Direction,
    FrameInfo,
    LocationContext,
    NavigationResponse,
)
from app.services.ai_engine.base import NavigationEngine
from app.services.ai_engine.team_adapters import (
    DepthAnythingV2Adapter,
    DepthEstimatorProtocol,
    DetectionItem,
    ObjectDetectorProtocol,
    PolicyProtocol,
    PpoPolicyAdapter,
    YoloObjectDetectorAdapter,
    build_rl_observation,
    compute_sector_closeness,
    get_object_closeness,
)


class RealNavigationEngine(NavigationEngine):
    """Production pipeline wiring Members 1–3 modules into NavAstra's API contract."""

    engine_name = "real"

    def __init__(
        self,
        *,
        yolo_model_path: str = "yolo26n.pt",
        pothole_model_path: str = "",
        depth_model_name: str = "depth-anything/Depth-Anything-V2-Small-hf",
        rl_model_path: str = "",
        device: str = "auto",
        yolo_confidence: float = 0.25,
        close_obstacle_threshold: float = 0.78,
        detector: Optional[ObjectDetectorProtocol] = None,
        depth_estimator: Optional[DepthEstimatorProtocol] = None,
        policy: Optional[PolicyProtocol] = None,
    ) -> None:
        self.close_obstacle_threshold = close_obstacle_threshold
        self._detector = detector or YoloObjectDetectorAdapter(
            model_path=yolo_model_path,
            pothole_model_path=pothole_model_path,
            confidence=yolo_confidence,
            device=device,
        )
        self._depth = depth_estimator or DepthAnythingV2Adapter(
            model_name=depth_model_name,
            device=device,
        )
        self._policy = policy or PpoPolicyAdapter(
            model_path=rl_model_path,
            close_threshold=close_obstacle_threshold,
        )
        self.model_version = (
            f"{self._detector.model_version}"
            f"|{self._depth.model_version}"
            f"|{self._policy.model_version}"
        )

    def _decode_image(self, image_bytes: bytes):
        from PIL import Image

        return Image.open(BytesIO(image_bytes)).convert("RGB")

    def _build_obstacles(
        self,
        detections: list[DetectionItem],
        closeness_map,
    ) -> tuple[list[DetectedObstacle], bool, Optional[str]]:
        obstacles: list[DetectedObstacle] = []
        critical_center_hazard = False
        closest_label: Optional[str] = None
        highest_closeness = -1.0

        for det in detections[:10]:
            x1, y1, x2, y2 = det.bbox
            closeness = get_object_closeness(closeness_map, x1, y1, x2, y2)
            # Member 2's Depth Anything V2 outputs relative depth (NOT metric metres),
            # so `distance_m` is intentionally left None until calibrated.
            obstacles.append(
                DetectedObstacle(
                    label=det.label,
                    confidence=round(det.confidence, 3),
                    distance_m=None,
                    position=det.position,
                )
            )
            if det.position == "center" and closeness is not None:
                if closeness > highest_closeness:
                    highest_closeness = closeness
                    closest_label = det.label
                hazard_limit = (
                    self.close_obstacle_threshold - 0.10
                    if det.is_hazard
                    else self.close_obstacle_threshold
                )
                if closeness >= hazard_limit:
                    critical_center_hazard = True
        return obstacles, critical_center_hazard, closest_label

    def predict(
        self,
        *,
        image_bytes: Optional[bytes] = None,
        frame_info: Optional[FrameInfo] = None,
        location: Optional[LocationContext] = None,
        voice_command: Optional[str] = None,
        session_id: Optional[str] = None,
    ) -> NavigationResponse:
        # Without a camera frame, never invent a safe forward command.
        if not image_bytes:
            return NavigationResponse(
                direction=Direction.STOP,
                instruction=(
                    "No camera frame received. Please pause until live vision resumes."
                ),
                confidence=0.0,
                obstacles=[],
                distance_m=None,
                engine=self.engine_name,
                model_version=self.model_version,
                frame_received=False,
                frame_info=frame_info,
            )

        image = self._decode_image(image_bytes)
        detections = self._detector.detect(image)
        closeness_map = self._depth.estimate_closeness(image)
        sector_closeness = compute_sector_closeness(closeness_map)
        obstacles, critical_hazard, closest_label = self._build_obstacles(
            detections, closeness_map
        )

        observation = build_rl_observation(sector_closeness, location=location)
        direction = self._policy.predict_action(observation, sector_closeness)

        # Safety guardrail: critically close centered obstacle/pothole overrides RL.
        if critical_hazard:
            direction = Direction.STOP
            instruction = (
                f"Stop. {closest_label or 'Obstacle'} detected closely ahead."
            )
        else:
            instruction = SPOKEN_INSTRUCTIONS[direction]

        confidence = (
            max((o.confidence for o in obstacles), default=0.75)
            if direction == Direction.STOP
            else 0.80
        )

        return NavigationResponse(
            direction=direction,
            instruction=instruction,
            confidence=round(max(0.0, min(1.0, confidence)), 3),
            obstacles=obstacles,
            distance_m=None,
            engine=self.engine_name,
            model_version=self.model_version,
            frame_received=True,
            frame_info=frame_info,
        )

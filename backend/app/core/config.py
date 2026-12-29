"""Application settings loaded from .env and environment variables."""

from dataclasses import dataclass
import os
from pathlib import Path

from dotenv import load_dotenv

BACKEND_ROOT = Path(__file__).resolve().parents[2]
ENV_FILE = BACKEND_ROOT / ".env"

VALID_AI_ENGINES = {"dummy", "real"}
VALID_DUMMY_STRATEGIES = {"cycle", "random", "fixed"}
VALID_DIRECTIONS = {"FORWARD", "LEFT", "RIGHT", "STOP"}


def _parse_cors_origins(raw: str) -> tuple[str, ...]:
    origins = tuple(item.strip() for item in raw.split(",") if item.strip())
    return origins or ("*",)


def _parse_positive_int(raw: str, var_name: str) -> int:
    try:
        value = int(raw)
    except ValueError as exc:
        raise ValueError(f"{var_name} must be a positive integer, got '{raw}'.") from exc
    if value <= 0:
        raise ValueError(f"{var_name} must be greater than 0, got {value}.")
    return value


@dataclass(frozen=True)
class Settings:
    """Central runtime configuration for the NavAstra backend."""

    app_name: str = "NavAstra Backend"
    app_version: str = "0.1.0"
    api_prefix: str = "/api/v1"
    ai_engine: str = "dummy"
    dummy_strategy: str = "cycle"
    dummy_fixed_direction: str = "FORWARD"
    max_upload_size_mb: int = 10
    cors_origins: tuple[str, ...] = ("*",)
    yolo_model_path: str = "yolo26n.pt"
    pothole_model_path: str = ""
    depth_model_name: str = "depth-anything/Depth-Anything-V2-Small-hf"
    rl_model_path: str = ""
    ai_device: str = "auto"
    yolo_confidence: float = 0.25
    close_obstacle_threshold: float = 0.78

    def __post_init__(self) -> None:
        prefix = self.api_prefix.strip()
        if not prefix:
            prefix = "/api/v1"
        if not prefix.startswith("/"):
            prefix = f"/{prefix}"
        prefix = prefix.rstrip("/") or "/api"

        engine = self.ai_engine.strip().lower()
        strategy = self.dummy_strategy.strip().lower()
        fixed_dir = self.dummy_fixed_direction.strip().upper()

        if engine not in VALID_AI_ENGINES:
            raise ValueError(
                f"Invalid AI_ENGINE '{self.ai_engine}'. "
                f"Allowed values: {sorted(VALID_AI_ENGINES)}."
            )
        if strategy not in VALID_DUMMY_STRATEGIES:
            raise ValueError(
                f"Invalid DUMMY_STRATEGY '{self.dummy_strategy}'. "
                f"Allowed values: {sorted(VALID_DUMMY_STRATEGIES)}."
            )
        if fixed_dir not in VALID_DIRECTIONS:
            raise ValueError(
                f"Invalid DUMMY_FIXED_DIRECTION '{self.dummy_fixed_direction}'. "
                f"Allowed values: {sorted(VALID_DIRECTIONS)}."
            )
        if self.max_upload_size_mb <= 0:
            raise ValueError(
                f"MAX_UPLOAD_SIZE_MB must be greater than 0, got {self.max_upload_size_mb}."
            )
        if not (0.0 < self.yolo_confidence <= 1.0):
            raise ValueError(
                f"YOLO_CONFIDENCE must be in (0, 1], got {self.yolo_confidence}."
            )
        if not (0.0 < self.close_obstacle_threshold <= 1.0):
            raise ValueError(
                "CLOSE_OBSTACLE_THRESHOLD must be in (0, 1], "
                f"got {self.close_obstacle_threshold}."
            )

        object.__setattr__(self, "api_prefix", prefix)
        object.__setattr__(self, "ai_engine", engine)
        object.__setattr__(self, "dummy_strategy", strategy)
        object.__setattr__(self, "dummy_fixed_direction", fixed_dir)

    @property
    def max_upload_size_bytes(self) -> int:
        return self.max_upload_size_mb * 1024 * 1024


def get_settings(env_file: Path | None = ENV_FILE) -> Settings:
    """Load .env (if present, without overriding OS env vars) and read Settings."""
    if env_file is not None and env_file.is_file():
        load_dotenv(dotenv_path=env_file, override=False)

    return Settings(
        app_name=os.getenv("APP_NAME", "NavAstra Backend"),
        app_version=os.getenv("APP_VERSION", "0.1.0"),
        api_prefix=os.getenv("API_PREFIX", "/api/v1"),
        ai_engine=os.getenv("AI_ENGINE", "dummy"),
        dummy_strategy=os.getenv("DUMMY_STRATEGY", "cycle"),
        dummy_fixed_direction=os.getenv("DUMMY_FIXED_DIRECTION", "FORWARD"),
        max_upload_size_mb=_parse_positive_int(
            os.getenv("MAX_UPLOAD_SIZE_MB", "10"),
            "MAX_UPLOAD_SIZE_MB",
        ),
        cors_origins=_parse_cors_origins(os.getenv("CORS_ORIGINS", "*")),
        yolo_model_path=os.getenv("YOLO_MODEL_PATH", "yolo26n.pt"),
        pothole_model_path=os.getenv("POTHOLE_MODEL_PATH", ""),
        depth_model_name=os.getenv(
            "DEPTH_MODEL_NAME", "depth-anything/Depth-Anything-V2-Small-hf"
        ),
        rl_model_path=os.getenv("RL_MODEL_PATH", ""),
        ai_device=os.getenv("AI_DEVICE", "auto"),
        yolo_confidence=float(os.getenv("YOLO_CONFIDENCE", "0.25")),
        close_obstacle_threshold=float(os.getenv("CLOSE_OBSTACLE_THRESHOLD", "0.78")),
    )

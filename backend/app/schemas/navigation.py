"""Data contracts shared between Flutter and the FastAPI AI pipeline."""

from datetime import datetime, timezone
from enum import Enum
from typing import Optional

from pydantic import BaseModel, Field, model_validator


class Direction(str, Enum):
    """Allowed navigation commands returned to the mobile app."""

    FORWARD = "FORWARD"
    LEFT = "LEFT"
    RIGHT = "RIGHT"
    STOP = "STOP"


SPOKEN_INSTRUCTIONS: dict[Direction, str] = {
    Direction.FORWARD: "Path appears clear. Move forward carefully.",
    Direction.LEFT: "Please turn left.",
    Direction.RIGHT: "Please turn right.",
    Direction.STOP: "Stop. Obstacle detected ahead.",
}


class LocationContext(BaseModel):
    """Optional GPS and walking metadata sent by the Flutter app."""

    latitude: Optional[float] = Field(default=None, ge=-90, le=90)
    longitude: Optional[float] = Field(default=None, ge=-180, le=180)
    heading: Optional[float] = Field(default=None, ge=0, le=360)
    speed_mps: Optional[float] = Field(default=None, ge=0)

    @model_validator(mode="after")
    def validate_lat_lon_pair(self) -> "LocationContext":
        if (self.latitude is None) != (self.longitude is None):
            raise ValueError(
                "Both latitude and longitude must be provided together."
            )
        return self


class NavigationRequest(BaseModel):
    """JSON body for POST /api/v1/navigate (metadata-only / emulator mode)."""

    location: Optional[LocationContext] = None
    voice_command: Optional[str] = Field(default=None, max_length=200)
    session_id: Optional[str] = Field(default=None, max_length=100)


class DetectedObstacle(BaseModel):
    """Placeholder object structure for future YOLO / object-detection output."""

    label: str
    confidence: float = Field(ge=0.0, le=1.0)
    distance_m: Optional[float] = Field(default=None, ge=0.0)
    position: Optional[str] = Field(
        default=None, description="e.g., left, center, right"
    )


class FrameInfo(BaseModel):
    """Metadata about an uploaded camera frame."""

    filename: str
    content_type: str
    size_bytes: int = Field(ge=0)


class NavigationResponse(BaseModel):
    """Standard response returned by both dummy and future real AI engines."""

    direction: Direction
    instruction: str
    confidence: float = Field(ge=0.0, le=1.0)
    obstacles: list[DetectedObstacle] = Field(default_factory=list)
    distance_m: Optional[float] = Field(default=None, ge=0.0)
    engine: str
    model_version: str
    frame_received: bool = False
    perception_verified: bool = False
    frame_info: Optional[FrameInfo] = None
    timestamp: datetime = Field(default_factory=lambda: datetime.now(timezone.utc))


class HealthResponse(BaseModel):
    """Response schema for GET /health."""

    status: str
    app: str
    version: str
    engine: str


class EngineStatusResponse(BaseModel):
    """Response schema for GET /api/v1/status."""

    status: str
    engine: str
    dummy_strategy: Optional[str] = None
    available_directions: list[Direction] = Field(
        default_factory=lambda: list(Direction)
    )
    frame_endpoint: str
    json_endpoint: str

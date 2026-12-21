"""Service layer orchestrating navigation requests and the active AI engine."""

from typing import Optional

from app.schemas.navigation import (
    FrameInfo,
    LocationContext,
    NavigationRequest,
    NavigationResponse,
)
from app.services.ai_engine.base import NavigationEngine


class NavigationService:
    """Thin orchestration layer between FastAPI routes and the AI engine."""

    def __init__(self, engine: NavigationEngine) -> None:
        self.engine = engine

    def decide_from_metadata(self, payload: NavigationRequest) -> NavigationResponse:
        """Return a navigation decision from JSON metadata (no camera frame)."""
        return self.engine.predict(
            location=payload.location,
            voice_command=payload.voice_command,
            session_id=payload.session_id,
        )

    def decide_from_frame(
        self,
        *,
        image_bytes: bytes,
        frame_info: FrameInfo,
        location: Optional[LocationContext] = None,
        voice_command: Optional[str] = None,
        session_id: Optional[str] = None,
    ) -> NavigationResponse:
        """Return a navigation decision from an uploaded camera frame + context."""
        return self.engine.predict(
            image_bytes=image_bytes,
            frame_info=frame_info,
            location=location,
            voice_command=voice_command,
            session_id=session_id,
        )

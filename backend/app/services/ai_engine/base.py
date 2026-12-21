"""Abstract interface that every navigation AI engine must implement.

Why this exists:
    The FastAPI routes and Flutter app depend ONLY on this interface and the
    NavigationResponse schema. Later, when the real vision + RL pipeline is
    ready, you implement this class in real_engine.py without rewriting any
    API routes or mobile app code.
"""

from abc import ABC, abstractmethod
from typing import Optional

from app.schemas.navigation import (
    FrameInfo,
    LocationContext,
    NavigationResponse,
)


class NavigationEngine(ABC):
    """Base contract for decision-making navigation engines."""

    engine_name: str = "base"
    model_version: str = "0.0.0"

    @abstractmethod
    def predict(
        self,
        *,
        image_bytes: Optional[bytes] = None,
        frame_info: Optional[FrameInfo] = None,
        location: Optional[LocationContext] = None,
        voice_command: Optional[str] = None,
        session_id: Optional[str] = None,
    ) -> NavigationResponse:
        """Analyze optional camera frame + context and return a direction."""

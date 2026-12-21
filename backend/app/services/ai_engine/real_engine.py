"""Placeholder for the real Vision + Reinforcement Learning pipeline.

How teammates (Members 1–3) plug in their models later:
1. Load YOLO / object detector + depth estimator + RL policy in __init__().
2. Convert image_bytes -> image array (e.g., via OpenCV or Pillow).
3. Run detection + depth estimation + RL action selection.
4. Map the RL policy's chosen action to Direction (FORWARD/LEFT/RIGHT/STOP).
5. Return a NavigationResponse using the exact same fields as DummyNavigationEngine.
6. Set environment variable AI_ENGINE=real and restart uvicorn.
"""

from typing import Optional

from app.schemas.navigation import (
    FrameInfo,
    LocationContext,
    NavigationResponse,
)
from app.services.ai_engine.base import NavigationEngine


class RealNavigationEngine(NavigationEngine):
    """Unimplemented placeholder ready for future CV + RL model integration."""

    engine_name = "real"
    model_version = "unconfigured"

    def __init__(self) -> None:
        raise NotImplementedError(
            "RealNavigationEngine is not configured yet. "
            "Keep AI_ENGINE=dummy until the vision + RL models are integrated "
            "inside backend/app/services/ai_engine/real_engine.py."
        )

    def predict(
        self,
        *,
        image_bytes: Optional[bytes] = None,
        frame_info: Optional[FrameInfo] = None,
        location: Optional[LocationContext] = None,
        voice_command: Optional[str] = None,
        session_id: Optional[str] = None,
    ) -> NavigationResponse:
        raise NotImplementedError("Real AI pipeline has not been connected yet.")

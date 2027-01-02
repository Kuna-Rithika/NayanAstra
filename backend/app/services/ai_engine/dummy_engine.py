"""Dummy AI navigation engine for development and end-to-end integration.

Returns FORWARD, LEFT, RIGHT, or STOP using one of three strategies:
- cycle (default): deterministically rotates through all 4 directions per
  session_id so concurrent clients do not interleave each other's sequence.
- random: picks a direction randomly.
- fixed: always returns DUMMY_FIXED_DIRECTION.

Note: per-session cycle state is kept in memory for local testing only.
"""

from collections import OrderedDict
import random
import threading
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

_DIRECTION_SEQUENCE: tuple[Direction, ...] = (
    Direction.FORWARD,
    Direction.LEFT,
    Direction.RIGHT,
    Direction.STOP,
)
_VALID_STRATEGIES = {"cycle", "random", "fixed"}
_DEFAULT_SESSION_KEY = "__default__"
_MAX_TRACKED_SESSIONS = 1000


class DummyNavigationEngine(NavigationEngine):
    """Safe, dependency-free dummy engine returning FORWARD/LEFT/RIGHT/STOP."""

    engine_name = "dummy"
    model_version = "dummy-v1"

    def __init__(
        self,
        strategy: str = "cycle",
        fixed_direction: str = "FORWARD",
    ) -> None:
        normalized_strategy = strategy.strip().lower()
        if normalized_strategy not in _VALID_STRATEGIES:
            raise ValueError(
                f"Invalid dummy strategy '{strategy}'. "
                f"Allowed values: {sorted(_VALID_STRATEGIES)}."
            )
        self.strategy = normalized_strategy
        self.fixed_direction = self._parse_direction(fixed_direction)
        self._session_indices: OrderedDict[str, int] = OrderedDict()
        self._lock = threading.Lock()

    @staticmethod
    def _parse_direction(value: str) -> Direction:
        try:
            return Direction(value.strip().upper())
        except ValueError as exc:
            allowed = [d.value for d in _DIRECTION_SEQUENCE]
            raise ValueError(
                f"Invalid fixed direction '{value}'. Allowed values: {allowed}."
            ) from exc

    def _next_direction(self, session_id: Optional[str]) -> Direction:
        if self.strategy == "fixed":
            return self.fixed_direction
        if self.strategy == "random":
            return random.choice(_DIRECTION_SEQUENCE)
        key = session_id or _DEFAULT_SESSION_KEY
        with self._lock:
            index = self._session_indices.get(key, 0)
            direction = _DIRECTION_SEQUENCE[index]
            self._session_indices[key] = (index + 1) % len(_DIRECTION_SEQUENCE)
            self._session_indices.move_to_end(key)
            while len(self._session_indices) > _MAX_TRACKED_SESSIONS:
                self._session_indices.popitem(last=False)
            return direction

    def predict(
        self,
        *,
        image_bytes: Optional[bytes] = None,
        frame_info: Optional[FrameInfo] = None,
        location: Optional[LocationContext] = None,
        voice_command: Optional[str] = None,
        session_id: Optional[str] = None,
    ) -> NavigationResponse:
        direction = self._next_direction(session_id)
        obstacles: list[DetectedObstacle] = []
        distance_m: Optional[float] = None

        if direction == Direction.STOP:
            obstacles.append(
                DetectedObstacle(
                    label="simulated_obstacle",
                    confidence=0.90,
                    distance_m=1.2,
                    position="center",
                )
            )
            distance_m = 1.2

        return NavigationResponse(
            direction=direction,
            instruction=SPOKEN_INSTRUCTIONS[direction],
            confidence=0.85,
            obstacles=obstacles,
            distance_m=distance_m,
            engine=self.engine_name,
            model_version=self.model_version,
            frame_received=image_bytes is not None,
            perception_verified=False,
            frame_info=frame_info,
        )

"""Unit and API tests for the integrated Members 1–3 RealNavigationEngine."""

from fastapi.testclient import TestClient
import pytest

from app.core.config import Settings
from app.main import create_app
from app.schemas.navigation import Direction, LocationContext
from app.services.ai_engine.real_engine import RealNavigationEngine
from app.services.ai_engine.team_adapters import (
    DetectionItem,
    PpoPolicyAdapter,
    RL_ACTION_TO_DIRECTION,
    bbox_horizontal_position,
    build_rl_observation,
)


TINY_JPEG = b"\xff\xd8\xff\xe0\x00\x10JFIF\x00\x01\x01\x00\x00\x01\x00\x01\x00\x00\xff\xd9"


class _FakeDetector:
    model_version = "fake-yolo26n"

    def __init__(self, detections: list[DetectionItem]) -> None:
        self._detections = detections

    def detect(self, image) -> list[DetectionItem]:
        return list(self._detections)


class _FakeDepth:
    model_version = "fake-depth-v2"

    def __init__(self, closeness_map: float = 0.2) -> None:
        self._closeness_map = closeness_map

    def estimate_closeness(self, image):
        return self._closeness_map


class _FakePolicy:
    model_version = "fake-ppo-v2"

    def __init__(self, action: Direction = Direction.LEFT) -> None:
        self._action = action
        self.last_obs: list[float] | None = None

    def predict_action(
        self,
        observation: list[float],
        sector_closeness: dict[str, float],
    ) -> Direction:
        self.last_obs = observation
        return self._action


def test_bbox_horizontal_position_splits_frame_in_thirds() -> None:
    assert bbox_horizontal_position(0, 100, 600) == "left"
    assert bbox_horizontal_position(250, 350, 600) == "center"
    assert bbox_horizontal_position(450, 580, 600) == "right"


def test_rl_action_mapping_matches_member_3_environment() -> None:
    assert RL_ACTION_TO_DIRECTION[0] == Direction.FORWARD
    assert RL_ACTION_TO_DIRECTION[1] == Direction.LEFT
    assert RL_ACTION_TO_DIRECTION[2] == Direction.RIGHT
    assert RL_ACTION_TO_DIRECTION[3] == Direction.STOP


def test_build_rl_observation_matches_member_3_8_float_space() -> None:
    obs = build_rl_observation(
        {
            "front": 0.8,
            "front_left": 0.2,
            "front_right": 0.5,
            "left": 0.0,
            "right": 1.0,
        },
        location=LocationContext(latitude=17.73, longitude=83.32),
    )
    assert len(obs) == 8
    assert obs[0] == pytest.approx(2.0)  # front blocked -> distance 2
    assert obs[1] == pytest.approx(8.0)
    assert obs[2] == pytest.approx(5.0)
    assert obs[3] == pytest.approx(10.0)  # clear -> distance 10
    assert obs[4] == pytest.approx(0.0)
    assert obs[5] == pytest.approx(0.0)  # sin
    assert obs[6] == pytest.approx(1.0)  # cos
    assert obs[7] == pytest.approx(5.0)


def test_ppo_policy_adapter_falls_back_transparently_when_zip_missing() -> None:
    policy = PpoPolicyAdapter(model_path="", close_threshold=0.78)
    assert "rules-fallback" in policy.model_version

    assert (
        policy.predict_action(
            [1.0, 8.0, 8.0, 9.0, 9.0, 0.0, 1.0, 5.0],
            {"front": 0.9, "front_left": 0.1, "front_right": 0.3, "left": 0.1, "right": 0.2},
        )
        == Direction.LEFT
    )
    assert (
        policy.predict_action(
            [1.0, 1.0, 1.0, 1.0, 1.0, 0.0, 1.0, 5.0],
            {"front": 0.9, "front_left": 0.9, "front_right": 0.9, "left": 0.9, "right": 0.9},
        )
        == Direction.STOP
    )
    assert (
        policy.predict_action(
            [8.0, 8.0, 8.0, 8.0, 8.0, 0.0, 1.0, 5.0],
            {"front": 0.2, "front_left": 0.1, "front_right": 0.1, "left": 0.1, "right": 0.1},
        )
        == Direction.FORWARD
    )


def test_real_engine_without_image_forces_conservative_stop() -> None:
    engine = RealNavigationEngine(
        detector=_FakeDetector([]),
        depth_estimator=_FakeDepth(),
        policy=_FakePolicy(Direction.FORWARD),
    )
    res = engine.predict(image_bytes=None)
    assert res.direction == Direction.STOP
    assert res.frame_received is False
    assert res.engine == "real"


def test_real_engine_integrates_detector_depth_and_policy_and_safety_override(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    import app.services.ai_engine.real_engine as real_mod

    monkeypatch.setattr(real_mod, "compute_sector_closeness", lambda _: {
        "front": 0.2,
        "front_left": 0.1,
        "front_right": 0.1,
        "left": 0.1,
        "right": 0.1,
    })
    monkeypatch.setattr(real_mod, "get_object_closeness", lambda *_: 0.92)

    policy = _FakePolicy(Direction.FORWARD)
    engine = RealNavigationEngine(
        detector=_FakeDetector(
            [
                DetectionItem(
                    label="pothole",
                    confidence=0.88,
                    bbox=(200, 300, 400, 500),
                    position="center",
                    is_hazard=True,
                )
            ]
        ),
        depth_estimator=_FakeDepth(),
        policy=policy,
        close_obstacle_threshold=0.78,
    )
    monkeypatch.setattr(engine, "_decode_image", lambda _: object())

    res = engine.predict(
        image_bytes=TINY_JPEG,
        location=LocationContext(latitude=17.73, longitude=83.32),
    )
    assert res.direction == Direction.STOP  # safety guardrail overrides FORWARD!
    assert "pothole" in res.instruction.lower()
    assert res.obstacles[0].label == "pothole"
    assert res.obstacles[0].distance_m is None  # relative depth never faked as metres!
    assert res.model_version == "fake-yolo26n|fake-depth-v2|fake-ppo-v2"
    assert policy.last_obs is not None and len(policy.last_obs) == 8


def test_real_engine_settings_validation() -> None:
    with pytest.raises(ValueError, match="YOLO_CONFIDENCE"):
        Settings(yolo_confidence=0.0)
    with pytest.raises(ValueError, match="CLOSE_OBSTACLE_THRESHOLD"):
        Settings(close_obstacle_threshold=1.5)


def test_fastapi_frame_route_works_with_real_engine_instance(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    import app.services.ai_engine.real_engine as real_mod

    monkeypatch.setattr(real_mod, "compute_sector_closeness", lambda _: {
        "front": 0.1,
        "front_left": 0.1,
        "front_right": 0.1,
        "left": 0.1,
        "right": 0.1,
    })
    monkeypatch.setattr(real_mod, "get_object_closeness", lambda *_: 0.2)

    engine = RealNavigationEngine(
        detector=_FakeDetector([]),
        depth_estimator=_FakeDepth(),
        policy=_FakePolicy(Direction.RIGHT),
    )
    monkeypatch.setattr(engine, "_decode_image", lambda _: object())

    app = create_app(Settings(ai_engine="dummy"))
    app.state.navigation_service.engine = engine

    client = TestClient(app)
    resp = client.post(
        "/api/v1/navigate/frame",
        files={"image": ("frame.jpg", TINY_JPEG, "image/jpeg")},
        data={"latitude": "17.73", "longitude": "83.32", "session_id": "real-e2e"},
    )
    assert resp.status_code == 200
    body = resp.json()
    assert body["direction"] == "RIGHT"
    assert body["engine"] == "real"
    assert body["frame_received"] is True

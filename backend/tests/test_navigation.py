"""Automated API tests for the NavAstra FastAPI dummy backend."""

from pathlib import Path

from fastapi.testclient import TestClient
import pytest

from app.core.config import Settings, get_settings
from app.main import create_app


VALID_DIRECTIONS = {"FORWARD", "LEFT", "RIGHT", "STOP"}
TINY_JPEG = b"\xff\xd8\xff\xe0\x00\x10JFIF\x00\x01\x01\x00\x00\x01\x00\x01\x00\x00\xff\xd9"
TINY_PNG = b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR"
TINY_WEBP = b"RIFF\x12\x00\x00\x00WEBPVP8 "


def _make_client(**overrides) -> TestClient:
    settings = Settings(**overrides)
    return TestClient(create_app(settings))


def test_root_endpoint() -> None:
    client = _make_client()
    response = client.get("/")
    assert response.status_code == 200
    body = response.json()
    assert body["docs"] == "/docs"
    assert body["health"] == "/health"


def test_health_endpoint() -> None:
    client = _make_client(ai_engine="dummy")
    response = client.get("/health")
    assert response.status_code == 200
    body = response.json()
    assert body["status"] == "ok"
    assert body["engine"] == "dummy"


def test_status_endpoint() -> None:
    client = _make_client(ai_engine="dummy", dummy_strategy="cycle")
    response = client.get("/api/v1/status")
    assert response.status_code == 200
    body = response.json()
    assert body["status"] == "ready"
    assert body["engine"] == "dummy"
    assert body["dummy_strategy"] == "cycle"
    assert set(body["available_directions"]) == VALID_DIRECTIONS


def test_navigate_metadata_cycles_all_four_directions_and_stop_obstacle() -> None:
    client = _make_client(ai_engine="dummy", dummy_strategy="cycle")
    received = []
    stop_body = None
    for _ in range(4):
        response = client.post(
            "/api/v1/navigate",
            json={
                "location": {
                    "latitude": 17.3850,
                    "longitude": 78.4867,
                    "heading": 90.0,
                    "speed_mps": 1.1,
                },
                "voice_command": "start navigation",
                "session_id": "test-session-1",
            },
        )
        assert response.status_code == 200
        body = response.json()
        assert body["direction"] in VALID_DIRECTIONS
        assert body["instruction"]
        assert body["engine"] == "dummy"
        assert body["frame_received"] is False
        assert body["frame_info"] is None
        received.append(body["direction"])
        if body["direction"] == "STOP":
            stop_body = body

    assert received == ["FORWARD", "LEFT", "RIGHT", "STOP"]
    assert stop_body is not None
    assert len(stop_body["obstacles"]) == 1
    assert stop_body["distance_m"] == 1.2


def test_navigate_cycle_is_isolated_per_session() -> None:
    client = _make_client(ai_engine="dummy", dummy_strategy="cycle")
    a1 = client.post("/api/v1/navigate", json={"session_id": "session-a"}).json()["direction"]
    b1 = client.post("/api/v1/navigate", json={"session_id": "session-b"}).json()["direction"]
    a2 = client.post("/api/v1/navigate", json={"session_id": "session-a"}).json()["direction"]
    b2 = client.post("/api/v1/navigate", json={"session_id": "session-b"}).json()["direction"]
    assert (a1, a2) == ("FORWARD", "LEFT")
    assert (b1, b2) == ("FORWARD", "LEFT")


def test_navigate_fixed_strategy() -> None:
    client = _make_client(
        ai_engine="dummy",
        dummy_strategy="fixed",
        dummy_fixed_direction="LEFT",
    )
    response = client.post("/api/v1/navigate", json={})
    assert response.status_code == 200
    assert response.json()["direction"] == "LEFT"


def test_navigate_random_strategy_returns_valid_direction() -> None:
    client = _make_client(ai_engine="dummy", dummy_strategy="random")
    for _ in range(10):
        response = client.post("/api/v1/navigate", json={})
        assert response.status_code == 200
        assert response.json()["direction"] in VALID_DIRECTIONS


def test_navigate_rejects_partial_gps_and_out_of_range_bounds() -> None:
    client = _make_client()
    partial = client.post("/api/v1/navigate", json={"location": {"latitude": 17.38}})
    assert partial.status_code == 422

    out_of_range = client.post(
        "/api/v1/navigate",
        json={"location": {"latitude": 999.0, "longitude": 78.48}},
    )
    assert out_of_range.status_code == 422


def test_navigate_frame_accepts_valid_image_and_metadata() -> None:
    client = _make_client(ai_engine="dummy", dummy_strategy="cycle")
    response = client.post(
        "/api/v1/navigate/frame",
        files={"image": ("frame.jpg", TINY_JPEG, "image/jpeg")},
        data={
            "latitude": "17.3850",
            "longitude": "78.4867",
            "heading": "45.0",
            "speed_mps": "0.9",
            "session_id": "cam-test",
        },
    )
    assert response.status_code == 200
    body = response.json()
    assert body["direction"] == "FORWARD"
    assert body["frame_received"] is True
    assert body["frame_info"]["filename"] == "frame.jpg"
    assert body["frame_info"]["content_type"] == "image/jpeg"
    assert body["frame_info"]["size_bytes"] == len(TINY_JPEG)


def test_navigate_frame_accepts_png_octet_stream_and_webp() -> None:
    client = _make_client(ai_engine="dummy", dummy_strategy="cycle")
    png_res = client.post(
        "/api/v1/navigate/frame",
        files={"image": ("capture.png", TINY_PNG, "application/octet-stream")},
    )
    assert png_res.status_code == 200
    assert png_res.json()["frame_received"] is True
    assert png_res.json()["frame_info"]["content_type"] == "image/png"

    webp_res = client.post(
        "/api/v1/navigate/frame",
        files={"image": ("capture.webp", TINY_WEBP, "image/webp")},
    )
    assert webp_res.status_code == 200
    assert webp_res.json()["frame_received"] is True


def test_navigate_frame_sanitizes_path_traversal_filename() -> None:
    client = _make_client(ai_engine="dummy")
    response = client.post(
        "/api/v1/navigate/frame",
        files={"image": ("../../evil/frame.jpg", TINY_JPEG, "image/jpeg")},
    )
    assert response.status_code == 200
    assert response.json()["frame_info"]["filename"] == "frame.jpg"

    win_response = client.post(
        "/api/v1/navigate/frame",
        files={"image": (r"..\..\evil\frame.jpg", TINY_JPEG, "image/jpeg")},
    )
    assert win_response.status_code == 200
    assert win_response.json()["frame_info"]["filename"] == "frame.jpg"


def test_navigate_frame_rejects_spoofed_non_image_bytes() -> None:
    client = _make_client(ai_engine="dummy")
    response = client.post(
        "/api/v1/navigate/frame",
        files={"image": ("fake.jpg", b"not actually a jpeg", "image/jpeg")},
    )
    assert response.status_code == 400
    assert "valid JPEG, PNG, or WebP" in response.json()["detail"]


def test_navigate_frame_rejects_unsupported_file_type() -> None:
    client = _make_client(ai_engine="dummy")
    response = client.post(
        "/api/v1/navigate/frame",
        files={"image": ("notes.txt", b"hello", "text/plain")},
    )
    assert response.status_code == 400
    assert "Unsupported image type" in response.json()["detail"]


def test_navigate_frame_rejects_empty_file() -> None:
    client = _make_client(ai_engine="dummy")
    response = client.post(
        "/api/v1/navigate/frame",
        files={"image": ("empty.jpg", b"", "image/jpeg")},
    )
    assert response.status_code == 400
    assert "empty" in response.json()["detail"].lower()


def test_navigate_frame_rejects_oversized_file() -> None:
    client = _make_client(ai_engine="dummy", max_upload_size_mb=1)
    too_large = TINY_JPEG + (b"a" * (1024 * 1024 + 10))
    response = client.post(
        "/api/v1/navigate/frame",
        files={"image": ("big.jpg", too_large, "image/jpeg")},
    )
    assert response.status_code == 413


def test_navigate_frame_rejects_partial_gps_and_missing_image() -> None:
    client = _make_client()
    partial = client.post(
        "/api/v1/navigate/frame",
        files={"image": ("frame.jpg", TINY_JPEG, "image/jpeg")},
        data={"latitude": "17.38"},
    )
    assert partial.status_code == 422

    missing = client.post("/api/v1/navigate/frame", data={"session_id": "no-img"})
    assert missing.status_code == 422


def test_settings_validation_and_dynamic_env_loading(
    monkeypatch: pytest.MonkeyPatch,
    tmp_path: Path,
) -> None:
    env_file = tmp_path / ".env"
    env_file.write_text("DUMMY_STRATEGY=fixed\nDUMMY_FIXED_DIRECTION=RIGHT\n", encoding="utf-8")

    monkeypatch.delenv("DUMMY_STRATEGY", raising=False)
    monkeypatch.delenv("DUMMY_FIXED_DIRECTION", raising=False)
    loaded = get_settings(env_file=env_file)
    assert loaded.dummy_strategy == "fixed"
    assert loaded.dummy_fixed_direction == "RIGHT"

    # OS env var overrides .env value (override=False).
    monkeypatch.setenv("DUMMY_FIXED_DIRECTION", "STOP")
    overridden = get_settings(env_file=env_file)
    assert overridden.dummy_fixed_direction == "STOP"

    with pytest.raises(ValueError, match="AI_ENGINE"):
        Settings(ai_engine="yolo")
    with pytest.raises(ValueError, match="DUMMY_STRATEGY"):
        Settings(dummy_strategy="bogus")
    with pytest.raises(ValueError, match="DUMMY_FIXED_DIRECTION"):
        Settings(dummy_fixed_direction="UP")
    with pytest.raises(ValueError, match="MAX_UPLOAD_SIZE_MB"):
        Settings(max_upload_size_mb=0)

    monkeypatch.setenv("MAX_UPLOAD_SIZE_MB", "abc")
    with pytest.raises(ValueError, match="MAX_UPLOAD_SIZE_MB"):
        get_settings(env_file=None)


def test_real_engine_requires_ai_dependencies_when_uninstalled(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    import sys

    monkeypatch.setitem(sys.modules, "ultralytics", None)
    with pytest.raises(RuntimeError, match="requirements-ai.txt"):
        create_app(Settings(ai_engine="real"))


def test_api_prefix_normalization() -> None:
    assert Settings(api_prefix="api/v2/").api_prefix == "/api/v2"
    assert Settings(api_prefix="  /custom/// ").api_prefix == "/custom"
    assert Settings(api_prefix="").api_prefix == "/api/v1"


def test_dummy_session_cache_is_bounded() -> None:
    from app.services.ai_engine.dummy_engine import (
        DummyNavigationEngine,
        _MAX_TRACKED_SESSIONS,
    )

    engine = DummyNavigationEngine(strategy="cycle")
    for i in range(_MAX_TRACKED_SESSIONS + 50):
        engine.predict(session_id=f"s-{i}")
    assert len(engine._session_indices) == _MAX_TRACKED_SESSIONS

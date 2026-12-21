"""Navigation decision endpoints (JSON metadata + multipart camera frame)."""

import asyncio
from typing import Optional

from fastapi import APIRouter, File, Form, HTTPException, Request, UploadFile, status

from app.schemas.navigation import (
    EngineStatusResponse,
    LocationContext,
    NavigationRequest,
    NavigationResponse,
)
from app.services.ai_engine.dummy_engine import DummyNavigationEngine
from app.utils.image_utils import read_and_validate_image

router = APIRouter(tags=["Navigation"])


def _build_location_context(
    latitude: Optional[float],
    longitude: Optional[float],
    heading: Optional[float],
    speed_mps: Optional[float],
) -> Optional[LocationContext]:
    if all(v is None for v in (latitude, longitude, heading, speed_mps)):
        return None
    if (latitude is None) != (longitude is None):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Both latitude and longitude must be provided together.",
        )
    return LocationContext(
        latitude=latitude,
        longitude=longitude,
        heading=heading,
        speed_mps=speed_mps,
    )


@router.get("/status", response_model=EngineStatusResponse)
def engine_status(request: Request) -> EngineStatusResponse:
    """Report which AI engine is active and available navigation endpoints."""
    settings = request.app.state.settings
    engine = request.app.state.navigation_service.engine
    dummy_strategy = (
        engine.strategy if isinstance(engine, DummyNavigationEngine) else None
    )
    prefix = settings.api_prefix
    return EngineStatusResponse(
        status="ready",
        engine=engine.engine_name,
        dummy_strategy=dummy_strategy,
        frame_endpoint=f"{prefix}/navigate/frame",
        json_endpoint=f"{prefix}/navigate",
    )


@router.post("/navigate", response_model=NavigationResponse)
def navigate_metadata(
    payload: NavigationRequest,
    request: Request,
) -> NavigationResponse:
    """Return a navigation direction from JSON context (no camera required)."""
    service = request.app.state.navigation_service
    return service.decide_from_metadata(payload)


@router.post("/navigate/frame", response_model=NavigationResponse)
async def navigate_frame(
    request: Request,
    image: UploadFile = File(..., description="Camera frame (JPEG, PNG, or WebP)"),
    latitude: Optional[float] = Form(default=None, ge=-90, le=90),
    longitude: Optional[float] = Form(default=None, ge=-180, le=180),
    heading: Optional[float] = Form(default=None, ge=0, le=360),
    speed_mps: Optional[float] = Form(default=None, ge=0),
    voice_command: Optional[str] = Form(default=None, max_length=200),
    session_id: Optional[str] = Form(default=None, max_length=100),
) -> NavigationResponse:
    """Accept a camera frame + optional GPS/voice metadata and return a direction."""
    settings = request.app.state.settings
    service = request.app.state.navigation_service

    image_bytes, frame_info = await read_and_validate_image(
        image,
        max_size_bytes=settings.max_upload_size_bytes,
    )
    location = _build_location_context(latitude, longitude, heading, speed_mps)

    # Run inference off the event loop so future YOLO/RL models won't block async I/O.
    return await asyncio.to_thread(
        service.decide_from_frame,
        image_bytes=image_bytes,
        frame_info=frame_info,
        location=location,
        voice_command=voice_command,
        session_id=session_id,
    )

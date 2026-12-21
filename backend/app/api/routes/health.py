"""Health and readiness check endpoints."""

from fastapi import APIRouter, Request

from app.schemas.navigation import HealthResponse

router = APIRouter(tags=["Health"])


@router.get("/health", response_model=HealthResponse)
def health_check(request: Request) -> HealthResponse:
    """Quick check used by developers and the mobile app to verify server is up."""
    settings = request.app.state.settings
    service = request.app.state.navigation_service
    return HealthResponse(
        status="ok",
        app=settings.app_name,
        version=settings.app_version,
        engine=service.engine.engine_name,
    )

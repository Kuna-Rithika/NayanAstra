"""FastAPI application entry point for NavAstra."""

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.api.routes import health, navigation
from app.core.config import Settings, get_settings
from app.services.ai_engine.factory import create_navigation_engine
from app.services.navigation_service import NavigationService


def create_app(settings: Settings | None = None) -> FastAPI:
    """Build and configure the FastAPI application instance."""
    active_settings = settings or get_settings()
    engine = create_navigation_engine(active_settings)

    app = FastAPI(
        title=active_settings.app_name,
        version=active_settings.app_version,
        description=(
            "Backend API for NavAstra – Context-Aware Reinforcement Learning for "
            "Vision-Based Navigation Assistance for Visually Impaired Users."
        ),
    )

    app.state.settings = active_settings
    app.state.navigation_service = NavigationService(engine)

    app.add_middleware(
        CORSMiddleware,
        allow_origins=list(active_settings.cors_origins),
        allow_credentials=False,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    app.include_router(health.router)
    app.include_router(navigation.router, prefix=active_settings.api_prefix)

    @app.get("/", tags=["Root"])
    def root() -> dict[str, str]:
        return {
            "app": active_settings.app_name,
            "docs": "/docs",
            "health": "/health",
            "status": f"{active_settings.api_prefix}/status",
        }

    return app


app = create_app()

"""Factory that selects the active AI engine from settings."""

from app.core.config import Settings
from app.services.ai_engine.base import NavigationEngine
from app.services.ai_engine.dummy_engine import DummyNavigationEngine
from app.services.ai_engine.real_engine import RealNavigationEngine


def create_navigation_engine(settings: Settings) -> NavigationEngine:
    """Create the configured navigation engine instance."""
    if settings.ai_engine == "real":
        return RealNavigationEngine()
    if settings.ai_engine == "dummy":
        return DummyNavigationEngine(
            strategy=settings.dummy_strategy,
            fixed_direction=settings.dummy_fixed_direction,
        )
    raise ValueError(
        f"Unsupported AI_ENGINE '{settings.ai_engine}'. Use 'dummy' or 'real'."
    )

"""BazarSetu V3.0 API Package."""


def __getattr__(name: str):
    """Lazily expose FastAPI app so importing api.schemas works without cv2/torch."""
    if name == "app":
        from api.server import app

        return app
    raise AttributeError(f"module 'api' has no attribute {name!r}")


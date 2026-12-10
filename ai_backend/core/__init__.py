"""Core infrastructure modules for BazaarSetu AI Backend."""

from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from core.device import DEVICE_MGR as DEVICE_MGR
    from core.product_master import ProductMasterManager as ProductMasterManager

__all__ = ["DEVICE_MGR", "ProductMasterManager"]


def __getattr__(name: str):
    if name == "DEVICE_MGR":
        from core.device import DEVICE_MGR

        return DEVICE_MGR
    if name == "ProductMasterManager":
        from core.product_master import ProductMasterManager

        return ProductMasterManager
    raise AttributeError(f"module {__name__!r} has no attribute {name!r}")


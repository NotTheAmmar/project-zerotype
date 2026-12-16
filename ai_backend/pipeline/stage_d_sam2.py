"""
BazarSetu V3.0 - Stage D Fallback: Interactive SAM 2 Tap Refinement
Accepts single normalized (x, y) coordinate taps to refine intricate edges.
"""

from __future__ import annotations
import logging
import threading
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Optional, Sequence, Tuple
import cv2
import numpy as np
import torch

from config import CONFIG
from core.device import DEVICE_MGR

logger = logging.getLogger("BazarSetu.SAM2Refiner")


@dataclass
class RefinementResult:
    """Output produced by interactive segmentation refinement."""

    refined_mask: np.ndarray  # uint8 0-255 mask
    refined_cutout: np.ndarray  # 4-channel BGRA
    latency_ms: float
    method_used: str


class SAM2InteractiveRefiner:
    """
    Interactive keep/remove tap refiner backed by SAM 2.1 when available
    (local Kaggle input checkpoint or HuggingFace checkpoint) and OpenCV
    GrabCut mask-guided refinement as an offline/CPU fallback.
    """

    def __init__(self, device: Optional[torch.device] = None, weights_path: Optional[Path] = None):
        """Initialize predictor on target device with lazy or immediate weight loading."""
        self.device = device or DEVICE_MGR.get_device(0)
        self.weights_path = Path(weights_path or CONFIG.models.sam2_weights_path)
        self.predictor = None
        self._lock = threading.Lock()
        self._cached_image_key: Optional[str] = None
        self._init_predictor()

    def _init_predictor(self) -> None:
        """Load SAM2ImagePredictor from local weights or HuggingFace hub when CUDA is active."""
        allow_cpu = CONFIG.env.lower() == "sam2_cpu"
        if not DEVICE_MGR.has_cuda and not allow_cpu:
            self.predictor = None
            return

        try:
            from sam2.sam2_image_predictor import SAM2ImagePredictor

            if self.weights_path.exists():
                from sam2.build_sam import build_sam2

                logger.info("Loading local SAM 2 checkpoint from %s onto %s...", self.weights_path, self.device)
                model = build_sam2(CONFIG.models.sam2_config_name, str(self.weights_path), device=self.device)
                self.predictor = SAM2ImagePredictor(model)
            else:
                hf_model = CONFIG.models.sam2_hf_model_id
                logger.info("Loading SAM 2 predictor from HuggingFace '%s' onto %s...", hf_model, self.device)
                self.predictor = SAM2ImagePredictor.from_pretrained(hf_model, device=str(self.device))
            logger.info("SAM 2 Interactive Predictor ready.")
        except Exception as exc:
            logger.warning("Could not load SAM 2 (%s). GrabCut interactive fallback active.", exc)
            self.predictor = None

    def _refine_with_sam2(
        self,
        image_bgr: np.ndarray,
        pixel_points: Sequence[Tuple[int, int, bool]],
        cache_key: Optional[str],
    ) -> np.ndarray:
        """Run SAM2ImagePredictor using cached image embeddings when key matches."""
        coords = np.array([[px, py] for px, py, _ in pixel_points], dtype=np.float32)
        labels = np.array([1 if is_fg else 0 for _, _, is_fg in pixel_points], dtype=np.int32)

        with self._lock:
            if cache_key is None or cache_key != self._cached_image_key:
                image_rgb = cv2.cvtColor(image_bgr, cv2.COLOR_BGR2RGB)
                with torch.inference_mode():
                    self.predictor.set_image(image_rgb)
                self._cached_image_key = cache_key

            with torch.inference_mode():
                masks, _, _ = self.predictor.predict(
                    point_coords=coords,
                    point_labels=labels,
                    multimask_output=False,
                )

        refined = (np.asarray(masks[0]) > 0).astype(np.uint8) * 255
        return refined

    def _refine_with_grabcut(
        self,
        image_bgr: np.ndarray,
        current_mask: np.ndarray,
        pixel_points: Sequence[Tuple[int, int, bool]],
    ) -> np.ndarray:
        """Refine current binary mask using GrabCut seeded by current mask and tap strokes."""
        h, w = image_bgr.shape[:2]
        if current_mask is None or current_mask.shape[:2] != (h, w):
            base_mask = np.zeros((h, w), dtype=np.uint8)
        else:
            base_mask = current_mask.copy()

        gc_mask = np.where(base_mask > 127, cv2.GC_PR_FGD, cv2.GC_PR_BGD).astype(np.uint8)

        # GrabCut requires at least one foreground and one background sample in the trimap.
        if not np.any(gc_mask == cv2.GC_PR_BGD):
            border = max(2, int(min(h, w) * 0.03))
            gc_mask[:border, :] = cv2.GC_BGD
            gc_mask[-border:, :] = cv2.GC_BGD
        if not np.any(gc_mask == cv2.GC_PR_FGD) and not any(fg for _, _, fg in pixel_points):
            gc_mask[h // 4 : (3 * h) // 4, w // 4 : (3 * w) // 4] = cv2.GC_PR_FGD

        brush_radius = max(8, int(min(h, w) * 0.025))
        for px, py, is_fg in pixel_points:
            seed_val = int(cv2.GC_FGD if is_fg else cv2.GC_BGD)
            cv2.circle(gc_mask, (px, py), brush_radius, seed_val, thickness=-1)

        try:
            bgd_model = np.zeros((1, 65), np.float64)
            fgd_model = np.zeros((1, 65), np.float64)
            cv2.grabCut(image_bgr, gc_mask, None, bgd_model, fgd_model, 2, cv2.GC_INIT_WITH_MASK)
            refined = np.where(
                (gc_mask == cv2.GC_FGD) | (gc_mask == cv2.GC_PR_FGD),
                255,
                0,
            ).astype(np.uint8)
        except cv2.error:
            refined = base_mask
            for px, py, is_fg in pixel_points:
                cv2.circle(refined, (px, py), brush_radius, 255 if is_fg else 0, thickness=-1)

        refined = cv2.GaussianBlur(refined, (5, 5), 0)
        return np.where(refined > 127, 255, 0).astype(np.uint8)

    def refine_points(
        self,
        image_bgr: np.ndarray,
        current_mask: np.ndarray,
        points: Sequence[Tuple[float, float, bool]],
        cache_key: Optional[str] = None,
    ) -> RefinementResult:
        """
        Refine foreground segmentation from one or more normalized (x, y, is_foreground) pins.

        When SAM 2 is active, all pins are supplied jointly so the seller can iteratively
        add keep (+) and remove (-) pins until the cutout matches the craft.
        """
        h, w = image_bgr.shape[:2]
        start_time = time.perf_counter()

        pixel_points = [
            (
                int(np.clip(nx * w, 0, w - 1)),
                int(np.clip(ny * h, 0, h - 1)),
                bool(is_fg),
            )
            for nx, ny, is_fg in points
        ]

        if not pixel_points:
            refined_mask = (
                current_mask.copy()
                if current_mask is not None
                else np.full((h, w), 255, dtype=np.uint8)
            )
            method = "NO_OP_UNCHANGED"
        elif self.predictor is not None:
            refined_mask = self._refine_with_sam2(image_bgr, pixel_points, cache_key)
            method = "SAM2_FP16"
        else:
            refined_mask = self._refine_with_grabcut(image_bgr, current_mask, pixel_points)
            method = "GRABCUT_TAP_REFINEMENT"

        latency_ms = (time.perf_counter() - start_time) * 1000.0
        b, g, r = cv2.split(image_bgr)
        refined_cutout = cv2.merge([b, g, r, refined_mask])

        return RefinementResult(
            refined_mask=refined_mask,
            refined_cutout=refined_cutout,
            latency_ms=latency_ms,
            method_used=method,
        )

    def refine_tap(
        self,
        image_bgr: np.ndarray,
        current_mask: np.ndarray,
        norm_x: float,
        norm_y: float,
        is_foreground: bool = True,
        cache_key: Optional[str] = None,
    ) -> RefinementResult:
        """Backwards-compatible single-point wrapper around refine_points."""
        return self.refine_points(
            image_bgr=image_bgr,
            current_mask=current_mask,
            points=[(norm_x, norm_y, is_foreground)],
            cache_key=cache_key,
        )


"""Domain-generalization training augmentations for closing the lab-vs-field gap.

Never touches validation, test, or field_eval images. Operates purely on
training samples during epochs to suppress lab-background shortcut learning.
"""

from __future__ import annotations

import random
import numpy as np
from PIL import Image, ImageFilter


class FieldBackgroundAugmenter:
    """Replaces uniform studio/lab backgrounds on training leaves with synthetic
    multi-scale outdoor soil, shadow, and dappled canopy textures."""

    def __init__(
        self,
        prob: float = 0.72,
        uniform_border_std_thresh: float = 34.0,
        min_scale_factor: float = 0.58,
    ) -> None:
        self.prob = prob
        self.uniform_border_std_thresh = uniform_border_std_thresh
        self.min_scale_factor = min_scale_factor

    def __call__(self, im: Image.Image) -> Image.Image:
        if random.random() > self.prob:
            return im

        work = im.resize((256, 256), Image.Resampling.BILINEAR)
        arr = np.asarray(work, dtype=np.float32)

        border = np.concatenate([
            arr[:8, :, :].reshape(-1, 3),
            arr[-8:, :, :].reshape(-1, 3),
            arr[:, :8, :].reshape(-1, 3),
            arr[:, -8:, :].reshape(-1, 3),
        ], axis=0)
        border_std = float(border.std())

        # Only synthesize replacement background when image looks uniform/lab-like
        if border_std > self.uniform_border_std_thresh:
            return im

        bg_med = np.median(border, axis=0)
        dist = np.linalg.norm(arr - bg_med[None, None, :], axis=2)
        green_excess = arr[:, :, 1] - np.maximum(arr[:, :, 0], arr[:, :, 2])
        brown_leaf = (arr[:, :, 0] > 70) & (arr[:, :, 1] > 45) & (arr[:, :, 2] < 95)

        fg_mask = ((dist > 34.0) | (green_excess > 8.0) | ((dist > 22.0) & brown_leaf)).astype(np.float32)
        if fg_mask.mean() < 0.08 or fg_mask.mean() > 0.94:
            return im

        mask_img = Image.fromarray((fg_mask * 255).astype(np.uint8), mode="L").filter(
            ImageFilter.GaussianBlur(radius=1.5)
        )
        alpha = np.asarray(mask_img, dtype=np.float32)[:, :, None] / 255.0

        # Optionally shrink foreground leaf slightly onto wider field canvas
        scale = random.uniform(self.min_scale_factor, 1.0)
        if scale < 0.95:
            new_sz = max(96, int(256 * scale))
            fg_small = work.resize((new_sz, new_sz), Image.Resampling.BILINEAR)
            m_small = mask_img.resize((new_sz, new_sz), Image.Resampling.BILINEAR)
            canvas_fg = Image.new("RGB", (256, 256), (0, 0, 0))
            canvas_m = Image.new("L", (256, 256), 0)
            ox = random.randint(0, 256 - new_sz)
            oy = random.randint(0, 256 - new_sz)
            canvas_fg.paste(fg_small, (ox, oy))
            canvas_m.paste(m_small, (ox, oy))
            arr = np.asarray(canvas_fg, dtype=np.float32)
            alpha = np.asarray(canvas_m, dtype=np.float32)[:, :, None] / 255.0

        field_bg = self._make_outdoor_field_bg(256, 256)
        blended = np.clip(alpha * arr + (1.0 - alpha) * field_bg, 0, 255).astype(np.uint8)
        return Image.fromarray(blended, mode="RGB")

    def _make_outdoor_field_bg(self, h: int, w: int) -> np.ndarray:
        """Procedural outdoor soil + canopy bokeh + directional sunlight shadow."""
        # Low-res coarse canopy/soil grid upsampled smoothly
        grid = np.zeros((16, 16, 3), dtype=np.float32)
        soil_palette = np.array([
            [86, 68, 48],
            [112, 88, 62],
            [58, 48, 36],
            [48, 86, 38],
            [72, 110, 52],
            [92, 108, 64],
        ], dtype=np.float32)
        choices = np.random.randint(0, len(soil_palette), size=(16, 16))
        grid = soil_palette[choices] + np.random.normal(0, 14.0, size=(16, 16, 3))
        bg_pil = Image.fromarray(np.clip(grid, 0, 255).astype(np.uint8)).resize(
            (w, h), Image.Resampling.BICUBIC
        )
        bg = np.asarray(bg_pil, dtype=np.float32)

        # Fine soil grit + directional shadow gradient
        fine = np.random.normal(0, 9.0, size=(h, w, 1)).astype(np.float32)
        angle_grad = np.linspace(
            random.uniform(0.68, 1.05),
            random.uniform(0.75, 1.15),
            w,
            dtype=np.float32,
        )[None, :, None]
        return np.clip((bg + fine) * angle_grad, 0, 255)

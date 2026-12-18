"""MobileNetV3-Small model builder for AgriVision AI."""

from __future__ import annotations

import torch.nn as nn
from torchvision import models


def build_mobilenet_v3_small(
    num_classes: int, use_pretrained: bool = True
) -> tuple[nn.Module, str]:
    """Build MobileNetV3-Small with classifier head replaced for `num_classes`."""
    weight_label = "random_init"
    model = None
    if use_pretrained:
        try:
            weights = models.MobileNet_V3_Small_Weights.IMAGENET1K_V1
            model = models.mobilenet_v3_small(weights=weights)
            weight_label = "IMAGENET1K_V1"
        except Exception as exc:
            print(f"[WARN] Pretrained weights unavailable ({exc}); using random_init.")
            weight_label = "random_init_fallback"
    if model is None:
        model = models.mobilenet_v3_small(weights=None)
    in_features = model.classifier[-1].in_features
    model.classifier[-1] = nn.Linear(in_features, num_classes)
    return model, weight_label

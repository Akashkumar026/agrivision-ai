"""Training configuration for AgriVision AI Step 3 (MobileNetV3-Small)."""

from __future__ import annotations

from dataclasses import asdict, dataclass
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parents[1]
DATASETS_DIR = BASE_DIR / "datasets"
MANIFESTS_DIR = DATASETS_DIR / "manifests"
OUTPUTS_DIR = BASE_DIR / "training" / "outputs"
CHECKPOINTS_DIR = OUTPUTS_DIR / "checkpoints"
EVAL_DIR = BASE_DIR / "evaluation"
FIELD_EVAL_DIR = EVAL_DIR / "field_evaluation"


@dataclass(frozen=True)
class TrainConfig:
    model_name: str = "mobilenet_v3_small"
    use_pretrained: bool = True
    num_classes: int = 24
    input_size: int = 224
    mean: tuple[float, float, float] = (0.485, 0.456, 0.406)
    std: tuple[float, float, float] = (0.229, 0.224, 0.225)

    batch_size: int = 64
    num_epochs: int = 6
    learning_rate: float = 1e-3
    weight_decay: float = 1e-4
    early_stopping_patience: int = 3
    selection_metric: str = "val_macro_f1"
    use_class_weights: bool = True
    max_class_weight: float = 10.0

    random_seed: int = 42
    num_workers: int = 4

    def to_dict(self) -> dict:
        return asdict(self)

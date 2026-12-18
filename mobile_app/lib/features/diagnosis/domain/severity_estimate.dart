/// Lifecycle state for leaf visible disease severity estimation (Requirement 9).
enum SeverityEstimateStatus {
  /// Default state while no validated pixel-level lesion segmentation model
  /// or agronomist-reviewed percentage calibration thresholds exist.
  pendingValidation,

  /// Future state when a validated segmentation model produces mask ratios.
  validated,
}

/// Possible severity bands once pixel-level segmentation thresholds are validated.
enum SeverityBand {
  unvalidated,
  low,
  moderate,
  high,
}

/// Responsible visible leaf severity estimation data model.
///
/// Strictly separates leaf/lesion segmentation ratios from classification
/// confidence. Never computes fake percentages from softmax scores or Grad-CAM.
class SeverityEstimate {
  const SeverityEstimate({
    required this.status,
    required this.band,
    this.visibleLeafAffectedPercent,
    this.validationSource = '',
    this.isLeafScopedOnly = true,
  });

  const SeverityEstimate.pendingValidation()
      : status = SeverityEstimateStatus.pendingValidation,
        band = SeverityBand.unvalidated,
        visibleLeafAffectedPercent = null,
        validationSource = 'Pending validated segmentation model & reviewed thresholds',
        isLeafScopedOnly = true;

  final SeverityEstimateStatus status;
  final SeverityBand band;

  /// Null whenever [status] is [SeverityEstimateStatus.pendingValidation].
  final double? visibleLeafAffectedPercent;
  final String validationSource;

  /// Explicitly documents that visible severity reflects only the photographed leaf,
  /// never the whole plant or entire agricultural plot.
  final bool isLeafScopedOnly;

  bool get isValidated => status == SeverityEstimateStatus.validated;

  /// Computes visible lesion percentage strictly from verified segmentation pixel
  /// counts (`lesionPixels / leafPixels`, background pixels excluded) and
  /// reviewed thresholds — never from classification probabilities.
  factory SeverityEstimate.fromValidatedSegmentation({
    required int leafPixelsExcludingBackground,
    required int affectedLesionPixels,
    required double moderateThresholdPercent,
    required double highThresholdPercent,
    required String validationReference,
  }) {
    if (leafPixelsExcludingBackground <= 0 ||
        affectedLesionPixels < 0 ||
        affectedLesionPixels > leafPixelsExcludingBackground ||
        moderateThresholdPercent <= 0 ||
        highThresholdPercent <= moderateThresholdPercent ||
        validationReference.trim().isEmpty) {
      throw ArgumentError(
        'Invalid validated segmentation inputs or threshold calibration parameters.',
      );
    }

    final pct = (affectedLesionPixels / leafPixelsExcludingBackground) * 100.0;
    final SeverityBand computedBand;
    if (pct >= highThresholdPercent) {
      computedBand = SeverityBand.high;
    } else if (pct >= moderateThresholdPercent) {
      computedBand = SeverityBand.moderate;
    } else {
      computedBand = SeverityBand.low;
    }

    return SeverityEstimate(
      status: SeverityEstimateStatus.validated,
      band: computedBand,
      visibleLeafAffectedPercent: double.parse(pct.toStringAsFixed(1)),
      validationSource: validationReference,
      isLeafScopedOnly: true,
    );
  }
}

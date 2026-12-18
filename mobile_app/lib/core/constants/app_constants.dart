/// Application-wide constants for AgriVision AI.
abstract final class AppConstants {
  static const String appName = 'AgriVision AI';
  static const String appSubtitle =
      'Offline Crop Disease Screening & Farmer Assistance';
  static const String milestoneLabel = 'Step 4 — On-Device Integration';

  static const String modelMetadataAsset = 'assets/models/model_metadata.json';
  static const String classToIdxAsset = 'assets/models/class_to_idx.json';
  static const String idxToClassAsset = 'assets/models/idx_to_class.json';
  static const String preprocessingAsset =
      'assets/models/preprocessing_config.json';

  /// Conservative fallback shown whenever prediction reliability cannot be established.
  static const String uncertaintyFallbackMessage =
      'Unable to identify the disease reliably. Please capture a clear close-up image or consult an agricultural expert.';

  static const String fieldLimitationNotice =
      'Research model trained primarily on close-up and laboratory leaf images. '
      'Wide-angle field photos showed 0% accuracy in validation due to domain shift; '
      'scores are un-calibrated model outputs, not confirmed diagnoses.';
}

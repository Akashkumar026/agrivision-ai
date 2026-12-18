/// Application-wide constants for AgriVision AI.
abstract final class AppConstants {
  static const String appName = 'AgriVision AI';
  static const String appSubtitle =
      'Offline Crop Disease Screening & Farmer Assistance';
  static const String milestoneLabel =
      'AgriVision AI v6.0.0 — Aligned Thermal Grad-CAM & Field Screening';

  /// Optional hosted backend base URL (`--dart-define=AGRIVISION_API_URL=...`).
  /// Empty by default so unconfigured builds never hit localhost silently.
  static const String defaultBackendBaseUrl = String.fromEnvironment(
    'AGRIVISION_API_URL',
    defaultValue: '',
  );

  static const String openMeteoForecastEndpoint =
      'https://api.open-meteo.com/v1/forecast';

  static const String modelMetadataAsset = 'assets/models/model_metadata.json';
  static const String classToIdxAsset = 'assets/models/class_to_idx.json';
  static const String idxToClassAsset = 'assets/models/idx_to_class.json';
  static const String preprocessingAsset =
      'assets/models/preprocessing_config.json';
  static const String classifierHeadAsset = 'assets/models/classifier_head.bin';

  /// Conservative fallback shown whenever prediction reliability cannot be established.
  static const String uncertaintyFallbackMessage =
      'Unable to identify the disease reliably. Please capture a clear close-up image or consult an agricultural expert.';

  static const String fieldLimitationNotice =
      'Research model (v2 domain-generalized) trained primarily on lab and close-up leaf datasets. '
      'On isolated real-field validation, accuracy remained 4.08% (2/49 supported images; v1 was 0%). '
      'It is NOT field-ready; scores do not guarantee diagnosis on unfamiliar backgrounds.';
}

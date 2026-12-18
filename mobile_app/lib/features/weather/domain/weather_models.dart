class CropRegionPreset {
  const CropRegionPreset({
    required this.id,
    required this.label,
    required this.state,
    required this.latitude,
    required this.longitude,
  });

  final String id;
  final String label;
  final String state;
  final double latitude;
  final double longitude;

  static const List<CropRegionPreset> presets = [
    CropRegionPreset(
      id: 'coimbatore_tn',
      label: 'Coimbatore, Tamil Nadu',
      state: 'Tamil Nadu',
      latitude: 11.0168,
      longitude: 76.9558,
    ),
    CropRegionPreset(
      id: 'thanjavur_tn',
      label: 'Thanjavur, Tamil Nadu',
      state: 'Tamil Nadu',
      latitude: 10.7870,
      longitude: 79.1378,
    ),
    CropRegionPreset(
      id: 'guntur_ap',
      label: 'Guntur, Andhra Pradesh',
      state: 'Andhra Pradesh',
      latitude: 16.3067,
      longitude: 80.4365,
    ),
    CropRegionPreset(
      id: 'nashik_mh',
      label: 'Nashik, Maharashtra',
      state: 'Maharashtra',
      latitude: 19.9975,
      longitude: 73.7898,
    ),
    CropRegionPreset(
      id: 'karnal_hr',
      label: 'Karnal, Haryana',
      state: 'Haryana',
      latitude: 29.6857,
      longitude: 76.9905,
    ),
  ];
}

enum AdvisoryCode {
  highHumidityScouting,
  rainfallSprayDelay,
  highWindCaution,
  heatIrrigationStress,
  moderateConditions,
}

class WeatherAdvisoryNote {
  const WeatherAdvisoryNote({
    required this.code,
    required this.isWarning,
    this.metricValue,
  });

  final AdvisoryCode code;
  final bool isWarning;
  final double? metricValue;
}

class WeatherSnapshot {
  const WeatherSnapshot({
    required this.region,
    required this.available,
    required this.source,
    required this.sourceUrl,
    required this.retrievedAt,
    this.sourceUpdatedAt,
    required this.isFromCache,
    required this.isExpired,
    this.temperatureC,
    this.humidityPct,
    this.precipitationMm,
    this.windSpeedKmh,
    this.soilTemperature0cm,
    this.advisories = const [],
    this.errorReason,
  });

  final CropRegionPreset region;
  final bool available;
  final String source;
  final String sourceUrl;
  final DateTime retrievedAt;
  final String? sourceUpdatedAt;
  final bool isFromCache;
  final bool isExpired;
  final double? temperatureC;
  final double? humidityPct;
  final double? precipitationMm;
  final double? windSpeedKmh;
  final double? soilTemperature0cm;
  final List<WeatherAdvisoryNote> advisories;
  final String? errorReason;
}

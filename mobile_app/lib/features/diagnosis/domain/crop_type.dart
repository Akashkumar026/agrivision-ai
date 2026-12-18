/// Supported crops in the verified 24-class Step 3 model.
enum CropType {
  rice(id: 'rice', displayName: 'Rice', supportedClassCount: 4),
  tomato(id: 'tomato', displayName: 'Tomato', supportedClassCount: 5),
  groundnut(id: 'groundnut', displayName: 'Groundnut', supportedClassCount: 5),
  chilli(id: 'chilli', displayName: 'Chilli', supportedClassCount: 5),
  radish(id: 'radish', displayName: 'Radish', supportedClassCount: 5);

  const CropType({
    required this.id,
    required this.displayName,
    required this.supportedClassCount,
  });

  final String id;
  final String displayName;
  final int supportedClassCount;

  String get labelPrefix => '$id/';

  /// Validates that [idxToClass] contains all expected classes for this crop.
  List<MapEntry<int, String>> filterClasses(Map<int, String> idxToClass) {
    final matches = idxToClass.entries
        .where((e) => e.value.startsWith(labelPrefix))
        .toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return matches;
  }

  static CropType? fromClassLabel(String rawLabel) {
    final cropPart = rawLabel.split('/').first.trim().toLowerCase();
    for (final crop in CropType.values) {
      if (crop.id == cropPart) return crop;
    }
    return null;
  }

  static bool isHealthyLabel(String rawLabel) {
    final parts = rawLabel.split('/');
    final diseasePart = (parts.length > 1 ? parts[1] : rawLabel).trim().toLowerCase();
    return diseasePart == 'healthy' || diseasePart.endsWith('/healthy');
  }

  static String formatDiseaseName(String rawLabel) {
    final parts = rawLabel.split('/');
    final rawDisease = parts.length > 1 ? parts[1] : rawLabel;
    return rawDisease
        .split('_')
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }
}

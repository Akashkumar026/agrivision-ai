import 'dart:math' as math;

import 'crop_type.dart';

/// Heuristic local image quality assessment (does not resolve domain shift).
class ImageQualityReport {
  const ImageQualityReport({
    required this.width,
    required this.height,
    required this.blurVariance,
    required this.meanBrightness,
    required this.foliageRatio,
    required this.centerFoliageRatio,
    required this.issues,
  });

  final int width;
  final int height;
  final double blurVariance;
  final double meanBrightness;
  final double foliageRatio;
  final double centerFoliageRatio;
  final List<String> issues;

  bool get isAcceptable => issues.isEmpty;
}

class ClassScore {
  const ClassScore({
    required this.index,
    required this.rawLabel,
    required this.crop,
    required this.diseaseDisplayName,
    required this.softmaxScore,
  });

  final int index;
  final String rawLabel;
  final CropType? crop;
  final String diseaseDisplayName;
  final double softmaxScore;
}

class DiagnosisResult {
  const DiagnosisResult({
    required this.selectedCrop,
    required this.qualityReport,
    required this.topWithinCrop,
    required this.secondWithinCrop,
    required this.globalTop,
    required this.globalSecond,
    required this.withinCropShare,
    required this.withinCropMargin,
    required this.globalMargin,
    required this.isReliable,
    required this.uncertaintyReasons,
    required this.inferenceMs,
    required this.withinCropScores,
  });

  final CropType selectedCrop;
  final ImageQualityReport qualityReport;
  final ClassScore topWithinCrop;
  final ClassScore? secondWithinCrop;
  final ClassScore globalTop;
  final ClassScore? globalSecond;
  final double withinCropShare;
  final double withinCropMargin;
  final double globalMargin;
  final bool isReliable;
  final List<String> uncertaintyReasons;
  final int inferenceMs;
  final List<ClassScore> withinCropScores;
}

/// Pure inference post-processing and conservative uncertainty evaluator.
abstract final class DiagnosisEvaluator {
  static List<double> softmax(List<double> logits) {
    if (logits.isEmpty) return const [];
    final maxLogit = logits.reduce(math.max);
    final exps = logits.map((v) => math.exp(v - maxLogit)).toList();
    final sum = exps.fold<double>(0.0, (a, b) => a + b);
    if (sum <= 0 || sum.isNaN || sum.isInfinite) {
      return List<double>.filled(logits.length, 1.0 / logits.length);
    }
    return exps.map((e) => e / sum).toList();
  }

  /// Evaluates raw 24-class logits with user-selected crop filtering and
  /// conservative uncertainty checks (without pretending softmax is calibrated).
  static DiagnosisResult evaluate({
    required List<double> logits,
    required Map<int, String> idxToClass,
    required CropType selectedCrop,
    required ImageQualityReport qualityReport,
    required int inferenceMs,
  }) {
    if (logits.length != idxToClass.length) {
      throw ArgumentError(
        'Model output length (${logits.length}) does not match class mapping (${idxToClass.length}).',
      );
    }

    final cropEntries = selectedCrop.filterClasses(idxToClass);
    if (cropEntries.isEmpty) {
      throw StateError(
        'Selected crop ${selectedCrop.displayName} has no supported classes in model mapping.',
      );
    }

    final probs = softmax(logits);
    final allScores = <ClassScore>[];
    for (var i = 0; i < probs.length; i++) {
      final raw = idxToClass[i]!;
      allScores.add(
        ClassScore(
          index: i,
          rawLabel: raw,
          crop: CropType.fromClassLabel(raw),
          diseaseDisplayName: CropType.formatDiseaseName(raw),
          softmaxScore: probs[i],
        ),
      );
    }
    allScores.sort((a, b) => b.softmaxScore.compareTo(a.softmaxScore));

    final cropScores = allScores
        .where((s) => s.crop == selectedCrop)
        .toList()
      ..sort((a, b) => b.softmaxScore.compareTo(a.softmaxScore));

    final globalTop = allScores.first;
    final globalSecond = allScores.length > 1 ? allScores[1] : null;
    final topWithin = cropScores.first;
    final secondWithin = cropScores.length > 1 ? cropScores[1] : null;

    final withinSum = cropScores.fold<double>(0.0, (a, b) => a + b.softmaxScore);
    final withinMargin = secondWithin == null
        ? topWithin.softmaxScore
        : (topWithin.softmaxScore - secondWithin.softmaxScore);
    final globalMargin = globalSecond == null
        ? globalTop.softmaxScore
        : (globalTop.softmaxScore - globalSecond.softmaxScore);

    // Conservative multi-signal uncertainty checks (not a calibrated probability threshold).
    final reasons = <String>[];
    if (!qualityReport.isAcceptable) {
      reasons.addAll(qualityReport.issues);
    }
    if (globalTop.crop != selectedCrop && withinSum < 0.25) {
      reasons.add(
        'Model features align more strongly with ${globalTop.crop?.displayName ?? "another crop"} '
        '(${globalTop.diseaseDisplayName}) than with ${selectedCrop.displayName}. '
        'This can happen with wide-angle backgrounds or mismatched crop selection.',
      );
    }
    final topWithinRatio = withinSum > 0 ? (topWithin.softmaxScore / withinSum) : 0.0;
    if (withinMargin < 0.15 && topWithinRatio < 0.65) {
      reasons.add(
        'Ambiguous signal between ${topWithin.diseaseDisplayName} and '
        '${secondWithin?.diseaseDisplayName ?? "other classes"} (narrow top-1/top-2 margin).',
      );
    }
    if (globalMargin < 0.10) {
      reasons.add('Low separation between top two global model outputs.');
    }

    return DiagnosisResult(
      selectedCrop: selectedCrop,
      qualityReport: qualityReport,
      topWithinCrop: topWithin,
      secondWithinCrop: secondWithin,
      globalTop: globalTop,
      globalSecond: globalSecond,
      withinCropShare: withinSum,
      withinCropMargin: withinMargin,
      globalMargin: globalMargin,
      isReliable: reasons.isEmpty,
      uncertaintyReasons: reasons,
      inferenceMs: inferenceMs,
      withinCropScores: cropScores,
    );
  }
}

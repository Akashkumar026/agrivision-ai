import 'dart:math' as math;

import '../data/gradcam_generator.dart';
import 'crop_type.dart';
import 'severity_estimate.dart';

enum QualityIssueCode {
  blurred,
  tooDark,
  overexposed,
  lowFoliage,
}

class QualityIssue {
  const QualityIssue({
    required this.code,
    this.numericValue,
  });

  final QualityIssueCode code;
  final double? numericValue;
}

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
    this.structuredIssues = const [],
  });

  final int width;
  final int height;
  final double blurVariance;
  final double meanBrightness;
  final double foliageRatio;
  final double centerFoliageRatio;
  final List<String> issues;
  final List<QualityIssue> structuredIssues;

  bool get isAcceptable => issues.isEmpty && structuredIssues.isEmpty;
}

enum UncertaintyReasonCode {
  qualityIssue,
  cropMismatch,
  narrowWithinCropMargin,
  lowGlobalSeparation,
}

class UncertaintyReason {
  const UncertaintyReason({
    required this.code,
    this.qualityIssue,
    this.globalTopLabel,
    this.selectedCrop,
    this.topWithinLabel,
    this.secondWithinLabel,
  });

  final UncertaintyReasonCode code;
  final QualityIssue? qualityIssue;
  final String? globalTopLabel;
  final CropType? selectedCrop;
  final String? topWithinLabel;
  final String? secondWithinLabel;
}

class ClassScore {
  const ClassScore({
    required this.index,
    required this.rawLabel,
    required this.crop,
    required this.diseaseDisplayName,
    required this.softmaxScore,
    this.calibratedScore,
  });

  final int index;
  final String rawLabel;
  final CropType? crop;
  final String diseaseDisplayName;
  final double softmaxScore;
  final double? calibratedScore;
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
    this.structuredReasons = const [],
    required this.inferenceMs,
    required this.withinCropScores,
    this.calibratedConfidence,
    this.temperatureUsed,
    this.gradCamExplanation,
    this.severityEstimate = const SeverityEstimate.pendingValidation(),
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
  final List<UncertaintyReason> structuredReasons;
  final int inferenceMs;
  final List<ClassScore> withinCropScores;
  final double? calibratedConfidence;
  final double? temperatureUsed;
  final GradCamExplanation? gradCamExplanation;
  final SeverityEstimate severityEstimate;

  bool get isHealthyPrediction => CropType.isHealthyLabel(topWithinCrop.rawLabel);
  bool get hasExternalCropBackgroundSignal => globalTop.crop != selectedCrop;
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

  /// Applies post-hoc temperature scaling fitted on the validation set (`logits / T`).
  /// Even after calibration, scores cannot guarantee correctness on out-of-distribution inputs.
  static List<double> softmaxWithTemperature(
    List<double> logits,
    double temperature,
  ) {
    final safeTemp = temperature <= 0.05 ? 1.0 : temperature;
    final scaled = logits.map((l) => l / safeTemp).toList();
    return softmax(scaled);
  }

  /// Evaluates raw 24-class logits with user-selected crop filtering and
  /// conservative uncertainty checks.
  static DiagnosisResult evaluate({
    required List<double> logits,
    required Map<int, String> idxToClass,
    required CropType selectedCrop,
    required ImageQualityReport qualityReport,
    required int inferenceMs,
    double? temperature,
    GradCamExplanation? gradCamExplanation,
    SeverityEstimate severityEstimate = const SeverityEstimate.pendingValidation(),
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
    final calibratedProbs =
        (temperature != null && temperature > 0.05)
            ? softmaxWithTemperature(logits, temperature)
            : null;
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
          calibratedScore: calibratedProbs?[i],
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
    final rawWithinMargin = secondWithin == null
        ? topWithin.softmaxScore
        : (topWithin.softmaxScore - secondWithin.softmaxScore);
    final conditionalTopShare =
        withinSum > 1e-9 ? (topWithin.softmaxScore / withinSum) : 0.0;
    final conditionalMargin =
        withinSum > 1e-9 ? (rawWithinMargin / withinSum) : 0.0;
    final withinMargin = conditionalMargin;
    final globalMargin = globalSecond == null
        ? globalTop.softmaxScore
        : (globalTop.softmaxScore - globalSecond.softmaxScore);

    final reasons = <String>[];
    final structured = <UncertaintyReason>[];

    if (!qualityReport.isAcceptable) {
      reasons.addAll(qualityReport.issues);
      if (qualityReport.structuredIssues.isNotEmpty) {
        for (final qi in qualityReport.structuredIssues) {
          structured.add(
            UncertaintyReason(
              code: UncertaintyReasonCode.qualityIssue,
              qualityIssue: qi,
            ),
          );
        }
      } else {
        for (var i = 0; i < qualityReport.issues.length; i++) {
          structured.add(
            const UncertaintyReason(code: UncertaintyReasonCode.qualityIssue),
          );
        }
      }
    }

    // Trigger crop mismatch when another crop strongly dominates AND either
    // it isn't soil-biased Groundnut foliage or selected-crop share is negligible.
    final severeExternalMismatch = globalTop.crop != selectedCrop &&
        ((globalTop.crop != CropType.groundnut && withinSum < 0.25) ||
            withinSum < 0.008);
    if (severeExternalMismatch) {
      reasons.add(
        'Model features align more strongly with ${globalTop.crop?.displayName ?? "another crop"} '
        '(${globalTop.diseaseDisplayName}) than with ${selectedCrop.displayName}. '
        'This can happen with wide-angle backgrounds or mismatched crop selection.',
      );
      structured.add(
        UncertaintyReason(
          code: UncertaintyReasonCode.cropMismatch,
          globalTopLabel: globalTop.rawLabel,
          selectedCrop: selectedCrop,
        ),
      );
    }

    if (conditionalMargin < 0.15 && conditionalTopShare < 0.65) {
      reasons.add(
        'Ambiguous signal between ${topWithin.diseaseDisplayName} and '
        '${secondWithin?.diseaseDisplayName ?? "other classes"} (narrow top-1/top-2 margin).',
      );
      structured.add(
        UncertaintyReason(
          code: UncertaintyReasonCode.narrowWithinCropMargin,
          topWithinLabel: topWithin.rawLabel,
          secondWithinLabel: secondWithin?.rawLabel,
        ),
      );
    }

    if (globalMargin < 0.08 && conditionalMargin < 0.25) {
      reasons.add('Low separation between top two global model outputs.');
      structured.add(
        const UncertaintyReason(
          code: UncertaintyReasonCode.lowGlobalSeparation,
        ),
      );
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
      structuredReasons: structured,
      inferenceMs: inferenceMs,
      withinCropScores: cropScores,
      calibratedConfidence: topWithin.calibratedScore,
      temperatureUsed: temperature,
      gradCamExplanation: gradCamExplanation,
      severityEstimate: severityEstimate,
    );
  }
}

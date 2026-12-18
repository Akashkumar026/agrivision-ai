import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agrivision_ai/core/constants/app_constants.dart';
import 'package:agrivision_ai/core/l10n/app_localizations.dart';
import 'package:agrivision_ai/features/diagnosis/data/disease_classifier.dart';
import 'package:agrivision_ai/features/diagnosis/data/image_preprocessor.dart';
import 'package:agrivision_ai/features/diagnosis/data/screening_history_repository.dart';
import 'package:agrivision_ai/features/diagnosis/domain/crop_type.dart';
import 'package:agrivision_ai/features/diagnosis/domain/prediction_result.dart';

Uint8List _makeSyntheticLeafPng({
  int width = 256,
  int height = 256,
  bool textured = true,
  int r = 40,
  int g = 145,
  int b = 45,
}) {
  final image = img.Image(width: width, height: height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final delta = textured && ((x + y) % 3 == 0) ? 35 : 0;
      image.setPixelRgba(
        x,
        y,
        (r + delta).clamp(0, 255),
        (g + delta).clamp(0, 255),
        (b + delta).clamp(0, 255),
        255,
      );
    }
  }
  return Uint8List.fromList(img.encodePng(image));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Bundled Assets & Class Mapping Tests', () {
    test('idx_to_class.json and class_to_idx.json match 24 classes and 5 crops', () async {
      final idxRaw = jsonDecode(
        await rootBundle.loadString(AppConstants.idxToClassAsset),
      ) as Map<String, dynamic>;
      final clsRaw = jsonDecode(
        await rootBundle.loadString(AppConstants.classToIdxAsset),
      ) as Map<String, dynamic>;
      final metaRaw = jsonDecode(
        await rootBundle.loadString(AppConstants.modelMetadataAsset),
      ) as Map<String, dynamic>;

      expect(idxRaw.length, 24);
      expect(clsRaw.length, 24);
      expect(metaRaw['num_classes'], 24);
      expect(metaRaw['input_layout'], 'NHWC');

      final idxToClass = {
        for (final e in idxRaw.entries) int.parse(e.key): e.value as String,
      };
      for (final crop in CropType.values) {
        final matches = crop.filterClasses(idxToClass);
        expect(matches.length, crop.supportedClassCount);
      }

      // Verify recommended .tflite asset is bundled and non-empty
      final modelName = metaRaw['recommended_android_model'] as String;
      final modelBytes = await rootBundle.load('assets/models/$modelName');
      expect(modelBytes.lengthInBytes, greaterThan(1000000));
    });
  });

  group('Image Preprocessing & Quality Tests', () {
    const preprocessor = ImagePreprocessor();

    test('resizes to 224x224 NHWC and applies ImageNet normalization', () {
      final png = _makeSyntheticLeafPng(width: 300, height: 260, textured: true);
      final out = preprocessor.processBytes(png);

      expect(out.inputSize, 224);
      expect(out.nhwc, isTrue);
      expect(out.flatTensor.length, 224 * 224 * 3);
      expect(out.toNestedInput().length, 1);
      expect((out.toNestedInput().first as List).length, 224);
      expect(out.qualityReport.isAcceptable, isTrue);
    });

    test('rejects empty, corrupt, and tiny images', () {
      expect(
        () => preprocessor.processBytes(Uint8List(0)),
        throwsA(isA<InvalidImageException>()),
      );
      expect(
        () => preprocessor.processBytes(Uint8List.fromList([1, 2, 3, 4])),
        throwsA(isA<InvalidImageException>()),
      );
      final tiny = _makeSyntheticLeafPng(width: 32, height: 32);
      expect(
        () => preprocessor.processBytes(tiny),
        throwsA(isA<InvalidImageException>()),
      );
    });

    test('flags dark, blurred, and non-foliage images', () {
      final dark = _makeSyntheticLeafPng(r: 10, g: 12, b: 10, textured: false);
      final darkReport = preprocessor.processBytes(dark).qualityReport;
      expect(darkReport.isAcceptable, isFalse);
      expect(darkReport.issues.any((i) => i.contains('dark')), isTrue);

      final flatBlue = _makeSyntheticLeafPng(r: 40, g: 60, b: 200, textured: false);
      final blueReport = preprocessor.processBytes(flatBlue).qualityReport;
      expect(blueReport.isAcceptable, isFalse);
      expect(blueReport.issues.any((i) => i.contains('blurred')), isTrue);
      expect(blueReport.issues.any((i) => i.contains('Leaf not clearly visible')), isTrue);
    });
  });

  group('Model Error Handling & Uncertainty Fallback Tests', () {
    test('missing model assets fail safely with ClassifierException', () async {
      final emptyBundle = _EmptyAssetBundle();
      final classifier = LiteRtDiseaseClassifier(bundle: emptyBundle);
      await expectLater(
        classifier.initialize(),
        throwsA(isA<ClassifierException>()),
      );
      expect(classifier.isReady, isFalse);
    });

    test('DiagnosisEvaluator returns reliable for clear match and fallback for ambiguity or mismatch', () {
      final idxToClass = <int, String>{
        0: 'chilli/cercospora_leaf_spot',
        1: 'chilli/healthy',
        2: 'tomato/early_blight',
        3: 'tomato/healthy',
      };
      const goodQuality = ImageQualityReport(
        width: 256,
        height: 256,
        blurVariance: 120.0,
        meanBrightness: 120.0,
        foliageRatio: 0.65,
        centerFoliageRatio: 0.70,
        issues: [],
      );

      // Clear Tomato prediction with Temperature Scaling
      final clearResult = DiagnosisEvaluator.evaluate(
        logits: [-2.0, -2.0, 5.0, -1.0],
        idxToClass: idxToClass,
        selectedCrop: CropType.tomato,
        qualityReport: goodQuality,
        inferenceMs: 25,
        temperature: 0.7432,
      );
      expect(clearResult.isReliable, isTrue);
      expect(clearResult.topWithinCrop.rawLabel, 'tomato/early_blight');
      expect(clearResult.isHealthyPrediction, isFalse);
      expect(clearResult.temperatureUsed, closeTo(0.7432, 1e-4));
      expect(clearResult.calibratedConfidence, isNotNull);
      expect(
        clearResult.calibratedConfidence!,
        greaterThan(clearResult.topWithinCrop.softmaxScore),
      );

      // Healthy prediction flag verification
      final healthyResult = DiagnosisEvaluator.evaluate(
        logits: [-2.0, -2.0, -1.0, 5.0],
        idxToClass: idxToClass,
        selectedCrop: CropType.tomato,
        qualityReport: goodQuality,
        inferenceMs: 20,
      );
      expect(healthyResult.isHealthyPrediction, isTrue);
      expect(CropType.isHealthyLabel('rice/healthy'), isTrue);
      expect(CropType.isHealthyLabel('rice/leaf_blast'), isFalse);

      // Ambiguous margin within Tomato
      final ambiguousResult = DiagnosisEvaluator.evaluate(
        logits: [-3.0, -3.0, 1.2, 1.1],
        idxToClass: idxToClass,
        selectedCrop: CropType.tomato,
        qualityReport: goodQuality,
        inferenceMs: 25,
      );
      expect(ambiguousResult.isReliable, isFalse);

      // Crop mismatch (user chose Chilli, model strongly predicts Tomato)
      final mismatchResult = DiagnosisEvaluator.evaluate(
        logits: [-2.0, -2.0, 6.0, 0.0],
        idxToClass: idxToClass,
        selectedCrop: CropType.chilli,
        qualityReport: goodQuality,
        inferenceMs: 25,
      );
      expect(mismatchResult.isReliable, isFalse);
      expect(
        mismatchResult.structuredReasons.any(
          (r) => r.code == UncertaintyReasonCode.cropMismatch,
        ),
        isTrue,
      );
    });
  });

  group('Offline Screening History & Localized Diagnosis Messages', () {
    test('LocalScreeningHistoryRepository saves, loads, deletes, and handles corrupt JSON', () async {
      SharedPreferences.setMockInitialValues({
        LocalScreeningHistoryRepository.storageKey: '{not valid json',
      });
      final repo = LocalScreeningHistoryRepository();
      expect(await repo.loadAll(), isEmpty);

      final rec1 = ScreeningHistoryRecord(
        id: 'scr_1',
        createdAt: DateTime(2026, 12, 18, 9, 0),
        selectedCrop: CropType.tomato,
        topWithinLabel: 'tomato/early_blight',
        topSoftmaxScore: 0.91,
        withinCropMargin: 0.85,
        isReliable: true,
        inferenceMs: 28,
      );
      final rec2 = ScreeningHistoryRecord(
        id: 'scr_2',
        createdAt: DateTime(2026, 12, 18, 9, 5),
        selectedCrop: CropType.rice,
        topWithinLabel: 'rice/leaf_blast',
        topSoftmaxScore: 0.42,
        withinCropMargin: 0.05,
        isReliable: false,
        inferenceMs: 31,
      );

      await repo.save(rec1);
      await repo.save(rec2);

      final loaded = await repo.loadAll();
      expect(loaded.length, 2);
      expect(loaded.first.id, 'scr_2');

      await repo.deleteById('scr_2');
      final afterDelete = await repo.loadAll();
      expect(afterDelete.length, 1);
      expect(afterDelete.first.id, 'scr_1');
    });

    test('AppLocalizations translates all 24 classes, image errors, quality issues, and uncertainty reasons in EN/TA/HI/TE', () async {
      final idxRaw = jsonDecode(
        await rootBundle.loadString(AppConstants.idxToClassAsset),
      ) as Map<String, dynamic>;

      for (final loc in AppLocalizations.supportedLocales) {
        final l10n = AppLocalizations(loc);
        for (final label in idxRaw.keys) {
          expect(l10n.diseaseLabel(label), isNotEmpty);
        }
        expect(
          l10n.invalidImageError(InvalidImageException('e', reason: InvalidImageReason.empty)),
          isNotEmpty,
        );
        expect(
          l10n.invalidImageError(InvalidImageException('c', reason: InvalidImageReason.corrupt)),
          isNotEmpty,
        );
        expect(
          l10n.invalidImageError(InvalidImageException('s', reason: InvalidImageReason.tooSmall, width: 10, height: 10)),
          isNotEmpty,
        );
        for (final code in QualityIssueCode.values) {
          expect(l10n.qualityIssueText(QualityIssue(code: code, numericValue: 10.0)), isNotEmpty);
        }
        expect(
          l10n.uncertaintyReasonText(
            const UncertaintyReason(
              code: UncertaintyReasonCode.cropMismatch,
              globalTopLabel: 'rice/leaf_blast',
              selectedCrop: CropType.tomato,
            ),
          ),
          isNotEmpty,
        );
        expect(
          l10n.uncertaintyReasonText(
            const UncertaintyReason(
              code: UncertaintyReasonCode.narrowWithinCropMargin,
              topWithinLabel: 'tomato/early_blight',
              secondWithinLabel: 'tomato/late_blight',
            ),
          ),
          isNotEmpty,
        );
        expect(
          l10n.uncertaintyReasonText(
            const UncertaintyReason(code: UncertaintyReasonCode.lowGlobalSeparation),
          ),
          isNotEmpty,
        );
      }
    });
  });
}

class _EmptyAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    throw FlutterError('Asset not found: $key');
  }
}

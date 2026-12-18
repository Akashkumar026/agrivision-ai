import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agrivision_ai/core/constants/app_constants.dart';
import 'package:agrivision_ai/core/l10n/app_localizations.dart';
import 'package:agrivision_ai/core/theme/app_theme.dart';
import 'package:agrivision_ai/features/diagnosis/data/disease_classifier.dart';
import 'package:agrivision_ai/features/diagnosis/data/image_preprocessor.dart';
import 'package:agrivision_ai/features/diagnosis/domain/crop_type.dart';
import 'package:agrivision_ai/features/diagnosis/domain/prediction_result.dart';
import 'package:agrivision_ai/features/diagnosis/presentation/diagnosis_screen.dart';

Uint8List _sampleLeafBytes() {
  final im = img.Image(width: 224, height: 224);
  for (var y = 0; y < 224; y++) {
    for (var x = 0; x < 224; x++) {
      final d = ((x + y) % 3 == 0) ? 30 : 0;
      im.setPixelRgba(x, y, 45 + d, 150 + d, 45 + d, 255);
    }
  }
  return Uint8List.fromList(img.encodePng(im));
}

class _FakeClassifier implements DiseaseClassifier {
  _FakeClassifier({
    this.shouldFailInit = false,
    required this.logitsBuilder,
  });

  final bool shouldFailInit;
  final List<double> Function(CropType crop) logitsBuilder;
  final _preprocessor = const ImagePreprocessor();
  bool _ready = false;

  static final Map<int, String> _mapping = {
    0: 'chilli/cercospora_leaf_spot',
    1: 'chilli/healthy',
    2: 'chilli/mites_and_thrips',
    3: 'chilli/nutritional_deficiency',
    4: 'chilli/powdery_mildew',
    5: 'groundnut/early_leaf_spot',
    6: 'groundnut/healthy',
    7: 'groundnut/late_leaf_spot',
    8: 'groundnut/nutrition_deficiency',
    9: 'groundnut/rust',
    10: 'radish/black_leaf_spot',
    11: 'radish/downy_mildew',
    12: 'radish/flea_beetle',
    13: 'radish/healthy',
    14: 'radish/mosaic_virus',
    15: 'rice/brown_spot',
    16: 'rice/healthy',
    17: 'rice/leaf_blast',
    18: 'rice/neck_blast',
    19: 'tomato/bacterial_spot',
    20: 'tomato/early_blight',
    21: 'tomato/healthy',
    22: 'tomato/late_blight',
    23: 'tomato/septoria_leaf_spot',
  };

  @override
  String? get activeModelName => 'agrivision_mobilenetv3_small_fp16.tflite';

  @override
  Map<int, String> get idxToClass => _mapping;

  @override
  bool get isReady => _ready;

  @override
  Future<void> initialize() async {
    if (shouldFailInit) {
      throw ClassifierException('Offline AI model could not be loaded.');
    }
    _ready = true;
  }

  @override
  Future<DiagnosisResult> classifyImageBytes(
    Uint8List imageBytes, {
    required CropType selectedCrop,
  }) async {
    final prep = _preprocessor.processBytes(imageBytes);
    return DiagnosisEvaluator.evaluate(
      logits: logitsBuilder(selectedCrop),
      idxToClass: _mapping,
      selectedCrop: selectedCrop,
      qualityReport: prep.qualityReport,
      inferenceMs: 18,
    );
  }

  @override
  void dispose() {
    _ready = false;
  }
}

void main() {
  testWidgets('Displays supported offline screening result and supports retake', (
    WidgetTester tester,
  ) async {
    final classifier = _FakeClassifier(
      logitsBuilder: (_) {
        final logits = List<double>.filled(24, -4.0);
        logits[20] = 6.0; // tomato/early_blight
        return logits;
      },
    );
    final leafBytes = _sampleLeafBytes();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: DiagnosisScreen(
            classifier: classifier,
            imageBytesPicker: (_) async => leafBytes,
            cameraPermissionRequester: () async => true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('On-device model ready'), findsOneWidget);
    await tester.tap(find.text('Gallery'));
    await tester.pumpAndSettle();

    expect(find.text('Early Blight'), findsOneWidget);
    expect(find.textContaining('un-calibrated softmax'), findsOneWidget);

    await tester.tap(find.text('Retake'));
    await tester.pumpAndSettle();
    expect(find.text('Early Blight'), findsNothing);
  });

  testWidgets('Displays conservative uncertainty fallback when prediction is ambiguous and does not auto-show remedies', (
    WidgetTester tester,
  ) async {
    CropType? openedGeneralGuideFor;
    final classifier = _FakeClassifier(
      logitsBuilder: (_) {
        final logits = List<double>.filled(24, -4.0);
        logits[20] = 1.2;
        logits[22] = 1.15;
        return logits;
      },
    );
    final leafBytes = _sampleLeafBytes();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: DiagnosisScreen(
            classifier: classifier,
            imageBytesPicker: (_) async => leafBytes,
            cameraPermissionRequester: () async => true,
            onOpenGeneralCropGuide: (c) => openedGeneralGuideFor = c,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Camera'));
    await tester.pumpAndSettle();

    expect(find.text(AppConstants.uncertaintyFallbackMessage), findsOneWidget);
    expect(find.text('Retake / Choose Another Image'), findsOneWidget);
    expect(find.text('Natural & Cultural Management'), findsNothing);

    await tester.ensureVisible(find.text('Open General Crop Education'));
    await tester.tap(find.text('Open General Crop Education'));
    await tester.pumpAndSettle();
    expect(openedGeneralGuideFor, CropType.tomato);
  });

  testWidgets('Handles missing model safely and denied camera permission gracefully', (
    WidgetTester tester,
  ) async {
    final brokenClassifier = _FakeClassifier(
      shouldFailInit: true,
      logitsBuilder: (_) => List<double>.filled(24, 0.0),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: DiagnosisScreen(
            classifier: brokenClassifier,
            cameraPermissionRequester: () async => false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Offline Model Unavailable'), findsOneWidget);
    expect(find.text('Retry Load'), findsOneWidget);
  });

  testWidgets('Records screening history offline, localizes screening results, and confirms history delete', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final classifier = _FakeClassifier(
      logitsBuilder: (_) {
        final logits = List<double>.filled(24, -4.0);
        logits[20] = 5.5;
        return logits;
      },
    );
    final leafBytes = _sampleLeafBytes();

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ta'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: DiagnosisScreen(
            classifier: classifier,
            imageBytesPicker: (_) async => leafBytes,
            cameraPermissionRequester: () async => true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('கேலரி'));
    await tester.tap(find.text('கேலரி'));
    await tester.pumpAndSettle();

    // Verify Tamil screening result & history entry
    expect(find.text('ஆரம்பக் கருகல்'), findsOneWidget);
    expect(find.text('சமீபத்திய ஆஃப்லைன் சோதனைகள்'), findsOneWidget);
    expect(find.text('தக்காளி: ஆரம்பக் கருகல்'), findsOneWidget);

    // Cancel preserves record; Delete removes it
    await tester.ensureVisible(find.byIcon(Icons.delete_outline));
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    expect(find.text('சேமித்த பதிவை நீக்கவா?'), findsOneWidget);

    await tester.tap(find.text('ரத்து செய்'));
    await tester.pumpAndSettle();
    expect(find.text('தக்காளி: ஆரம்பக் கருகல்'), findsOneWidget);

    await tester.ensureVisible(find.byIcon(Icons.delete_outline));
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    await tester.tap(find.text('நீக்கு'));
    await tester.pumpAndSettle();
    expect(find.text('ஆஃப்லைன் சோதனைப் பதிவுகள் இல்லை.'), findsOneWidget);
  });

  testWidgets('Handles denied gallery permission safely with localized error', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final classifier = _FakeClassifier(
      logitsBuilder: (_) => List<double>.filled(24, 0.0),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: DiagnosisScreen(
            classifier: classifier,
            galleryPermissionRequester: () async => false,
            imageBytesPicker: (_) async => _sampleLeafBytes(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Gallery'));
    await tester.tap(find.text('Gallery'));
    await tester.pumpAndSettle();

    expect(
      find.text(AppLocalizations(const Locale('en')).t('gal_perm_denied')),
      findsOneWidget,
    );
  });
}

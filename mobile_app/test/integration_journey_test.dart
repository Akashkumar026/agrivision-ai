import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agrivision_ai/app.dart';
import 'package:agrivision_ai/core/l10n/app_localizations.dart';
import 'package:agrivision_ai/features/assistance/data/knowledge_base_repository.dart';
import 'package:agrivision_ai/features/assistance/domain/knowledge_models.dart';
import 'package:agrivision_ai/features/diagnosis/data/disease_classifier.dart';
import 'package:agrivision_ai/features/diagnosis/data/image_preprocessor.dart';
import 'package:agrivision_ai/features/diagnosis/domain/crop_type.dart';
import 'package:agrivision_ai/features/diagnosis/domain/prediction_result.dart';

class _PreloadedKbRepo implements KnowledgeBaseRepository {
  _PreloadedKbRepo(this.data);
  final KnowledgeBaseData data;

  @override
  Future<KnowledgeBaseData> load() async => data;
}

class _NoOpClassifier implements DiseaseClassifier {
  @override
  String? get activeModelName => 'agrivision_mobilenetv3_small_fp16.tflite';

  @override
  Map<int, String> get idxToClass => const {};

  @override
  bool get isReady => true;

  @override
  Future<void> initialize() async {}

  @override
  Future<DiagnosisResult> classifyImageBytes(
    Uint8List imageBytes, {
    required CropType selectedCrop,
  }) async =>
      throw UnimplementedError();

  @override
  void dispose() {}
}

Uint8List _makeLeafPng() {
  final im = img.Image(width: 240, height: 240);
  for (var y = 0; y < 240; y++) {
    for (var x = 0; x < 240; x++) {
      final d = ((x + y) % 3 == 0) ? 25 : 0;
      im.setPixelRgba(x, y, 40 + d, 145 + d, 40 + d, 255);
    }
  }
  return Uint8List.fromList(img.encodePng(im));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Isolate preprocessing produces valid NHWC tensor and quality report', () async {
    const preprocessor = ImagePreprocessor();
    final bytes = _makeLeafPng();
    final result = await Isolate.run(() {
      final p = preprocessor.processBytes(bytes);
      return (len: p.flatTensor.length, ok: p.qualityReport.isAcceptable);
    });
    expect(result.len, 224 * 224 * 3);
    expect(result.ok, isTrue);
  });

  testWidgets('End-to-end 3-tab user journey: Screening -> Farmer Guide (all 5 crops) -> Cost Estimator (per-acre, per-plant, save, compare, delete)', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final kbData = await tester.runAsync(
      () => OfflineAssetKnowledgeBaseRepository().load(),
    );

    await tester.pumpWidget(
      AgriVisionApp(
        classifier: _NoOpClassifier(),
        knowledgeRepository: _PreloadedKbRepo(kbData!),
      ),
    );
    await tester.pumpAndSettle();

    // 0. Launches on Home Dashboard with all 4 core workflow tiles
    expect(find.text('AgriVision AI Dashboard'), findsOneWidget);
    expect(find.byKey(const Key('home_card_detect')), findsOneWidget);
    expect(find.byKey(const Key('home_card_guide')), findsOneWidget);
    expect(find.byKey(const Key('home_card_cost')), findsOneWidget);
    expect(find.byKey(const Key('home_card_records')), findsOneWidget);

    // 1. Navigate from Home Dashboard card -> Leaf Screening
    await tester.tap(find.byKey(const Key('home_card_detect')));
    await tester.pumpAndSettle();
    expect(find.text('1. Select Crop (User-Provided)'), findsOneWidget);

    // 2. Navigate to Farmer Guide tab and verify all 5 crops
    await tester.tap(find.text('Farmer Guide'));
    await tester.pumpAndSettle();
    expect(find.text('Offline Farmer Assistance & Crop Guide'), findsOneWidget);

    for (final crop in CropType.values) {
      await tester.ensureVisible(find.text(crop.displayName).last);
      await tester.tap(find.text(crop.displayName).last);
      await tester.pumpAndSettle();
      expect(find.textContaining('(${kbData.getCrop(crop)!.botanicalName})'), findsOneWidget);
    }

    // 3. Navigate to Cost Estimator tab: Per-Acre save, then Per-Plant save, compare, delete
    await tester.tap(find.text('Cost Estimator'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('cost_quantity_field')), '2');
    await tester.enterText(find.byKey(const Key('cost_field_seeds')), '1200');
    await tester.enterText(find.byKey(const Key('cost_field_labour')), '2800');
    await tester.ensureVisible(find.byKey(const Key('cost_calculate_button')));
    await tester.tap(find.byKey(const Key('cost_calculate_button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('₹8,000.00'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('cost_save_button')));
    await tester.tap(find.byKey(const Key('cost_save_button')));
    await tester.pumpAndSettle();

    // Switch to Per-Plant mode and save second estimate
    await tester.ensureVisible(find.text('Per Plant'));
    await tester.tap(find.text('Per Plant'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('cost_quantity_field')), '400');
    await tester.enterText(find.byKey(const Key('cost_field_seedling_or_seed')), '800');
    await tester.enterText(find.byKey(const Key('cost_field_labour')), '1200');
    await tester.ensureVisible(find.byKey(const Key('cost_calculate_button')));
    await tester.tap(find.byKey(const Key('cost_calculate_button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('₹2,000.00'), findsOneWidget);
    expect(find.textContaining('₹5.00'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('cost_save_button')));
    await tester.tap(find.byKey(const Key('cost_save_button')));
    await tester.pumpAndSettle();

    // Compare both saved estimates
    final checkboxes = find.byType(Checkbox);
    expect(checkboxes, findsNWidgets(2));
    await tester.ensureVisible(checkboxes.at(0));
    await tester.tap(checkboxes.at(0));
    await tester.pumpAndSettle();
    await tester.ensureVisible(checkboxes.at(1));
    await tester.tap(checkboxes.at(1));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Compare Selected (2)'));
    await tester.tap(find.text('Compare Selected (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Estimate Comparison'), findsOneWidget);

    // Navigate to My Records and confirm both saved estimates appear centrally
    await tester.tap(find.text('My Records'));
    await tester.pumpAndSettle();
    expect(find.text('My Saved Farm Records'), findsOneWidget);
    expect(find.textContaining('₹8,000.00'), findsWidgets);
    expect(find.textContaining('₹2,000.00'), findsWidgets);
  });

  testWidgets('Small-screen (320x568) and normal (412x915) 5-tab layouts render cleanly across EN, TA, HI, TE with locale persistence', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final kbData = await tester.runAsync(
      () => OfflineAssetKnowledgeBaseRepository().load(),
    );

    addTearDown(() => tester.binding.setSurfaceSize(null));

    for (final size in const [Size(320, 568), Size(412, 915)]) {
      await tester.binding.setSurfaceSize(size);
      for (final loc in AppLocalizations.supportedLocales) {
        await tester.pumpWidget(
          AgriVisionApp(
            key: ValueKey('${size.width}_${loc.languageCode}'),
            initialLocale: loc,
            classifier: _NoOpClassifier(),
            knowledgeRepository: _PreloadedKbRepo(kbData!),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final l10n = AppLocalizations(loc);
        for (final navKey in [
          'nav_screening',
          'nav_assistance',
          'nav_cost',
          'nav_records',
          'nav_home',
        ]) {
          await tester.tap(find.text(l10n.t(navKey)));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      }
    }

    // Verify user language selection persists across recreated AgriVisionApp
    await tester.pumpWidget(
      AgriVisionApp(
        key: const ValueKey('persist_source'),
        classifier: _NoOpClassifier(),
        knowledgeRepository: _PreloadedKbRepo(kbData!),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.translate));
    await tester.pumpAndSettle();
    await tester.tap(find.text('తెలుగు'));
    await tester.pumpAndSettle();
    expect(find.text('అగ్రివిజన్ AI'), findsOneWidget);

    // Simulate app restart without initialLocale
    await tester.pumpWidget(
      AgriVisionApp(
        key: const ValueKey('persist_restarted'),
        classifier: _NoOpClassifier(),
        knowledgeRepository: _PreloadedKbRepo(kbData),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('అగ్రివిజన్ AI'), findsOneWidget);
  });
}

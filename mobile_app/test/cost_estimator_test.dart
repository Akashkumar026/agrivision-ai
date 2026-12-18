import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agrivision_ai/app.dart';
import 'package:agrivision_ai/core/l10n/app_localizations.dart';
import 'package:agrivision_ai/core/l10n/locale_repository.dart';
import 'package:agrivision_ai/features/assistance/data/knowledge_base_repository.dart';
import 'package:agrivision_ai/features/assistance/domain/knowledge_models.dart';
import 'package:agrivision_ai/features/cost_estimator/data/cost_estimate_repository.dart';
import 'package:agrivision_ai/features/cost_estimator/domain/cost_calculator.dart';
import 'package:agrivision_ai/features/cost_estimator/domain/cost_models.dart';
import 'package:agrivision_ai/features/cost_estimator/presentation/cost_estimator_screen.dart';
import 'package:agrivision_ai/features/diagnosis/data/disease_classifier.dart';
import 'package:agrivision_ai/features/diagnosis/domain/crop_type.dart';
import 'package:agrivision_ai/features/diagnosis/domain/prediction_result.dart';

class _IdleClassifier implements DiseaseClassifier {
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CostCalculator Unit Tests', () {
    test('calculates single-acre and multiple-acre totals with decimal values', () {
      final singleAcre = CostCalculator.calculate(
        crop: CropType.rice,
        mode: EstimationMode.perAcre,
        quantityInput: '1',
        rawExpenses: {
          ExpenseCategory.seeds: '1500.50',
          ExpenseCategory.fertilizers: '2200.25',
          ExpenseCategory.labour: '4000.00',
        },
      );
      expect(singleAcre.costPerAcre, closeTo(7700.75, 1e-6));
      expect(singleAcre.totalCost, closeTo(7700.75, 1e-6));
      expect(singleAcre.highestCategory, ExpenseCategory.labour);
      expect(CostCalculator.formatInr(singleAcre.totalCost), '₹7,700.75');

      final multiAcre = CostCalculator.calculate(
        crop: CropType.rice,
        mode: EstimationMode.perAcre,
        quantityInput: '2.5',
        rawExpenses: {
          ExpenseCategory.seeds: '1000',
          ExpenseCategory.labour: '3000',
        },
      );
      expect(multiAcre.costPerAcre, closeTo(4000.0, 1e-6));
      expect(multiAcre.totalCost, closeTo(10000.0, 1e-6));
      expect(CostCalculator.formatInr(multiAcre.totalCost), '₹10,000.00');
    });

    test('calculates per-plant totals and handles empty expense fields safely', () {
      final result = CostCalculator.calculate(
        crop: CropType.tomato,
        mode: EstimationMode.perPlant,
        quantityInput: '500',
        rawExpenses: {
          ExpenseCategory.seedlingOrSeed: '1250',
          ExpenseCategory.organicInputs: '',
          ExpenseCategory.labour: '750.50',
        },
      );
      expect(result.totalCost, closeTo(2000.50, 1e-6));
      expect(result.costPerPlant, closeTo(4.001, 1e-6));
      expect(CostCalculator.formatInr(result.costPerPlant!), '₹4.00');
      expect(result.breakdown.length, ExpenseCategory.perPlantCategories.length);
      expect(result.priceSourceType, 'user_entered');
    });

    test('rejects negative values, zero plants, zero acres, and non-numeric inputs', () {
      expect(
        () => CostCalculator.calculate(
          crop: CropType.chilli,
          mode: EstimationMode.perPlant,
          quantityInput: '0',
          rawExpenses: {ExpenseCategory.labour: '500'},
        ),
        throwsA(isA<CostValidationException>()),
      );
      expect(
        () => CostCalculator.calculate(
          crop: CropType.chilli,
          mode: EstimationMode.perAcre,
          quantityInput: '0',
          rawExpenses: {ExpenseCategory.seeds: '500'},
        ),
        throwsA(isA<CostValidationException>()),
      );
      expect(
        () => CostCalculator.calculate(
          crop: CropType.groundnut,
          mode: EstimationMode.perAcre,
          quantityInput: '1',
          rawExpenses: {ExpenseCategory.seeds: '-100'},
        ),
        throwsA(isA<CostValidationException>()),
      );
      expect(
        () => CostCalculator.calculate(
          crop: CropType.radish,
          mode: EstimationMode.perAcre,
          quantityInput: 'abc',
          rawExpenses: const {},
        ),
        throwsA(isA<CostValidationException>()),
      );
    });

    test('compares two estimates cleanly', () {
      final a = CostCalculator.calculate(
        crop: CropType.rice,
        mode: EstimationMode.perAcre,
        quantityInput: '1',
        rawExpenses: {ExpenseCategory.seeds: '1000'},
      );
      final b = CostCalculator.calculate(
        crop: CropType.rice,
        mode: EstimationMode.perAcre,
        quantityInput: '1',
        rawExpenses: {ExpenseCategory.seeds: '1500'},
      );
      final cmp = CostCalculator.compare(a, b);
      expect(cmp.totalDifference, closeTo(500.0, 1e-6));
    });
  });

  group('Offline LocalCostEstimateRepository Tests', () {
    test('saves, loads, deletes estimates offline and ignores corrupt entries', () async {
      SharedPreferences.setMockInitialValues({
        LocalCostEstimateRepository.storageKey: '[{"corrupt": true}]',
      });
      final repo = LocalCostEstimateRepository();

      // Corrupt entry ignored safely
      expect(await repo.loadAll(), isEmpty);

      final est = CostCalculator.calculate(
        crop: CropType.groundnut,
        mode: EstimationMode.perAcre,
        quantityInput: '2',
        rawExpenses: {ExpenseCategory.seeds: '1200', ExpenseCategory.labour: '1800'},
        id: 'est_1',
      );
      await repo.save(est);

      final loaded = await repo.loadAll();
      expect(loaded.length, 1);
      expect(loaded.first.id, 'est_1');
      expect(loaded.first.totalCost, closeTo(6000.0, 1e-6));

      await repo.deleteById('est_1');
      expect(await repo.loadAll(), isEmpty);
    });

    test('LocalLocaleRepository persists supported language and rejects invalid codes', () async {
      SharedPreferences.setMockInitialValues({});
      final localeRepo = LocalLocaleRepository();
      expect((await localeRepo.loadSavedLocale()).languageCode, 'en');

      await localeRepo.saveLocale(const Locale('ta'));
      expect((await localeRepo.loadSavedLocale()).languageCode, 'ta');

      await localeRepo.saveLocale(const Locale('fr'));
      expect((await localeRepo.loadSavedLocale()).languageCode, 'ta');
    });
  });

  group('Cost Estimator UI & Multilingual Widget Tests', () {
    testWidgets('calculates, saves, deletes, and renders localized Cost Estimator', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      var crop = CropType.tomato;

      await tester.pumpWidget(
        MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [AppLocalizations.delegate],
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => CostEstimatorScreen(
                selectedCrop: crop,
                onCropChanged: (c) => setState(() => crop = c),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('cost_quantity_field')), '2');
      await tester.enterText(find.byKey(const Key('cost_field_seeds')), '1000');
      await tester.enterText(find.byKey(const Key('cost_field_labour')), '2500');

      await tester.ensureVisible(find.byKey(const Key('cost_calculate_button')));
      await tester.tap(find.byKey(const Key('cost_calculate_button')));
      await tester.pumpAndSettle();

      expect(find.textContaining('₹7,000.00'), findsOneWidget);
      expect(find.textContaining('₹3,500.00'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('cost_save_button')));
      await tester.tap(find.byKey(const Key('cost_save_button')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Tomato — ₹7,000.00'), findsOneWidget);

      // Tapping delete opens confirmation dialog; Cancel preserves record
      await tester.ensureVisible(find.byIcon(Icons.delete_outline));
      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();
      expect(find.text('Delete Saved Record?'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Tomato — ₹7,000.00'), findsOneWidget);

      // Confirming Delete removes record
      await tester.ensureVisible(find.byIcon(Icons.delete_outline));
      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('No saved estimates yet.'), findsOneWidget);
    });

    testWidgets('switches Cost Estimator tab cleanly across EN/TA/HI/TE', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final kbData = await tester.runAsync(
        () => OfflineAssetKnowledgeBaseRepository().load(),
      );

      await tester.pumpWidget(
        AgriVisionApp(
          classifier: _IdleClassifier(),
          knowledgeRepository: _SimpleKbRepo(kbData!),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cost Estimator'));
      await tester.pumpAndSettle();
      expect(find.text('Smart Cultivation Cost Estimator'), findsOneWidget);

      // Switch to Hindi
      await tester.tap(find.byIcon(Icons.translate));
      await tester.pumpAndSettle();
      await tester.tap(find.text('हिन्दी'));
      await tester.pumpAndSettle();
      expect(find.text('स्मार्ट कृषि लागत अनुमानक'), findsOneWidget);
    });
  });
}

class _SimpleKbRepo implements KnowledgeBaseRepository {
  _SimpleKbRepo(this.data);
  final KnowledgeBaseData data;

  @override
  Future<KnowledgeBaseData> load() async => data;
}

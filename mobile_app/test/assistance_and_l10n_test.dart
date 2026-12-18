import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:agrivision_ai/app.dart';
import 'package:agrivision_ai/core/l10n/app_localizations.dart';
import 'package:agrivision_ai/features/assistance/data/knowledge_base_repository.dart';
import 'package:agrivision_ai/features/assistance/domain/knowledge_models.dart';
import 'package:agrivision_ai/features/assistance/presentation/assistance_screen.dart';
import 'package:agrivision_ai/features/diagnosis/data/disease_classifier.dart';
import 'package:agrivision_ai/features/diagnosis/domain/crop_type.dart';
import 'package:agrivision_ai/features/diagnosis/domain/prediction_result.dart';

class _EmptyKbBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    throw Exception('Missing KB asset: $key');
  }
}

class _InvalidJsonKbBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    return ByteData.sublistView(Uint8List.fromList('{bad json'.codeUnits));
  }
}

class _IdleFakeClassifier implements DiseaseClassifier {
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
  }) async {
    throw UnimplementedError();
  }

  @override
  void dispose() {}
}

class _PreloadedKbRepo implements KnowledgeBaseRepository {
  _PreloadedKbRepo(this.data);
  final KnowledgeBaseData data;

  @override
  Future<KnowledgeBaseData> load() async => data;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Offline Knowledge Base Repository Tests', () {
    test('loads all 5 crops, diseases, remedies, procedures, sources, and translations', () async {
      final repo = OfflineAssetKnowledgeBaseRepository();
      final data = await repo.load();

      expect(data.crops.length, 5);
      for (final crop in CropType.values) {
        expect(data.getCrop(crop), isNotNull);
        expect(data.diseasesForCrop(crop), isNotEmpty);
        for (final lang in ['ta', 'hi', 'te']) {
          expect(data.cropTranslations[crop]?[lang], isNotNull);
          expect(data.localizedOverview(crop, lang), isNotEmpty);
          expect(data.localizedTip(crop, lang), isNotEmpty);
        }
      }

      expect(data.diseases.length, 20);
      expect(data.procedures.length, 3);
      expect(data.sourcesById.length, 4);

      for (final d in data.diseases) {
        expect(d.prevention, isNotEmpty);
        expect(d.sourceIds, isNotEmpty);
        expect(data.remediesForDisease(d), isNotEmpty);
        for (final r in data.remediesForDisease(d)) {
          if (r.category == RemedyCategory.chemical) {
            expect(r.verificationStatus, 'requires_label_verification');
            expect(r.safeGuidance, RemedyEntry.unverifiedChemicalFallback);
          }
        }
      }
    });

    test('missing or malformed knowledge base fails safely with KnowledgeBaseException', () async {
      final missingRepo =
          OfflineAssetKnowledgeBaseRepository(bundle: _EmptyKbBundle());
      await expectLater(
        missingRepo.load(),
        throwsA(isA<KnowledgeBaseException>()),
      );

      final corruptRepo =
          OfflineAssetKnowledgeBaseRepository(bundle: _InvalidJsonKbBundle());
      await expectLater(
        corruptRepo.load(),
        throwsA(isA<KnowledgeBaseException>()),
      );
    });
  });

  group('Remedy Safety Restriction Tests', () {
    test('unverified chemical remedy always returns safe verification fallback', () {
      const unverifiedChem = RemedyEntry(
        remedyId: 'chem_test',
        category: RemedyCategory.chemical,
        title: 'Test Chemical',
        guidance: 'Do not expose unverified dosage',
        sourceIds: ['cibrc_dppqs'],
        verificationStatus: 'pending_expert_verification',
      );
      expect(unverifiedChem.safeGuidance, RemedyEntry.unverifiedChemicalFallback);
    });
  });

  group('Multilingual & Farmer Assistance UI Tests', () {
    testWidgets('renders offline crop guide, expands disease safely, and enforces chemical warning', (
      WidgetTester tester,
    ) async {
      final realData = await tester.runAsync(
        () => OfflineAssetKnowledgeBaseRepository().load(),
      );
      var selected = CropType.rice;
      await tester.pumpWidget(
        MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [AppLocalizations.delegate],
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => FarmerAssistanceScreen(
                selectedCrop: selected,
                onCropChanged: (c) => setState(() => selected = c),
                repository: _PreloadedKbRepo(realData!),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Offline Farmer Assistance & Crop Guide'), findsOneWidget);
      expect(find.text('Rice Leaf Blast'), findsOneWidget);

      // Expand Rice Leaf Blast to inspect Natural, Biological, and Chemical safety notice
      await tester.ensureVisible(find.text('Rice Leaf Blast'));
      await tester.tap(find.text('Rice Leaf Blast'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Natural & Cultural Management'), findsOneWidget);
      expect(find.textContaining('Biological Management'), findsOneWidget);
      expect(find.text(RemedyEntry.unverifiedChemicalFallback), findsOneWidget);
    });

    testWidgets('switches app languages dynamically between EN, TA, HI, TE', (
      WidgetTester tester,
    ) async {
      final realData = await tester.runAsync(
        () => OfflineAssetKnowledgeBaseRepository().load(),
      );
      await tester.pumpWidget(
        AgriVisionApp(
          classifier: _IdleFakeClassifier(),
          knowledgeRepository: _PreloadedKbRepo(realData!),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('AgriVision AI'), findsOneWidget);
      expect(find.text('Leaf Screening'), findsOneWidget);
      expect(find.text('Farmer Guide'), findsOneWidget);

      // Switch to Tamil
      await tester.tap(find.byIcon(Icons.translate));
      await tester.pumpAndSettle();
      await tester.tap(find.text('தமிழ்'));
      await tester.pumpAndSettle();
      expect(find.text('அக்ரிவிஷன் AI'), findsOneWidget);
      expect(find.text('உழவர் வழிகாட்டி'), findsOneWidget);

      // Switch to Hindi
      await tester.tap(find.byIcon(Icons.translate));
      await tester.pumpAndSettle();
      await tester.tap(find.text('हिन्दी'));
      await tester.pumpAndSettle();
      expect(find.text('एग्रीविजन AI'), findsOneWidget);
      expect(find.text('किसान सहायता'), findsOneWidget);

      // Switch to Telugu and open Farmer Guide tab to verify translation notice
      await tester.tap(find.byIcon(Icons.translate));
      await tester.pumpAndSettle();
      await tester.tap(find.text('తెలుగు'));
      await tester.pumpAndSettle();
      expect(find.text('అగ్రివిజన్ AI'), findsOneWidget);

      await tester.tap(find.text('రైతు సహాయం'));
      await tester.pumpAndSettle();
      expect(find.textContaining('అనువాద గమనిక'), findsOneWidget);
    });
  });
}

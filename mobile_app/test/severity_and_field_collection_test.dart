import 'package:agrivision_ai/core/l10n/app_localizations.dart';
import 'package:agrivision_ai/core/theme/app_theme.dart';
import 'package:agrivision_ai/features/diagnosis/data/field_collection_repository.dart';
import 'package:agrivision_ai/features/diagnosis/domain/crop_type.dart';
import 'package:agrivision_ai/features/diagnosis/domain/severity_estimate.dart';
import 'package:agrivision_ai/features/diagnosis/presentation/widgets/field_collection_card.dart';
import 'package:agrivision_ai/features/diagnosis/presentation/widgets/severity_pending_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('SeverityEstimate Pending Validation & Segmentation Guards', () {
    test('default SeverityEstimate is pendingValidation with null percentage', () {
      const pending = SeverityEstimate.pendingValidation();
      expect(pending.status, SeverityEstimateStatus.pendingValidation);
      expect(pending.band, SeverityBand.unvalidated);
      expect(pending.visibleLeafAffectedPercent, isNull);
      expect(pending.isValidated, isFalse);
      expect(pending.isLeafScopedOnly, isTrue);
    });

    test('fromValidatedSegmentation validates background exclusion and calibrated bands', () {
      final low = SeverityEstimate.fromValidatedSegmentation(
        leafPixelsExcludingBackground: 1000,
        affectedLesionPixels: 80,
        moderateThresholdPercent: 15.0,
        highThresholdPercent: 40.0,
        validationReference: 'ICAR_mask_benchmark_v1',
      );
      expect(low.isValidated, isTrue);
      expect(low.band, SeverityBand.low);
      expect(low.visibleLeafAffectedPercent, 8.0);

      final high = SeverityEstimate.fromValidatedSegmentation(
        leafPixelsExcludingBackground: 1000,
        affectedLesionPixels: 450,
        moderateThresholdPercent: 15.0,
        highThresholdPercent: 40.0,
        validationReference: 'ICAR_mask_benchmark_v1',
      );
      expect(high.band, SeverityBand.high);
      expect(high.visibleLeafAffectedPercent, 45.0);

      expect(
        () => SeverityEstimate.fromValidatedSegmentation(
          leafPixelsExcludingBackground: 0,
          affectedLesionPixels: 10,
          moderateThresholdPercent: 15.0,
          highThresholdPercent: 40.0,
          validationReference: 'ref',
        ),
        throwsArgumentError,
      );
      expect(
        () => SeverityEstimate.fromValidatedSegmentation(
          leafPixelsExcludingBackground: 100,
          affectedLesionPixels: 10,
          moderateThresholdPercent: 15.0,
          highThresholdPercent: 40.0,
          validationReference: '',
        ),
        throwsArgumentError,
      );
    });

    testWidgets('SeverityPendingCard renders pending status in EN/TA/HI/TE without overflow',
        (tester) async {
      const pending = SeverityEstimate.pendingValidation();
      for (final loc in AppLocalizations.supportedLocales) {
        await tester.binding.setSurfaceSize(const Size(320, 600));
        final l10n = AppLocalizations(loc);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            locale: loc,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: SeverityPendingCard(severity: pending, l10n: l10n),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(l10n.t('severity_title')), findsOneWidget);
        expect(find.text(l10n.t('severity_status_pending')), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      await tester.binding.setSurfaceSize(null);
    });
  });

  group('FieldCollectionRepository & FieldCollectionCard (30+ Target Workflow)', () {
    test('starts honestly at 0 entries, saves genuine team logs, and exports valid CSV', () async {
      SharedPreferences.setMockInitialValues({});
      final repo = LocalFieldCollectionRepository();

      expect(await repo.loadAll(), isEmpty);
      final emptyCsv = await repo.exportCsv();
      expect(emptyCsv.split('\n').length, 1);

      await repo.addEntry(
        FieldPhotoEntry(
          imageId: 'team_rice_001',
          crop: CropType.rice,
          suspectedCondition: 'Leaf Blast',
          captureDate: DateTime(2026, 12, 18),
          collectionMethod: 'phone_camera',
          locationDistrictState: 'Thanjavur, TN',
          lightingCondition: 'daylight',
          distanceFraming: 'close_up',
        ),
      );

      final loaded = await repo.loadAll();
      expect(loaded.length, 1);
      expect(loaded.first.verificationStatus, 'pending_expert_review');
      expect(loaded.first.datasetSplit, 'field_validation');

      final csv = await repo.exportCsv();
      expect(csv.split('\n').length, 2);
      expect(csv.contains('team_rice_001'), isTrue);
      expect(csv.contains('Thanjavur, TN'), isTrue);

      await repo.deleteById('team_rice_001');
      expect(await repo.loadAll(), isEmpty);
    });

    testWidgets('FieldCollectionCard shows 0 / 30 progress and logs entry interactively',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.binding.setSurfaceSize(const Size(360, 720));

      await tester.pumpWidget(
        const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(12),
              child: FieldCollectionCard(
                selectedCrop: CropType.tomato,
                hasImageSelected: true,
                suggestedCondition: 'Early Blight',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('0 / 30 (30 remaining)'), findsOneWidget);
      await tester.tap(find.text('Log This Photo to Register'));
      await tester.pumpAndSettle();

      expect(find.textContaining('1 / 30 (29 remaining)'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.binding.setSurfaceSize(null);
    });
  });
}

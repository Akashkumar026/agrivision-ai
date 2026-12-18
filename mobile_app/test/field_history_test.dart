import 'dart:convert';

import 'package:agrivision_ai/core/l10n/app_localizations.dart';
import 'package:agrivision_ai/core/theme/app_theme.dart';
import 'package:agrivision_ai/features/cost_estimator/data/cost_estimate_repository.dart';
import 'package:agrivision_ai/features/diagnosis/data/screening_history_repository.dart';
import 'package:agrivision_ai/features/diagnosis/domain/crop_type.dart';
import 'package:agrivision_ai/features/records/data/field_history_repository.dart';
import 'package:agrivision_ai/features/records/domain/field_record_models.dart';
import 'package:agrivision_ai/features/records/presentation/my_records_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('LocalFieldHistoryRepository Migration, Isolation & Filtering', () {
    test('migrates legacy v1-v3 screening history idempotently into default plot',
        () async {
      final legacyList = [
        ScreeningHistoryRecord(
          id: 'legacy_1',
          createdAt: DateTime(2026, 12, 10, 8, 30),
          selectedCrop: CropType.rice,
          topWithinLabel: 'rice/leaf_blast',
          topSoftmaxScore: 0.88,
          withinCropMargin: 0.65,
          isReliable: true,
          inferenceMs: 24,
        ).toJson(),
      ];
      SharedPreferences.setMockInitialValues({
        LocalScreeningHistoryRepository.storageKey: jsonEncode(legacyList),
      });

      final repo = LocalFieldHistoryRepository();
      final fields = await repo.loadFields();
      expect(fields.length, 1);
      expect(fields.first.fieldId, LocalFieldHistoryRepository.defaultLegacyFieldId);

      final migrated = await repo.loadRecords();
      expect(migrated.length, 1);
      expect(migrated.first.recordId, 'mig_legacy_1');
      expect(migrated.first.crop, CropType.rice);
      expect(migrated.first.isUncertain, isFalse);

      // Reload again -> idempotent (never duplicates migrated records)
      final reloaded = await repo.loadRecords();
      expect(reloaded.length, 1);
    });

    test('isolates records across fields and filters by crop, status, date, and delete',
        () async {
      SharedPreferences.setMockInitialValues({});
      final repo = LocalFieldHistoryRepository();
      final now = DateTime(2026, 12, 18, 12, 0);

      final northField = FieldProfile(
        fieldId: 'fld_north',
        fieldName: 'North Paddy',
        primaryCrop: CropType.rice,
        createdAt: now.subtract(const Duration(days: 20)),
      );
      final southField = FieldProfile(
        fieldId: 'fld_south',
        fieldName: 'South Tomato',
        primaryCrop: CropType.tomato,
        createdAt: now.subtract(const Duration(days: 10)),
      );
      await repo.saveField(northField);
      await repo.saveField(southField);

      await repo.saveRecord(
        FieldScreeningRecord(
          recordId: 'r_north_1',
          fieldId: northField.fieldId,
          fieldName: northField.fieldName,
          crop: CropType.rice,
          predictedLabel: 'rice/leaf_blast',
          confidence: 0.91,
          calibratedConfidence: 0.95,
          isUncertain: false,
          createdAt: now.subtract(const Duration(days: 2)),
          notes: 'Upper leaf sample',
        ),
      );
      await repo.saveRecord(
        FieldScreeningRecord(
          recordId: 'r_south_1',
          fieldId: southField.fieldId,
          fieldName: southField.fieldName,
          crop: CropType.tomato,
          predictedLabel: 'tomato/early_blight',
          confidence: 0.44,
          isUncertain: true,
          createdAt: now.subtract(const Duration(days: 18)),
        ),
      );

      final northOnly = await repo.loadRecords(fieldId: 'fld_north');
      expect(northOnly.length, 1);
      expect(northOnly.first.recordId, 'r_north_1');

      final southUncertain = await repo.loadRecords(
        fieldId: 'fld_south',
        statusFilter: FieldRecordStatusFilter.uncertainOnly,
      );
      expect(southUncertain.length, 1);

      final last7 = await repo.loadRecords(
        dateFilter: FieldRecordDateFilter.last7Days,
        nowOverride: now,
      );
      expect(last7.length, 1);
      expect(last7.first.recordId, 'r_north_1');

      await repo.deleteRecord('r_north_1');
      expect(await repo.loadRecords(fieldId: 'fld_north'), isEmpty);
      expect((await repo.loadRecords()).length, 1);
    });
  });

  group('MyRecordsScreen Field Timeline, Comparison & Small-Screen L10n', () {
    testWidgets(
        'renders timeline, supports 2-record comparison with disclaimer, and fits 320px in EN/TA/HI/TE',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final fieldRepo = LocalFieldHistoryRepository();
      final plot = FieldProfile(
        fieldId: 'fld_east',
        fieldName: 'East Chili Plot',
        primaryCrop: CropType.chilli,
        createdAt: DateTime(2026, 12, 1),
      );
      await fieldRepo.saveField(plot);
      await fieldRepo.saveRecord(
        FieldScreeningRecord(
          recordId: 'rec_1',
          fieldId: plot.fieldId,
          fieldName: plot.fieldName,
          crop: CropType.chilli,
          predictedLabel: 'chilli/healthy',
          confidence: 0.90,
          isUncertain: false,
          createdAt: DateTime(2026, 12, 10),
        ),
      );
      await fieldRepo.saveRecord(
        FieldScreeningRecord(
          recordId: 'rec_2',
          fieldId: plot.fieldId,
          fieldName: plot.fieldName,
          crop: CropType.chilli,
          predictedLabel: 'chilli/cercospora_leaf_spot',
          confidence: 0.62,
          isUncertain: true,
          createdAt: DateTime(2026, 12, 15),
        ),
      );

      for (final loc in AppLocalizations.supportedLocales) {
        await tester.binding.setSurfaceSize(const Size(320, 640));
        final l10n = AppLocalizations(loc);
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(loc.languageCode),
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
              body: MyRecordsScreen(
                screenings: const [],
                costEstimates: const [],
                screeningRepository: LocalScreeningHistoryRepository(),
                costRepository: LocalCostEstimateRepository(),
                fieldHistoryRepository: fieldRepo,
                onRecordsChanged: () async {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(l10n.t('field_timeline_title')), findsOneWidget);
        expect(find.byType(Checkbox), findsNWidgets(2));

        // Select both records in EN to trigger Side-by-Side comparison
        if (loc.languageCode == 'en') {
          await tester.ensureVisible(find.byType(Checkbox).at(0));
          await tester.tap(find.byType(Checkbox).at(0));
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.byType(Checkbox).at(1));
          await tester.tap(find.byType(Checkbox).at(1));
          await tester.pumpAndSettle();
          expect(find.text(l10n.t('field_compare_title')), findsOneWidget);
          expect(find.text(l10n.t('field_compare_disclaimer')), findsOneWidget);
        }

        expect(tester.takeException(), isNull);
      }
      await tester.binding.setSurfaceSize(null);
    });
  });
}

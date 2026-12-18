import 'dart:typed_data';

import 'package:agrivision_ai/core/constants/app_constants.dart';
import 'package:agrivision_ai/core/l10n/app_localizations.dart';
import 'package:agrivision_ai/core/theme/app_theme.dart';
import 'package:agrivision_ai/features/diagnosis/data/gradcam_generator.dart';
import 'package:agrivision_ai/features/diagnosis/presentation/widgets/gradcam_heatmap_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Uint8List _makeTestLeafPng({int size = 64}) {
  final image = img.Image(width: size, height: size);
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      image.setPixelRgb(x, y, 40, 150, 50);
    }
  }
  return Uint8List.fromList(img.encodePng(image));
}

ClassifierHeadWeights _buildToyHead({
  required int featureDim,
  required int hiddenDim,
  required int numClasses,
}) {
  final w1 = Float32List(hiddenDim * featureDim);
  final b1 = Float32List(hiddenDim);
  final w2 = Float32List(numClasses * hiddenDim);
  final b2 = Float32List(numClasses);

  // Positive weight pathway targeting class 1 from channel 0 & 1
  for (var h = 0; h < hiddenDim; h++) {
    w1[h * featureDim + 0] = 1.2 + 0.1 * h;
    w1[h * featureDim + 1] = 0.6;
    b1[h] = 0.25;
    w2[1 * hiddenDim + h] = 0.9;
    w2[0 * hiddenDim + h] = -0.3;
  }
  return ClassifierHeadWeights(
    featureDim: featureDim,
    hiddenDim: hiddenDim,
    numClasses: numClasses,
    w1: w1,
    b1: b1,
    w2: w2,
    b2: b2,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('GradCamGenerator Asset & Math Verification', () {
    test('bundled classifier_head.bin matches expected 576->1024->24 byte layout',
        () async {
      final raw = await rootBundle.load(AppConstants.classifierHeadAsset);
      final bytes = raw.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes);
      expect(
        bytes.length,
        ClassifierHeadWeights.expectedByteLength(
          featureDim: 576,
          hiddenDim: 1024,
          numClasses: 24,
        ),
      );
      final weights = ClassifierHeadWeights.fromBytes(bytes);
      expect(weights.featureDim, 576);
      expect(weights.hiddenDim, 1024);
      expect(weights.numClasses, 24);
    });

    test('computeGrid7x7 localizes active spatial cell cleanly to peak 1.0', () {
      const fDim = 4;
      const hDim = 6;
      const nCls = 3;
      final weights = _buildToyHead(
        featureDim: fDim,
        hiddenDim: hDim,
        numClasses: nCls,
      );

      final fmap = Float32List(7 * 7 * fDim);
      // Put strong activation strictly at spatial cell (row=1, col=5)
      const peakRow = 1;
      const peakCol = 5;
      const peakIdx = (peakRow * 7 + peakCol) * fDim;
      fmap[peakIdx + 0] = 3.5;
      fmap[peakIdx + 1] = 2.0;
      // Smaller background activation at (4, 2)
      const bgIdx = (4 * 7 + 2) * fDim;
      fmap[bgIdx + 0] = 0.7;

      final grid = GradCamGenerator.computeGrid7x7(
        convFeaturesNhwc: fmap,
        targetClassIndex: 1,
        weights: weights,
      );
      expect(grid.length, 49);
      expect(grid[peakRow * 7 + peakCol], closeTo(1.0, 1e-6));
      expect(grid[bgIdx ~/ fDim], greaterThan(0.05));
      expect(grid[bgIdx ~/ fDim], lessThan(0.5));
      expect(grid[0], equals(0.0));
    });

    test('renderOverlayPng outputs valid 224x224 transparent PNG overlay', () {
      final grid = List<double>.filled(49, 0.0);
      grid[3 * 7 + 3] = 1.0; // hotspot center
      final png = GradCamGenerator.renderOverlayPng(grid, outSize: 224);
      final decoded = img.decodePng(png);
      expect(decoded, isNotNull);
      expect(decoded!.width, 224);
      expect(decoded.height, 224);

      // Corner (0,0) has near-zero heatmap activation -> fully transparent
      final cornerPixel = decoded.getPixel(0, 0);
      expect(cornerPixel.a, lessThan(20));

      // Center (112,112) has peak activation -> dark-red/crimson jet peak with high alpha
      final centerPixel = decoded.getPixel(112, 112);
      expect(centerPixel.a, greaterThan(150));
      expect(centerPixel.r, greaterThan(120));
      expect(centerPixel.b, lessThan(30));
    });
  });

  group('GradCamHeatmapCard UI & Localization', () {
    testWidgets(
        'renders interactive modes, opacity slider, legend, and non-segmentation disclaimer at 320px across EN/TA/HI/TE',
        (tester) async {
      final origBytes = _makeTestLeafPng();
      final grid = List<double>.filled(49, 0.15);
      grid[24] = 1.0;
      final overlayBytes = GradCamGenerator.renderOverlayPng(grid);
      final explanation = GradCamExplanation(
        grid7x7: grid,
        targetClassIndex: 5,
        overlayPngBytes: overlayBytes,
      );

      for (final loc in AppLocalizations.supportedLocales) {
        await tester.binding.setSurfaceSize(const Size(320, 640));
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
                child: GradCamHeatmapCard(
                  key: ValueKey(loc.languageCode),
                  originalImageBytes: origBytes,
                  explanation: explanation,
                  l10n: l10n,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(l10n.t('gradcam_title')), findsOneWidget);
        expect(find.text(l10n.t('gradcam_disclaimer')), findsOneWidget);
        expect(find.text(l10n.t('gradcam_legend_low')), findsOneWidget);
        expect(find.text(l10n.t('gradcam_legend_high')), findsOneWidget);
        expect(find.byType(Slider), findsOneWidget);

        // Toggle Compare (side-by-side) and Original modes
        await tester.tap(
          find.widgetWithText(ChoiceChip, l10n.t('gradcam_mode_split')),
        );
        await tester.pumpAndSettle();
        expect(find.byType(Slider), findsOneWidget);

        await tester.tap(
          find.widgetWithText(ChoiceChip, l10n.t('gradcam_mode_original')),
        );
        await tester.pumpAndSettle();
        expect(find.byType(Slider), findsNothing);

        expect(tester.takeException(), isNull);
      }
      await tester.binding.setSurfaceSize(null);
    });
  });
}

import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../domain/prediction_result.dart';

class PreprocessedImage {
  const PreprocessedImage({
    required this.flatTensor,
    required this.inputSize,
    required this.nhwc,
    required this.qualityReport,
    this.modelViewPngBytes,
  });

  final Float32List flatTensor;
  final int inputSize;
  final bool nhwc;
  final ImageQualityReport qualityReport;

  /// Exact 224x224 oriented center-square RGB leaf preview seen by the model,
  /// guaranteeing 1:1 pixel alignment with the Grad-CAM overlay.
  final Uint8List? modelViewPngBytes;

  /// Reshapes flat float buffer into `[1, H, W, 3]` (NHWC) or `[1, 3, H, W]` (NCHW).
  List<dynamic> toNestedInput() {
    if (nhwc) {
      final rows = List.generate(inputSize, (y) {
        return List.generate(inputSize, (x) {
          final base = (y * inputSize + x) * 3;
          return <double>[
            flatTensor[base],
            flatTensor[base + 1],
            flatTensor[base + 2],
          ];
        });
      });
      return [rows];
    }
    final planeSize = inputSize * inputSize;
    final channels = List.generate(3, (c) {
      return List.generate(inputSize, (y) {
        return List.generate(inputSize, (x) {
          return flatTensor[c * planeSize + y * inputSize + x];
        });
      });
    });
    return [channels];
  }
}

enum InvalidImageReason {
  empty,
  corrupt,
  tooSmall,
}

class InvalidImageException implements Exception {
  InvalidImageException(
    this.message, {
    this.reason = InvalidImageReason.corrupt,
    this.width,
    this.height,
  });

  final String message;
  final InvalidImageReason reason;
  final int? width;
  final int? height;

  @override
  String toString() => message;
}

/// Decodes, assesses basic quality heuristics, resizes, and normalizes images offline.
class ImagePreprocessor {
  const ImagePreprocessor({
    this.inputSize = 224,
    this.mean = const [0.485, 0.456, 0.406],
    this.std = const [0.229, 0.224, 0.225],
    this.nhwc = true,
  });

  final int inputSize;
  final List<double> mean;
  final List<double> std;
  final bool nhwc;

  PreprocessedImage processBytes(Uint8List bytes) {
    if (bytes.isEmpty) {
      throw InvalidImageException(
        'Selected image file is empty.',
        reason: InvalidImageReason.empty,
      );
    }
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw InvalidImageException(
        'Unable to decode image. Please select a valid JPEG or PNG file.',
        reason: InvalidImageReason.corrupt,
      );
    }

    final oriented = img.bakeOrientation(decoded);
    final origW = oriented.width;
    final origH = oriented.height;
    if (origW < 64 || origH < 64) {
      throw InvalidImageException(
        'Image resolution (${origW}x$origH) is too small. Minimum 64x64 required.',
        reason: InvalidImageReason.tooSmall,
        width: origW,
        height: origH,
      );
    }

    // Center-crop to the largest square so tall/wide phone photos retain
    // natural 1:1 leaf proportions and trim peripheral soil/wall clutter.
    final minSide = origW < origH ? origW : origH;
    final cropX = (origW - minSide) ~/ 2;
    final cropY = (origH - minSide) ~/ 2;
    final squared = (origW == origH)
        ? oriented
        : img.copyCrop(
            oriented,
            x: cropX,
            y: cropY,
            width: minSide,
            height: minSide,
          );

    final resized = img.copyResize(
      squared,
      width: inputSize,
      height: inputSize,
      interpolation: img.Interpolation.linear,
    );

    final previewBytes = Uint8List.fromList(img.encodePng(resized));
    final quality = _assessQuality(resized, origW, origH);
    final flat = Float32List(inputSize * inputSize * 3);
    final planeSize = inputSize * inputSize;

    for (var y = 0; y < inputSize; y++) {
      for (var x = 0; x < inputSize; x++) {
        final px = resized.getPixel(x, y);
        final rNorm = ((px.r / 255.0) - mean[0]) / std[0];
        final gNorm = ((px.g / 255.0) - mean[1]) / std[1];
        final bNorm = ((px.b / 255.0) - mean[2]) / std[2];
        if (nhwc) {
          final idx = (y * inputSize + x) * 3;
          flat[idx] = rNorm;
          flat[idx + 1] = gNorm;
          flat[idx + 2] = bNorm;
        } else {
          final pos = y * inputSize + x;
          flat[pos] = rNorm;
          flat[planeSize + pos] = gNorm;
          flat[2 * planeSize + pos] = bNorm;
        }
      }
    }

    return PreprocessedImage(
      flatTensor: flat,
      inputSize: inputSize,
      nhwc: nhwc,
      qualityReport: quality,
      modelViewPngBytes: previewBytes,
    );
  }

  ImageQualityReport _assessQuality(img.Image resized, int origW, int origH) {
    final w = resized.width;
    final h = resized.height;
    final luma = List<double>.filled(w * h, 0.0);

    var sumBright = 0.0;
    var foliageCount = 0;
    var centerTotal = 0;
    var centerFoliage = 0;

    final cMinX = (w * 0.25).floor();
    final cMaxX = (w * 0.75).ceil();
    final cMinY = (h * 0.25).floor();
    final cMaxY = (h * 0.75).ceil();

    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final px = resized.getPixel(x, y);
        final r = px.r.toDouble();
        final g = px.g.toDouble();
        final b = px.b.toDouble();
        final yVal = 0.299 * r + 0.587 * g + 0.114 * b;
        luma[y * w + x] = yVal;
        sumBright += yVal;

        final isFoliage = (g > b * 1.04 && g >= r * 0.85 && yVal > 20 && yVal < 245);
        if (isFoliage) foliageCount++;
        if (x >= cMinX && x < cMaxX && y >= cMinY && y < cMaxY) {
          centerTotal++;
          if (isFoliage) centerFoliage++;
        }
      }
    }

    var lapSum = 0.0;
    var lapSqSum = 0.0;
    var lapCount = 0;
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final c = luma[y * w + x];
        final lap = luma[(y - 1) * w + x] +
            luma[(y + 1) * w + x] +
            luma[y * w + (x - 1)] +
            luma[y * w + (x + 1)] -
            4.0 * c;
        lapSum += lap;
        lapSqSum += lap * lap;
        lapCount++;
      }
    }
    final lapMean = lapCount > 0 ? lapSum / lapCount : 0.0;
    final blurVar = lapCount > 0 ? (lapSqSum / lapCount) - (lapMean * lapMean) : 0.0;
    final meanBright = sumBright / (w * h);
    final foliageRatio = foliageCount / (w * h);
    final centerFoliageRatio = centerTotal > 0 ? centerFoliage / centerTotal : 0.0;

    final issues = <String>[];
    final structured = <QualityIssue>[];
    if (blurVar < 22.0) {
      issues.add(
        'Image appears blurred (sharpness score ${blurVar.toStringAsFixed(1)}). Hold the camera steady and focus on the leaf.',
      );
      structured.add(QualityIssue(code: QualityIssueCode.blurred, numericValue: blurVar));
    }
    if (meanBright < 38.0) {
      issues.add('Lighting is too dark. Move to brighter natural light.');
      structured.add(QualityIssue(code: QualityIssueCode.tooDark, numericValue: meanBright));
    } else if (meanBright > 232.0) {
      issues.add('Image is overexposed or washed out. Avoid harsh direct glare.');
      structured.add(QualityIssue(code: QualityIssueCode.overexposed, numericValue: meanBright));
    }
    if (foliageRatio < 0.07 && centerFoliageRatio < 0.08) {
      issues.add(
        'Leaf not clearly visible or camera is too far away. Fill the frame with a single close-up leaf.',
      );
      structured.add(QualityIssue(code: QualityIssueCode.lowFoliage, numericValue: foliageRatio));
    }

    return ImageQualityReport(
      width: origW,
      height: origH,
      blurVariance: blurVar,
      meanBrightness: meanBright,
      foliageRatio: foliageRatio,
      centerFoliageRatio: centerFoliageRatio,
      issues: issues,
      structuredIssues: structured,
    );
  }
}

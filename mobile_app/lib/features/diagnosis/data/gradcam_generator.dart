import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Analytical weights of MobileNetV3-Small's classifier head:
/// GlobalAvgPool(576) -> Linear(576->1024) -> Hardswish -> Linear(1024->24).
class ClassifierHeadWeights {
  ClassifierHeadWeights({
    required this.featureDim,
    required this.hiddenDim,
    required this.numClasses,
    required this.w1,
    required this.b1,
    required this.w2,
    required this.b2,
  });

  final int featureDim;
  final int hiddenDim;
  final int numClasses;
  final Float32List w1; // [hiddenDim * featureDim]
  final Float32List b1; // [hiddenDim]
  final Float32List w2; // [numClasses * hiddenDim]
  final Float32List b2; // [numClasses]

  static int expectedByteLength({
    int featureDim = 576,
    int hiddenDim = 1024,
    int numClasses = 24,
  }) =>
      (hiddenDim * featureDim + hiddenDim + numClasses * hiddenDim + numClasses) *
      4;

  factory ClassifierHeadWeights.fromBytes(
    Uint8List rawBytes, {
    int featureDim = 576,
    int hiddenDim = 1024,
    int numClasses = 24,
  }) {
    final expected = expectedByteLength(
      featureDim: featureDim,
      hiddenDim: hiddenDim,
      numClasses: numClasses,
    );
    if (rawBytes.length != expected) {
      throw FormatException(
        'Unexpected classifier_head.bin size: ${rawBytes.length} bytes (expected $expected).',
      );
    }
    final bd = ByteData.sublistView(rawBytes);
    var byteOff = 0;

    Float32List readFloats(int count) {
      final out = Float32List(count);
      for (var i = 0; i < count; i++) {
        out[i] = bd.getFloat32(byteOff, Endian.little);
        byteOff += 4;
      }
      return out;
    }

    final w1 = readFloats(hiddenDim * featureDim);
    final b1 = readFloats(hiddenDim);
    final w2 = readFloats(numClasses * hiddenDim);
    final b2 = readFloats(numClasses);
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
}

class GradCamExplanation {
  const GradCamExplanation({
    required this.grid7x7,
    required this.targetClassIndex,
    required this.overlayPngBytes,
  });

  final List<double> grid7x7; // 49 normalized values in [0, 1]
  final int targetClassIndex;
  final Uint8List overlayPngBytes;
}

/// Pure-Dart analytical Grad-CAM over MobileNetV3-Small's last conv layer (7x7x576).
///
/// Mathematically mirrors `torch.autograd` on `model.features[-1]`.
/// Highlights spatial regions influencing the classification prediction;
/// does not perform pixel-accurate lesion segmentation.
abstract final class GradCamGenerator {
  static List<double> computeGrid7x7({
    required Float32List convFeaturesNhwc, // 7 * 7 * 576 floats
    required int targetClassIndex,
    required ClassifierHeadWeights weights,
    int spatialSize = 7,
  }) {
    final kDim = weights.featureDim;
    final hDim = weights.hiddenDim;
    final cells = spatialSize * spatialSize;
    if (convFeaturesNhwc.length != cells * kDim) {
      throw ArgumentError(
        'Expected ${cells * kDim} conv features, got ${convFeaturesNhwc.length}.',
      );
    }
    if (targetClassIndex < 0 || targetClassIndex >= weights.numClasses) {
      throw RangeError.index(targetClassIndex, List<int>.filled(weights.numClasses, 0));
    }

    // 1. Global Average Pool over 7x7 spatial cells -> [featureDim]
    final gap = Float64List(kDim);
    for (var cell = 0; cell < cells; cell++) {
      final base = cell * kDim;
      for (var k = 0; k < kDim; k++) {
        gap[k] += convFeaturesNhwc[base + k];
      }
    }
    for (var k = 0; k < kDim; k++) {
      gap[k] /= cells;
    }

    // 2. Hidden pre-activation h1 = W1 * gap + b1 and Hardswish derivative d_hw
    final dH1 = Float64List(hDim);
    final w2RowOffset = targetClassIndex * hDim;
    for (var j = 0; j < hDim; j++) {
      var h = weights.b1[j].toDouble();
      final w1RowOffset = j * kDim;
      for (var k = 0; k < kDim; k++) {
        h += weights.w1[w1RowOffset + k] * gap[k];
      }
      final double dHw;
      if (h <= -3.0) {
        dHw = 0.0;
      } else if (h >= 3.0) {
        dHw = 1.0;
      } else {
        dHw = (2.0 * h + 3.0) / 6.0;
      }
      // d(logit_c)/d(h1[j]) = W2[c, j] * d_hw(h1[j])
      dH1[j] = weights.w2[w2RowOffset + j] * dHw;
    }

    // 3. Backprop gradient into conv features: channelWeights[k] = (W1^T * dH1)[k] / 49
    final channelWeights = Float64List(kDim);
    for (var j = 0; j < hDim; j++) {
      final dj = dH1[j];
      if (dj == 0.0) continue;
      final w1RowOffset = j * kDim;
      for (var k = 0; k < kDim; k++) {
        channelWeights[k] += dj * weights.w1[w1RowOffset + k];
      }
    }
    for (var k = 0; k < kDim; k++) {
      channelWeights[k] /= cells;
    }

    // 4. Spatial weighted sum + ReLU
    final rawCam = List<double>.filled(cells, 0.0);
    var minVal = double.infinity;
    var maxVal = 0.0;
    for (var cell = 0; cell < cells; cell++) {
      final base = cell * kDim;
      var s = 0.0;
      for (var k = 0; k < kDim; k++) {
        s += channelWeights[k] * convFeaturesNhwc[base + k];
      }
      final relu = s > 0.0 ? s : 0.0;
      rawCam[cell] = relu;
      if (relu < minVal) minVal = relu;
      if (relu > maxVal) maxVal = relu;
    }

    if (maxVal - minVal <= 1e-8) {
      return List<double>.filled(cells, 0.0);
    }
    final range = maxVal - minVal;
    return [
      for (final v in rawCam) ((v - minVal) / range).clamp(0.0, 1.0),
    ];
  }

  /// Renders a smooth bilinear 224x224 RGBA heat-map overlay PNG from the 7x7 map.
  static Uint8List renderOverlayPng(
    List<double> grid, {
    int gridSize = 7,
    int outSize = 224,
  }) {
    final overlay = img.Image(width: outSize, height: outSize, numChannels: 4);
    final denom = outSize > 1 ? (outSize - 1).toDouble() : 1.0;

    for (var y = 0; y < outSize; y++) {
      final gy = (y / denom) * (gridSize - 1);
      final y0 = gy.floor().clamp(0, gridSize - 1);
      final y1 = (y0 + 1).clamp(0, gridSize - 1);
      final wy = gy - y0;

      for (var x = 0; x < outSize; x++) {
        final gx = (x / denom) * (gridSize - 1);
        final x0 = gx.floor().clamp(0, gridSize - 1);
        final x1 = (x0 + 1).clamp(0, gridSize - 1);
        final wx = gx - x0;

        final v00 = grid[y0 * gridSize + x0];
        final v10 = grid[y0 * gridSize + x1];
        final v01 = grid[y1 * gridSize + x0];
        final v11 = grid[y1 * gridSize + x1];

        final top = v00 * (1 - wx) + v10 * wx;
        final bot = v01 * (1 - wx) + v11 * wx;
        final val = (top * (1 - wy) + bot * wy).clamp(0.0, 1.0);

        final (r, g, b, a) = _jetColor(val);
        overlay.setPixelRgba(x, y, r, g, b, a);
      }
    }
    return Uint8List.fromList(img.encodePng(overlay));
  }

  static (int, int, int, int) _jetColor(double t) {
    // Keep very low activation pixels translucent so background leaf remains visible.
    if (t < 0.12) {
      final a = ((t / 0.12) * 70).round().clamp(0, 255);
      return (30, 80, 200, a);
    }
    final r = ((1.5 - (4.0 * t - 3.0).abs()).clamp(0.0, 1.0) * 255).round();
    final g = ((1.5 - (4.0 * t - 2.0).abs()).clamp(0.0, 1.0) * 255).round();
    final b = ((1.5 - (4.0 * t - 1.0).abs()).clamp(0.0, 1.0) * 255).round();
    final a = (110 + math.min(1.0, t) * 145).round().clamp(0, 255);
    return (r, g, b, a);
  }
}

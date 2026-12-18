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
    this.alignedPreviewPngBytes,
  });

  final List<double> grid7x7; // 49 normalized values in [0, 1]
  final int targetClassIndex;
  final Uint8List overlayPngBytes;
  final Uint8List? alignedPreviewPngBytes;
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

    // 4. Spatial weighted sum + ReLU (with relative pre-ReLU fallback when class logit is negative)
    final signedCam = List<double>.filled(cells, 0.0);
    final rawCam = List<double>.filled(cells, 0.0);
    var minRelu = double.infinity;
    var maxRelu = 0.0;
    var minSigned = double.infinity;
    var maxSigned = double.negativeInfinity;

    for (var cell = 0; cell < cells; cell++) {
      final base = cell * kDim;
      var s = 0.0;
      for (var k = 0; k < kDim; k++) {
        s += channelWeights[k] * convFeaturesNhwc[base + k];
      }
      signedCam[cell] = s;
      if (s < minSigned) minSigned = s;
      if (s > maxSigned) maxSigned = s;

      final relu = s > 0.0 ? s : 0.0;
      rawCam[cell] = relu;
      if (relu < minRelu) minRelu = relu;
      if (relu > maxRelu) maxRelu = relu;
    }

    if (maxRelu - minRelu > 1e-8) {
      final range = maxRelu - minRelu;
      return [
        for (final v in rawCam) ((v - minRelu) / range).clamp(0.0, 1.0),
      ];
    }
    if (maxSigned - minSigned > 1e-8) {
      final range = maxSigned - minSigned;
      return [
        for (final v in signedCam) ((v - minSigned) / range).clamp(0.0, 1.0),
      ];
    }
    return List<double>.filled(cells, 0.0);
  }

  /// Renders a smooth, transparent-background 224x224 thermal heat-map PNG from the 7x7 map.
  static Uint8List renderOverlayPng(
    List<double> grid, {
    int gridSize = 7,
    int outSize = 224,
  }) {
    final scalar = Float64List(outSize * outSize);
    final denom = outSize > 1 ? (outSize - 1).toDouble() : 1.0;

    // 1. Bicubic-smooth (Catmull-Rom) upsample from 7x7 to 224x224
    for (var y = 0; y < outSize; y++) {
      final gy = (y / denom) * (gridSize - 1);
      final y0 = gy.floor().clamp(0, gridSize - 1);
      final y1 = (y0 + 1).clamp(0, gridSize - 1);
      final ty = _smoothStep(gy - y0);

      for (var x = 0; x < outSize; x++) {
        final gx = (x / denom) * (gridSize - 1);
        final x0 = gx.floor().clamp(0, gridSize - 1);
        final x1 = (x0 + 1).clamp(0, gridSize - 1);
        final tx = _smoothStep(gx - x0);

        final v00 = grid[y0 * gridSize + x0];
        final v10 = grid[y0 * gridSize + x1];
        final v01 = grid[y1 * gridSize + x0];
        final v11 = grid[y1 * gridSize + x1];

        final top = v00 * (1 - tx) + v10 * tx;
        final bot = v01 * (1 - tx) + v11 * tx;
        scalar[y * outSize + x] = (top * (1 - ty) + bot * ty).clamp(0.0, 1.0);
      }
    }

    // 2. Separable smoothing pass to eliminate coarse 7x7 grid blocks
    final smoothed = _separableBlur(scalar, outSize, radius: 6);
    var peak = 0.0;
    for (final v in smoothed) {
      if (v > peak) peak = v;
    }

    final overlay = img.Image(width: outSize, height: outSize, numChannels: 4);
    final invPeak = peak > 1e-6 ? 1.0 / peak : 1.0;
    for (var y = 0; y < outSize; y++) {
      for (var x = 0; x < outSize; x++) {
        final normVal = (smoothed[y * outSize + x] * invPeak).clamp(0.0, 1.0);
        final (r, g, b, a) = _thermalColor(normVal);
        overlay.setPixelRgba(x, y, r, g, b, a);
      }
    }
    return Uint8List.fromList(img.encodePng(overlay));
  }

  static double _smoothStep(double t) {
    final c = t.clamp(0.0, 1.0);
    return c * c * (3.0 - 2.0 * c);
  }

  static Float64List _separableBlur(Float64List src, int size, {int radius = 6}) {
    final tmp = Float64List(src.length);
    final dst = Float64List(src.length);
    final win = 2 * radius + 1;

    for (var y = 0; y < size; y++) {
      final rowOff = y * size;
      for (var x = 0; x < size; x++) {
        var acc = 0.0;
        for (var dx = -radius; dx <= radius; dx++) {
          final sx = (x + dx).clamp(0, size - 1);
          acc += src[rowOff + sx];
        }
        tmp[rowOff + x] = acc / win;
      }
    }
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        var acc = 0.0;
        for (var dy = -radius; dy <= radius; dy++) {
          final sy = (y + dy).clamp(0, size - 1);
          acc += tmp[sy * size + x];
        }
        dst[y * size + x] = acc / win;
      }
    }
    return dst;
  }

  /// Transparent-background thermal map (clear -> yellow -> orange -> crimson)
  /// so healthy background foliage stays crisp and unobstructed.
  static (int, int, int, int) _thermalColor(double t) {
    if (t < 0.20) {
      return (0, 0, 0, 0);
    }
    if (t < 0.50) {
      final f = (t - 0.20) / 0.30;
      final a = (f * 145).round().clamp(0, 255);
      return (255, 224, 32, a);
    }
    if (t < 0.78) {
      final f = (t - 0.50) / 0.28;
      final g = (224 - f * 106).round().clamp(0, 255);
      final b = (32 - f * 20).round().clamp(0, 255);
      final a = (145 + f * 60).round().clamp(0, 255);
      return (255, g, b, a);
    }
    final f = ((t - 0.78) / 0.22).clamp(0.0, 1.0);
    final r = (255 - f * 20).round().clamp(0, 255);
    final g = (118 - f * 90).round().clamp(0, 255);
    final b = (12 + f * 16).round().clamp(0, 255);
    final a = (205 + f * 30).round().clamp(0, 255);
    return (r, g, b, a);
  }
}

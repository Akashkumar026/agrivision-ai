import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_litert/flutter_litert.dart';

import '../../../core/constants/app_constants.dart';
import '../domain/crop_type.dart';
import '../domain/prediction_result.dart';
import 'gradcam_generator.dart';
import 'image_preprocessor.dart';

class ClassifierException implements Exception {
  ClassifierException(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract class DiseaseClassifier {
  bool get isReady;
  String? get activeModelName;
  Map<int, String> get idxToClass;
  Future<void> initialize();
  Future<DiagnosisResult> classifyImageBytes(
    Uint8List imageBytes, {
    required CropType selectedCrop,
  });
  void dispose();
}

/// Offline LiteRT/TFLite classifier backed by bundled Flutter assets.
class LiteRtDiseaseClassifier implements DiseaseClassifier {
  LiteRtDiseaseClassifier({AssetBundle? bundle})
      : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  Interpreter? _interpreter;
  ImagePreprocessor? _preprocessor;
  ClassifierHeadWeights? _headWeights;
  Map<int, String> _idxToClass = const {};
  String? _activeModelName;
  int _numClasses = 0;
  int _logitOutputIndex = 0;
  int? _fmapOutputIndex;
  int _spatialSize = 7;
  int _featureDim = 576;
  double? _temperatureGlobal;
  bool _disposed = false;

  @override
  bool get isReady => _interpreter != null && !_disposed;

  @override
  String? get activeModelName => _activeModelName;

  @override
  Map<int, String> get idxToClass => _idxToClass;

  @override
  Future<void> initialize() async {
    if (_disposed) {
      throw ClassifierException('Classifier has already been disposed.');
    }
    if (_interpreter != null) return;

    try {
      final metaJson = jsonDecode(
        await _bundle.loadString(AppConstants.modelMetadataAsset),
      ) as Map<String, dynamic>;
      final idxRaw = jsonDecode(
        await _bundle.loadString(AppConstants.idxToClassAsset),
      ) as Map<String, dynamic>;
      final prepJson = jsonDecode(
        await _bundle.loadString(AppConstants.preprocessingAsset),
      ) as Map<String, dynamic>;

      _idxToClass = {
        for (final entry in idxRaw.entries)
          int.parse(entry.key): entry.value as String,
      };
      _numClasses = _idxToClass.length;
      if (_numClasses == 0) {
        throw ClassifierException('Class mapping file is empty.');
      }

      final modelFile =
          (metaJson['recommended_android_model'] as String?) ??
              'agrivision_mobilenetv3_small_fp16.tflite';
      final modelAssetPath = 'assets/models/$modelFile';
      final tempVal = (metaJson['temperature_global'] as num?)?.toDouble();
      final featureDim = (metaJson['feature_dim'] as num?)?.toInt() ?? 576;
      final hiddenDim = (metaJson['hidden_dim'] as num?)?.toInt() ?? 1024;
      final headFile =
          (metaJson['classifier_head_weights'] as String?) ??
              'classifier_head.bin';
      final headAssetPath = 'assets/models/$headFile';

      // Verify asset exists before passing to native FFI loader.
      await _bundle.load(modelAssetPath);

      final interpreter = await Interpreter.fromAsset(modelAssetPath);
      final inputShape = interpreter.getInputTensor(0).shape;
      final outputTensors = interpreter.getOutputTensors();

      int? logitIdx;
      int? fmapIdx;
      int fmapSpatial = 7;
      for (var i = 0; i < outputTensors.length; i++) {
        final s = outputTensors[i].shape;
        if (s.length == 2 && s.last == _numClasses) {
          logitIdx = i;
        } else if (s.length == 4 && s.last == featureDim && s[1] == s[2]) {
          fmapIdx = i;
          fmapSpatial = s[1];
        }
      }
      if (logitIdx == null) {
        final fallbackShape = outputTensors.isNotEmpty
            ? outputTensors.first.shape
            : const <int>[];
        interpreter.close();
        throw ClassifierException(
          'Model output dimension ($fallbackShape) does not match $_numClasses verified classes.',
        );
      }

      ClassifierHeadWeights? headWeights;
      if (fmapIdx != null) {
        try {
          final rawHead = await _bundle.load(headAssetPath);
          headWeights = ClassifierHeadWeights.fromBytes(
            rawHead.buffer.asUint8List(
              rawHead.offsetInBytes,
              rawHead.lengthInBytes,
            ),
            featureDim: featureDim,
            hiddenDim: hiddenDim,
            numClasses: _numClasses,
          );
        } catch (_) {
          // Allow single-logit operation if classifier_head.bin is omitted in tests.
          headWeights = null;
        }
      }

      final nhwc = inputShape.length == 4 && inputShape.last == 3;
      final inputSize = (prepJson['input_size'] as num).toInt();
      final mean = (prepJson['mean'] as List<dynamic>)
          .map((e) => (e as num).toDouble())
          .toList();
      final std = (prepJson['std'] as List<dynamic>)
          .map((e) => (e as num).toDouble())
          .toList();

      _preprocessor = ImagePreprocessor(
        inputSize: inputSize,
        mean: mean,
        std: std,
        nhwc: nhwc,
      );
      _interpreter = interpreter;
      _activeModelName = modelFile;
      _logitOutputIndex = logitIdx;
      _fmapOutputIndex = fmapIdx;
      _spatialSize = fmapSpatial;
      _featureDim = featureDim;
      _headWeights = headWeights;
      _temperatureGlobal = tempVal;
    } on ClassifierException {
      rethrow;
    } catch (e) {
      throw ClassifierException(
        'Offline AI model could not be loaded ($e). Ensure model assets are bundled properly.',
      );
    }
  }

  @override
  Future<DiagnosisResult> classifyImageBytes(
    Uint8List imageBytes, {
    required CropType selectedCrop,
  }) async {
    if (!isReady || _interpreter == null || _preprocessor == null) {
      throw ClassifierException('Offline model is not initialized.');
    }

    final preprocessor = _preprocessor!;
    final prepared = await Isolate.run(() {
      final processed = preprocessor.processBytes(imageBytes);
      return (
        input: processed.toNestedInput(),
        quality: processed.qualityReport,
        previewPng: processed.modelViewPngBytes,
      );
    });

    if (_disposed || _interpreter == null) {
      throw ClassifierException('Classifier was disposed during preprocessing.');
    }

    final interpreter = _interpreter!;
    final outputCount = interpreter.outputTensorCount;
    final sw = Stopwatch()..start();

    late final List<double> logits;
    Float32List? fmapFloats;

    if (outputCount >= 2 && _fmapOutputIndex != null && _headWeights != null) {
      final logitsBuf = Float32List(_numClasses);
      final fmapBuf = Float32List(_spatialSize * _spatialSize * _featureDim);
      final outputs = <int, Object>{};
      final outTensors = interpreter.getOutputTensors();
      for (var i = 0; i < outputCount; i++) {
        if (i == _logitOutputIndex) {
          outputs[i] = logitsBuf;
        } else if (i == _fmapOutputIndex) {
          outputs[i] = fmapBuf;
        } else {
          outputs[i] = Float32List(outTensors[i].numElements());
        }
      }
      interpreter.runForMultipleInputs([prepared.input], outputs);
      logits = List<double>.generate(_numClasses, (i) => logitsBuf[i]);
      fmapFloats = fmapBuf;
    } else {
      final output = List.generate(1, (_) => List<double>.filled(_numClasses, 0.0));
      interpreter.run(prepared.input, output);
      logits = output.first;
    }
    sw.stop();

    // Evaluate once to determine target within-crop class index for Grad-CAM.
    final preliminary = DiagnosisEvaluator.evaluate(
      logits: logits,
      idxToClass: _idxToClass,
      selectedCrop: selectedCrop,
      qualityReport: prepared.quality,
      inferenceMs: sw.elapsedMilliseconds,
      temperature: _temperatureGlobal,
    );

    GradCamExplanation? gradCam;
    final headWeights = _headWeights;
    if (fmapFloats != null && headWeights != null) {
      final targetIdx = preliminary.topWithinCrop.index;
      final spatialSize = _spatialSize;
      final fmapCopy = fmapFloats;
      final previewCopy = prepared.previewPng;
      gradCam = await Isolate.run(() {
        final grid = GradCamGenerator.computeGrid7x7(
          convFeaturesNhwc: fmapCopy,
          targetClassIndex: targetIdx,
          weights: headWeights,
          spatialSize: spatialSize,
        );
        final overlay = GradCamGenerator.renderOverlayPng(
          grid,
          gridSize: spatialSize,
        );
        return GradCamExplanation(
          grid7x7: grid,
          targetClassIndex: targetIdx,
          overlayPngBytes: overlay,
          alignedPreviewPngBytes: previewCopy,
        );
      });
    }

    if (_disposed) {
      throw ClassifierException('Classifier was disposed during Grad-CAM generation.');
    }

    return DiagnosisEvaluator.evaluate(
      logits: logits,
      idxToClass: _idxToClass,
      selectedCrop: selectedCrop,
      qualityReport: prepared.quality,
      inferenceMs: sw.elapsedMilliseconds,
      temperature: _temperatureGlobal,
      gradCamExplanation: gradCam,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _interpreter?.close();
    _interpreter = null;
    _headWeights = null;
  }
}

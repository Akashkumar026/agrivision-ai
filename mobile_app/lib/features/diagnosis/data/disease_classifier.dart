import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:flutter_litert/flutter_litert.dart';

import '../../../core/constants/app_constants.dart';
import '../domain/crop_type.dart';
import '../domain/prediction_result.dart';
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
  Map<int, String> _idxToClass = const {};
  String? _activeModelName;
  int _numClasses = 0;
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

      // Verify asset exists before passing to native FFI loader.
      await _bundle.load(modelAssetPath);

      final interpreter = await Interpreter.fromAsset(modelAssetPath);
      final inputShape = interpreter.getInputTensor(0).shape;
      final outputShape = interpreter.getOutputTensor(0).shape;
      if (outputShape.isEmpty || outputShape.last != _numClasses) {
        interpreter.close();
        throw ClassifierException(
          'Model output dimension ($outputShape) does not match $_numClasses verified classes.',
        );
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
      );
    });

    if (_disposed || _interpreter == null) {
      throw ClassifierException('Classifier was disposed during preprocessing.');
    }

    final output = List.generate(1, (_) => List<double>.filled(_numClasses, 0.0));

    final sw = Stopwatch()..start();
    _interpreter!.run(prepared.input, output);
    sw.stop();

    final logits = output.first;
    return DiagnosisEvaluator.evaluate(
      logits: logits,
      idxToClass: _idxToClass,
      selectedCrop: selectedCrop,
      qualityReport: prepared.quality,
      inferenceMs: sw.elapsedMilliseconds,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _interpreter?.close();
    _interpreter = null;
  }
}

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:flutter_litert/flutter_litert.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/errors/app_exception.dart';
import '../models/emotion_result.dart';

/// On-device TensorFlow Lite facial emotion classifier.
///
/// Requires `assets/models/emotion_model.tflite` (and optional
/// `assets/models/emotion_labels.txt`) to be bundled in the app assets.
/// Never fabricates mock AI predictions when the model is absent.
class EmotionClassifierService {
  Interpreter? _interpreter;
  List<String> _labels = const [
    'Angry',
    'Disgust',
    'Fear',
    'Happy',
    'Sad',
    'Surprise',
    'Neutral',
  ];
  bool _initialized = false;
  bool _modelAvailable = false;

  bool get isModelAvailable => _modelAvailable;
  List<String> get supportedLabels => List.unmodifiable(_labels);

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    try {
      _interpreter = await Interpreter.fromAsset(AppAssets.emotionModelPath);
      _modelAvailable = true;
      await _loadLabelsIfPresent();
    } catch (_) {
      _interpreter = null;
      _modelAvailable = false;
    }
  }

  Future<void> _loadLabelsIfPresent() async {
    try {
      final raw = await rootBundle.loadString(AppAssets.emotionLabelsPath);
      final parsed = raw
          .split(RegExp(r'\r?\n'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (parsed.isNotEmpty) {
        _labels = parsed;
      }
    } catch (_) {
      // Fall back to standard FER-2013 7-class order.
    }
  }

  /// Classifies a captured facial image file locally using TensorFlow Lite.
  Future<EmotionResult> classifyImageFile(String imagePath) async {
    await initialize();
    if (!_modelAvailable || _interpreter == null) {
      throw AppException(AppStrings.modelMissingNotice);
    }

    final bytes = await File(imagePath).readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw AppException('Unable to decode captured image for analysis.');
    }

    final inputTensor = _interpreter!.getInputTensor(0);
    final inputShape = inputTensor.shape; // e.g. [1, 48, 48, 1] or [1, 48, 48, 3]
    final height = inputShape.length >= 2 ? inputShape[1] : 48;
    final width = inputShape.length >= 3 ? inputShape[2] : 48;
    final channels = inputShape.length >= 4 ? inputShape[3] : 1;

    final resized = img.copyResize(decoded, width: width, height: height);
    final input = _buildInputBuffer(resized, width, height, channels);

    final outputTensor = _interpreter!.getOutputTensor(0);
    final numClasses = outputTensor.shape.last;
    final output = List.generate(1, (_) => List<double>.filled(numClasses, 0.0));

    _interpreter!.run(input, output);

    final scores = output.first;
    var bestIdx = 0;
    var bestScore = scores.first;
    for (var i = 1; i < scores.length; i++) {
      if (scores[i] > bestScore) {
        bestScore = scores[i];
        bestIdx = i;
      }
    }

    final rawLabel =
        bestIdx < _labels.length ? _labels[bestIdx] : 'Neutral';
    final normalizedLabel = _mapToSupportedMood(rawLabel);

    return EmotionResult(
      emotion: normalizedLabel,
      source: EmotionSource.aiDetected,
      confidence: bestScore.clamp(0.0, 1.0),
      timestamp: DateTime.now(),
    );
  }

  Object _buildInputBuffer(
    img.Image image,
    int width,
    int height,
    int channels,
  ) {
    final floatList = Float32List(width * height * channels);
    var idx = 0;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final pixel = image.getPixel(x, y);
        if (channels == 1) {
          final gray = (0.299 * pixel.r + 0.587 * pixel.g + 0.114 * pixel.b) /
              255.0;
          floatList[idx++] = gray;
        } else {
          floatList[idx++] = pixel.r / 255.0;
          floatList[idx++] = pixel.g / 255.0;
          floatList[idx++] = pixel.b / 255.0;
        }
      }
    }
    return floatList.reshape([1, height, width, channels]);
  }

  String _mapToSupportedMood(String label) {
    switch (label.trim().toLowerCase()) {
      case 'happy':
        return 'Happy';
      case 'sad':
        return 'Sad';
      case 'angry':
        return 'Angry';
      case 'surprise':
      case 'surprised':
        return 'Surprise';
      case 'fear':
      case 'disgust':
        return 'Relaxed';
      case 'neutral':
      default:
        return 'Neutral';
    }
  }

  void dispose() {
    _interpreter?.close();
    _interpreter = null;
  }
}

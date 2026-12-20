import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../core/errors/app_exception.dart';
import '../models/emotion_result.dart';
import '../services/emotion_classifier_service.dart';
import '../services/emotion_service.dart';
import '../services/face_preprocessor_service.dart';

/// Manages camera capture, face preprocessing, Hugging Face ViT inference, and manual mood selection.
class EmotionProvider extends ChangeNotifier {
  EmotionProvider({
    required this._classifierService,
    required this._emotionService,
    FacePreprocessorService? facePreprocessor,
  }) : _facePreprocessor = facePreprocessor ?? FacePreprocessorService();

  final EmotionClassifierService _classifierService;
  final EmotionService _emotionService;
  final FacePreprocessorService _facePreprocessor;

  EmotionResult? _currentResult;
  bool _isAnalyzing = false;
  String? _errorMessage;
  bool _modelChecked = false;

  EmotionResult? get currentResult => _currentResult;
  bool get isAnalyzing => _isAnalyzing;
  String? get errorMessage => _errorMessage;
  bool get isModelAvailable => _classifierService.isModelAvailable;
  bool get modelChecked => _modelChecked;

  Future<void> checkModelAvailability() async {
    await _classifierService.initialize();
    _modelChecked = true;
    notifyListeners();
  }

  /// Validates face presence & lighting locally, crops tightly to 224x224 face,
  /// sends only the temporary face crop to backend `trpakov/vit-face-expression`,
  /// and deletes all temporary facial image files immediately afterward.
  Future<bool> analyzeCapturedImage(String imagePath) async {
    _isAnalyzing = true;
    _errorMessage = null;
    notifyListeners();

    String? croppedPath;
    try {
      croppedPath = await _facePreprocessor.prepareFaceCrop(imagePath);
      final result = await _emotionService.detectViaVitBackend(croppedPath);
      _currentResult = result;
      return true;
    } on AppException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (e) {
      _errorMessage = 'Failed to analyze facial emotion: $e';
      return false;
    } finally {
      _deleteTempFile(imagePath);
      if (croppedPath != null && croppedPath != imagePath) {
        _deleteTempFile(croppedPath);
      }
      _isAnalyzing = false;
      notifyListeners();
    }
  }

  /// Sets a manually chosen mood, clearly tagged as [EmotionSource.manualSelection].
  void selectManualMood(String moodName) {
    final result = EmotionResult(
      emotion: moodName,
      source: EmotionSource.manualSelection,
      confidence: null,
      timestamp: DateTime.now(),
    );
    _currentResult = result;
    _errorMessage = null;
    notifyListeners();
    _recordSafely(result);
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  void clear() {
    _currentResult = null;
    _errorMessage = null;
    _isAnalyzing = false;
    notifyListeners();
  }

  Future<void> _recordSafely(EmotionResult result) async {
    try {
      await _emotionService.recordEmotion(result);
    } catch (_) {
      // Non-blocking: emotion history sync should not block music discovery.
    }
  }

  void _deleteTempFile(String path) {
    try {
      final file = File(path);
      if (file.existsSync()) {
        file.deleteSync();
      }
    } catch (_) {
      // Ignore cleanup errors.
    }
  }

  @override
  void dispose() {
    _classifierService.dispose();
    super.dispose();
  }
}

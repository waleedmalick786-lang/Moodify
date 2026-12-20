import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../models/emotion_result.dart';

/// Communicates emotion detections and mood queries with the NestJS backend.
class EmotionService {
  EmotionService(this._apiClient);

  final ApiClient _apiClient;

  Future<EmotionResult> detectViaVitBackend(String imagePath) async {
    final data = await _apiClient.postMultipartFile(
      ApiEndpoints.emotionsDetect,
      fieldName: 'file',
      filePath: imagePath,
    );
    if (data is Map<String, dynamic>) {
      final emotion =
          (data['moodCategory'] ?? data['emotion'] ?? 'Neutral').toString();
      final rawConf = data['confidence'];
      final confidence =
          rawConf is num ? rawConf.toDouble().clamp(0.0, 1.0) : null;
      return EmotionResult(
        emotion: emotion,
        source: EmotionSource.aiDetected,
        rawExpression: data['expression']?.toString() ??
            data['rawLabel']?.toString(),
        confidence: confidence,
        timestamp: DateTime.now(),
      );
    }
    throw Exception('Unexpected response from ViT emotion detection API.');
  }

  Future<void> recordEmotion(EmotionResult result) async {
    await _apiClient.post(
      ApiEndpoints.emotions,
      body: {
        'emotion': result.emotion,
        'source': result.isAiPredicted ? 'face' : 'manual',
        if (result.confidence != null) 'confidence': result.confidence,
      },
    );
  }

  Future<List<Map<String, dynamic>>> fetchEmotionHistory({int limit = 20}) async {
    final data = await _apiClient.get(
      ApiEndpoints.emotionsHistory,
      queryParams: {'limit': '$limit'},
    );
    if (data is List) {
      return data.whereType<Map<String, dynamic>>().toList();
    }
    if (data is Map<String, dynamic> && data['history'] is List) {
      return (data['history'] as List)
          .whereType<Map<String, dynamic>>()
          .toList();
    }
    return [];
  }

  Future<List<String>> fetchMoods() async {
    final data = await _apiClient.get(ApiEndpoints.moods, requiresAuth: false);
    if (data is List) {
      return data
          .map((e) => e is Map<String, dynamic>
              ? (e['name'] ?? '').toString()
              : e.toString())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    if (data is Map<String, dynamic> && data['moods'] is List) {
      return (data['moods'] as List)
          .map((e) => e is Map<String, dynamic>
              ? (e['name'] ?? '').toString()
              : e.toString())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return MoodCatalog.manualMoods.map((m) => m.name).toList();
  }
}

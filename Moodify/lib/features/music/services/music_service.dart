import '../../../core/errors/app_exception.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../models/song_model.dart';

class MusicDiscoveryResult {
  const MusicDiscoveryResult({
    required this.songs,
    this.label = 'Popular on YouTube Music',
    this.youtubeAvailable = true,
    this.youtubeStatus = 'fresh',
    this.discoveryOrigin,
    this.youtubeErrorReason,
    this.warning,
  });

  final List<SongModel> songs;
  final String label;
  final bool youtubeAvailable;
  final String youtubeStatus;
  final String? discoveryOrigin;
  final String? youtubeErrorReason;
  final String? warning;
}

/// Fetches music metadata and resolves authorized stream URLs via the backend.
class MusicService {
  MusicService(this._apiClient);

  final ApiClient _apiClient;

  Future<MusicDiscoveryResult> fetchPopularResult() async {
    final data = await _apiClient.get(ApiEndpoints.musicTrending);
    return _parseEnvelope(data, defaultLabel: 'Popular on YouTube Music');
  }

  Future<({List<SongModel> songs, String label})> fetchPopular() async {
    final result = await fetchPopularResult();
    return (songs: result.songs, label: result.label);
  }

  Future<List<SongModel>> fetchTrending() async {
    final result = await fetchPopularResult();
    return result.songs;
  }

  Future<MusicDiscoveryResult> searchSongsResult(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return const MusicDiscoveryResult(songs: []);
    }
    final data = await _apiClient.get(
      ApiEndpoints.musicSearch,
      queryParams: {'q': trimmed},
    );
    return _parseEnvelope(data, defaultLabel: 'Search Results');
  }

  Future<List<SongModel>> searchSongs(String query) async {
    final result = await searchSongsResult(query);
    return result.songs;
  }

  Future<MusicDiscoveryResult> fetchMoodSongsResult(
    String mood, {
    String? genre,
  }) async {
    final cleanGenre = genre?.trim();
    final data = await _apiClient.post(
      ApiEndpoints.recommendations,
      body: {
        'source': 'manual',
        'mood': mood,
        if (cleanGenre != null && cleanGenre.isNotEmpty) 'genre': cleanGenre,
      },
    );
    return _parseEnvelope(
      data,
      defaultLabel: cleanGenre != null && cleanGenre.isNotEmpty
          ? '$mood • $cleanGenre Recommendations'
          : '$mood Recommendations',
    );
  }

  Future<List<SongModel>> fetchMoodSongs(String mood) async {
    final result = await fetchMoodSongsResult(mood);
    return result.songs;
  }

  Future<MusicDiscoveryResult> fetchFaceRecommendationsResult({
    required String emotion,
    required double confidence,
  }) async {
    final data = await _apiClient.post(
      ApiEndpoints.recommendations,
      body: {
        'source': 'face',
        'emotion': emotion,
        'confidence': confidence,
      },
    );
    return _parseEnvelope(data, defaultLabel: 'Emotion Recommendations');
  }

  Future<List<SongModel>> fetchFaceRecommendations({
    required String emotion,
    required double confidence,
  }) async {
    final result = await fetchFaceRecommendationsResult(
      emotion: emotion,
      confidence: confidence,
    );
    return result.songs;
  }

  MusicDiscoveryResult _parseEnvelope(
    dynamic data, {
    required String defaultLabel,
  }) {
    final songs = _parseSongList(data);
    String label = defaultLabel;
    bool youtubeAvailable = true;
    String youtubeStatus = 'fresh';
    String? discoveryOrigin;
    String? youtubeErrorReason;
    String? warning;
    if (data is Map<String, dynamic>) {
      if (data['label'] is String && (data['label'] as String).isNotEmpty) {
        label = data['label'] as String;
      }
      if (data['youtubeAvailable'] is bool) {
        youtubeAvailable = data['youtubeAvailable'] as bool;
      }
      if (data['youtubeStatus'] is String &&
          (data['youtubeStatus'] as String).isNotEmpty) {
        youtubeStatus = data['youtubeStatus'] as String;
      }
      if (data['discoveryOrigin'] is String &&
          (data['discoveryOrigin'] as String).isNotEmpty) {
        discoveryOrigin = data['discoveryOrigin'] as String;
      }
      if (data['youtubeErrorReason'] is String &&
          (data['youtubeErrorReason'] as String).isNotEmpty) {
        youtubeErrorReason = data['youtubeErrorReason'] as String;
      }
      if (data['warning'] is String &&
          (data['warning'] as String).trim().isNotEmpty) {
        warning = (data['warning'] as String).trim();
      }
    }
    return MusicDiscoveryResult(
      songs: songs,
      label: label,
      youtubeAvailable: youtubeAvailable,
      youtubeStatus: youtubeStatus,
      discoveryOrigin: discoveryOrigin,
      youtubeErrorReason: youtubeErrorReason,
      warning: warning,
    );
  }

  Future<SongModel> fetchSongById(String id) async {
    final data = await _apiClient.get(ApiEndpoints.musicById(id));
    if (data is Map<String, dynamic>) {
      final raw = data['song'] is Map<String, dynamic>
          ? data['song'] as Map<String, dynamic>
          : data;
      return SongModel.fromJson(raw);
    }
    throw AppException('Unexpected track response.');
  }

  /// Resolves a fresh playable stream URL for [songId] from the backend.
  Future<String> resolveStreamUrl(String songId) async {
    final data = await _apiClient.get(ApiEndpoints.musicStream(songId));
    if (data is Map<String, dynamic>) {
      final url = (data['streamUrl'] ?? data['url'] ?? '').toString();
      if (url.isNotEmpty) return url;
    } else if (data is String && data.startsWith('http')) {
      return data;
    }
    throw AppException('Stream URL unavailable for this track.');
  }

  Future<void> recordPlayHistory(String songId) async {
    try {
      await _apiClient.post(
        ApiEndpoints.history,
        body: {'songId': songId},
      );
    } catch (_) {
      // History logging should not interrupt playback.
    }
  }

  List<SongModel> _parseSongList(dynamic data) {
    final List<dynamic> list;
    String? envelopeMood;
    if (data is List) {
      list = data;
    } else if (data is Map<String, dynamic>) {
      envelopeMood = (data['moodCategory'] ?? data['mood'])?.toString();
      final nested = data['songs'] ?? data['tracks'] ?? data['data'];
      list = nested is List ? nested : [];
    } else {
      list = [];
    }
    return list
        .whereType<Map<String, dynamic>>()
        .map((item) => SongModel.fromJson({
              ...item,
              if (envelopeMood != null &&
                  item['mood'] == null &&
                  item['moodCategory'] == null)
                'mood': envelopeMood,
            }))
        .toList();
  }
}

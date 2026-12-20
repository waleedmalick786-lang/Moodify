import 'package:flutter/foundation.dart';

import '../../../core/errors/app_exception.dart';
import '../../emotion/models/emotion_result.dart';
import '../models/song_model.dart';
import '../services/music_service.dart';

/// Manages popular discovery tracks, search results, and mood-based recommendations.
class MusicProvider extends ChangeNotifier {
  MusicProvider(this._musicService);

  final MusicService _musicService;

  List<SongModel> _trending = [];
  String _trendingLabel = 'Popular on YouTube Music';
  List<SongModel> _searchResults = [];
  List<SongModel> _recommendations = [];
  String? _activeMood;
  String? _activeGenre;

  bool _isLoadingTrending = false;
  bool _isSearching = false;
  bool _isLoadingRecommendations = false;

  String? _trendingError;
  String? _searchError;
  String? _recommendationsError;

  String? _trendingWarning;
  String? _searchWarning;
  String? _recommendationsWarning;

  String? _trendingOrigin;
  String? _searchOrigin;
  String? _recommendationsOrigin;

  List<SongModel> get trending => _trending;
  String get trendingLabel => _trendingLabel;
  List<SongModel> get searchResults => _searchResults;
  List<SongModel> get recommendations => _recommendations;
  String? get activeMood => _activeMood;
  String? get activeGenre => _activeGenre;

  bool get isLoadingTrending => _isLoadingTrending;
  bool get isSearching => _isSearching;
  bool get isLoadingRecommendations => _isLoadingRecommendations;

  String? get trendingError => _trendingError;
  String? get searchError => _searchError;
  String? get recommendationsError => _recommendationsError;

  String? get trendingWarning => _trendingWarning;
  String? get searchWarning => _searchWarning;
  String? get recommendationsWarning => _recommendationsWarning;

  String? get trendingOriginLabel => _formatOriginLabel(_trendingOrigin);
  String? get searchOriginLabel => _formatOriginLabel(_searchOrigin);
  String? get recommendationsOriginLabel =>
      _formatOriginLabel(_recommendationsOrigin);

  static String? _formatOriginLabel(String? origin) {
    return switch (origin) {
      'youtube_fresh' => 'Live YouTube',
      'youtube_cached' => 'Cached YouTube',
      'youtube_stale_cache' => 'Stale YouTube Cache + Audio',
      'archive_fallback' => 'In-App Audio Fallback',
      'user_library' => 'Saved Library Match',
      _ => null,
    };
  }

  Future<void> loadTrending() async {
    _isLoadingTrending = true;
    _trendingError = null;
    _trendingWarning = null;
    notifyListeners();
    try {
      final result = await _musicService.fetchPopularResult();
      _trending = result.songs;
      _trendingLabel = result.label;
      _trendingWarning = result.warning;
      _trendingOrigin = result.discoveryOrigin;
    } on AppException catch (e) {
      _trendingError = e.message;
    } catch (e) {
      _trendingError = 'Failed to load popular music: $e';
    } finally {
      _isLoadingTrending = false;
      notifyListeners();
    }
  }

  Future<void> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      _searchResults = [];
      _searchError = null;
      _searchWarning = null;
      _searchOrigin = null;
      notifyListeners();
      return;
    }
    _isSearching = true;
    _searchError = null;
    _searchWarning = null;
    _searchOrigin = null;
    notifyListeners();
    try {
      final result = await _musicService.searchSongsResult(trimmed);
      _searchResults = result.songs;
      _searchWarning = result.warning;
      _searchOrigin = result.discoveryOrigin;
    } on AppException catch (e) {
      _searchError = e.message;
    } catch (e) {
      _searchError = 'Search failed: $e';
    } finally {
      _isSearching = false;
      notifyListeners();
    }
  }

  Future<void> loadRecommendationsForEmotion(
    EmotionResult result, {
    String? genre,
  }) async {
    final cleanGenre =
        (genre != null && genre.trim().isNotEmpty) ? genre.trim() : null;
    _activeMood = result.effectiveMusicMood;
    _activeGenre = cleanGenre;
    _isLoadingRecommendations = true;
    _recommendationsError = null;
    _recommendationsWarning = null;
    _recommendationsOrigin = null;
    notifyListeners();
    try {
      final res = (result.isAiPredicted && cleanGenre == null)
          ? await _musicService.fetchFaceRecommendationsResult(
              emotion: result.rawExpression ?? result.emotion.toLowerCase(),
              confidence: result.confidence ?? 0.9,
            )
          : await _musicService.fetchMoodSongsResult(
              result.effectiveMusicMood,
              genre: cleanGenre,
            );
      _recommendations = res.songs;
      _recommendationsWarning = res.warning;
      _recommendationsOrigin = res.discoveryOrigin;
    } on AppException catch (e) {
      _recommendationsError = e.message;
    } catch (e) {
      _recommendationsError = 'Failed to load recommendations: $e';
    } finally {
      _isLoadingRecommendations = false;
      notifyListeners();
    }
  }

  Future<void> loadRecommendationsForMood(
    String mood, {
    String? genre,
  }) async {
    final cleanGenre =
        (genre != null && genre.trim().isNotEmpty) ? genre.trim() : null;
    _activeMood = mood;
    _activeGenre = cleanGenre;
    _isLoadingRecommendations = true;
    _recommendationsError = null;
    _recommendationsWarning = null;
    _recommendationsOrigin = null;
    notifyListeners();
    try {
      final res = await _musicService.fetchMoodSongsResult(
        mood,
        genre: cleanGenre,
      );
      _recommendations = res.songs;
      _recommendationsWarning = res.warning;
      _recommendationsOrigin = res.discoveryOrigin;
    } on AppException catch (e) {
      _recommendationsError = e.message;
    } catch (e) {
      _recommendationsError = 'Failed to load $mood recommendations: $e';
    } finally {
      _isLoadingRecommendations = false;
      notifyListeners();
    }
  }

  void clear() {
    _trending = [];
    _trendingLabel = 'Popular on YouTube Music';
    _searchResults = [];
    _recommendations = [];
    _activeMood = null;
    _activeGenre = null;
    _trendingError = null;
    _searchError = null;
    _recommendationsError = null;
    _trendingWarning = null;
    _searchWarning = null;
    _recommendationsWarning = null;
    _trendingOrigin = null;
    _searchOrigin = null;
    _recommendationsOrigin = null;
    notifyListeners();
  }
}

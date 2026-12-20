import 'package:flutter/foundation.dart';

import '../../../core/errors/app_exception.dart';
import '../../music/models/song_model.dart';
import '../models/playlist_model.dart';
import '../services/library_service.dart';

/// Manages favourites, user playlists, and listening history.
class LibraryProvider extends ChangeNotifier {
  LibraryProvider(this._libraryService);

  final LibraryService _libraryService;

  List<SongModel> _savedSongs = [];
  String _selectedMoodFilter = 'All';
  List<SongModel> _favorites = [];
  List<PlaylistModel> _playlists = [];
  List<SongModel> _history = [];
  UserStatsModel? _stats;
  List<Map<String, dynamic>> _recentEmotions = [];
  UserPreferencesModel _preferences = const UserPreferencesModel();
  bool _isLoading = false;
  String? _errorMessage;
  void Function(UserPreferencesModel prefs)? onPreferencesLoaded;

  List<SongModel> get savedSongs => _savedSongs;
  String get selectedMoodFilter => _selectedMoodFilter;
  List<SongModel> get favorites => _favorites;
  List<PlaylistModel> get playlists => _playlists;
  List<SongModel> get history => _history;
  UserStatsModel? get stats => _stats;
  List<Map<String, dynamic>> get recentEmotions => _recentEmotions;
  UserPreferencesModel get preferences => _preferences;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  bool _songMatches(SongModel a, SongModel b) {
    if (a.id == b.id) return true;
    final ay = a.youtubeVideoId;
    final by = b.youtubeVideoId;
    return ay != null && ay.isNotEmpty && ay == by;
  }

  bool isSavedInLibrary(String songId) =>
      _savedSongs.any((s) => s.id == songId || s.youtubeVideoId == songId);

  bool isSavedSong(SongModel song) =>
      _savedSongs.any((s) => _songMatches(s, song));

  Future<void> recordPlayedSong(SongModel song) async {
    try {
      final saved = await _libraryService.savePlayedTrack(song);
      final matchesFilter = _selectedMoodFilter == 'All' ||
          saved.moods.any(
            (m) => m.toLowerCase() == _selectedMoodFilter.toLowerCase(),
          ) ||
          (saved.mood?.toLowerCase() == _selectedMoodFilter.toLowerCase());
      if (matchesFilter) {
        _savedSongs.removeWhere((s) => _songMatches(s, saved));
        _savedSongs.insert(0, saved);
      }
      _history.removeWhere((s) => _songMatches(s, saved));
      _history.insert(
        0,
        saved.copyWith(playedAt: saved.playedAt ?? DateTime.now()),
      );
      notifyListeners();
    } catch (_) {
      // Auto-save must never interrupt ongoing playback.
    }
  }

  Future<void> recordTrackCompletion(
    SongModel song, {
    required int durationPlayed,
    bool completed = true,
  }) async {
    try {
      await _libraryService.updatePlaybackProgress(
        song,
        durationPlayed: durationPlayed,
        completed: completed,
      );
    } catch (_) {
      // Background completion update must not disturb next track playback.
    }
  }

  Future<void> loadSavedByMood(String mood) async {
    _selectedMoodFilter = mood;
    _errorMessage = null;
    try {
      _savedSongs = await _libraryService.fetchSavedLibrary(mood: mood);
    } on AppException catch (e) {
      _errorMessage = e.message;
    } catch (e) {
      _errorMessage = 'Failed to load library: $e';
    }
    notifyListeners();
  }

  Future<bool> saveSongToLibrary(SongModel song, String moodCategory) async {
    try {
      await _libraryService.saveToLibrary(song, moodCategory);
      await loadSavedByMood(_selectedMoodFilter);
      return true;
    } on AppException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      return false;
    }
  }

  Future<bool> removeSongFromLibrary(String songId) async {
    try {
      await _libraryService.removeFromLibrary(songId);
      _savedSongs.removeWhere((s) => s.id == songId || s.youtubeVideoId == songId);
      notifyListeners();
      return true;
    } on AppException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      return false;
    }
  }

  bool isFavorite(String songId) =>
      _favorites.any((s) => s.id == songId || s.youtubeVideoId == songId);

  bool isFavoriteSong(SongModel song) =>
      _favorites.any((s) => _songMatches(s, song));

  Future<void> loadAll() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final results = await Future.wait<dynamic>([
        _libraryService.fetchFavorites(),
        _libraryService.fetchPlaylists(),
        _libraryService.fetchHistory(),
        _libraryService.fetchSavedLibrary(mood: _selectedMoodFilter),
        _libraryService
            .fetchUserStats()
            .catchError((_) => const UserStatsModel()),
        _libraryService
            .fetchRecentEmotions(limit: 8)
            .catchError((_) => <Map<String, dynamic>>[]),
        _libraryService
            .fetchUserPreferences()
            .catchError((_) => const UserPreferencesModel()),
      ]);
      _favorites = results[0] as List<SongModel>;
      _playlists = results[1] as List<PlaylistModel>;
      _history = results[2] as List<SongModel>;
      _savedSongs = results[3] as List<SongModel>;
      _stats = results[4] as UserStatsModel;
      _recentEmotions = results[5] as List<Map<String, dynamic>>;
      _preferences = results[6] as UserPreferencesModel;
      onPreferencesLoaded?.call(_preferences);
    } on AppException catch (e) {
      _errorMessage = e.message;
    } catch (e) {
      _errorMessage = 'Failed to load library: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> toggleFavorite(SongModel song) async {
    final currentlyFav = isFavoriteSong(song);
    if (currentlyFav) {
      _favorites.removeWhere((s) => _songMatches(s, song));
    } else {
      _favorites.insert(0, song.copyWith(isFavorite: true));
    }
    _errorMessage = null;
    notifyListeners();

    try {
      if (currentlyFav) {
        await _libraryService.removeFavorite(song.youtubeVideoId ?? song.id);
      } else {
        await _libraryService.addFavorite(song);
      }
      return true;
    } on AppException catch (e) {
      if (currentlyFav) {
        _favorites.insert(0, song);
      } else {
        _favorites.removeWhere((s) => _songMatches(s, song));
      }
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } catch (e) {
      if (currentlyFav) {
        _favorites.insert(0, song);
      } else {
        _favorites.removeWhere((s) => _songMatches(s, song));
      }
      _errorMessage = 'Could not update favourite: $e';
      notifyListeners();
      return false;
    }
  }

  Future<PlaylistModel?> createPlaylist({
    required String name,
    String? description,
    String? coverUrl,
  }) async {
    _errorMessage = null;
    try {
      final created = await _libraryService.createPlaylist(
        name: name,
        description: description,
        coverUrl: coverUrl,
      );
      _playlists = [created, ..._playlists];
      notifyListeners();
      return created;
    } on AppException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      return null;
    } catch (e) {
      _errorMessage = 'Unable to create playlist: $e';
      notifyListeners();
      return null;
    }
  }

  Future<PlaylistModel?> renamePlaylist(
    String id, {
    required String name,
    String? description,
  }) async {
    _errorMessage = null;
    try {
      final updated = await _libraryService.renamePlaylist(
        id,
        name: name,
        description: description,
      );
      final idx = _playlists.indexWhere((p) => p.id == id);
      if (idx >= 0) {
        _playlists[idx] = updated;
      }
      notifyListeners();
      return updated;
    } on AppException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      return null;
    } catch (e) {
      _errorMessage = 'Unable to rename playlist: $e';
      notifyListeners();
      return null;
    }
  }

  Future<bool> deletePlaylist(String id) async {
    try {
      await _libraryService.deletePlaylist(id);
      _playlists.removeWhere((p) => p.id == id);
      notifyListeners();
      return true;
    } on AppException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      return false;
    }
  }

  Future<PlaylistModel?> fetchPlaylistDetail(String id) async {
    try {
      return await _libraryService.fetchPlaylistDetail(id);
    } on AppException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      return null;
    }
  }

  Future<bool> addSongToPlaylist(String playlistId, SongModel song) async {
    try {
      await _libraryService.addSongToPlaylist(playlistId, song);
      await loadAll();
      return true;
    } on AppException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      return false;
    }
  }

  Future<bool> removeSongFromPlaylist(String playlistId, String songId) async {
    try {
      await _libraryService.removeSongFromPlaylist(playlistId, songId);
      await loadAll();
      return true;
    } on AppException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      return false;
    }
  }

  Future<bool> updatePreferences({
    bool? autoPlayNext,
    bool? audioNotifications,
  }) async {
    _errorMessage = null;
    try {
      _preferences = await _libraryService.updateUserPreferences(
        autoPlayNext: autoPlayNext,
        audioNotifications: audioNotifications,
      );
      onPreferencesLoaded?.call(_preferences);
      notifyListeners();
      return true;
    } on AppException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = 'Failed to update preferences: $e';
      notifyListeners();
      return false;
    }
  }

  void clear() {
    _savedSongs = [];
    _selectedMoodFilter = 'All';
    _favorites = [];
    _playlists = [];
    _history = [];
    _stats = null;
    _recentEmotions = [];
    _preferences = const UserPreferencesModel();
    _errorMessage = null;
    notifyListeners();
  }
}

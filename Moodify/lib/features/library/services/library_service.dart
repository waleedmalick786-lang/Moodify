import '../../../core/errors/app_exception.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../music/models/song_model.dart';
import '../models/playlist_model.dart';

class UserStatsModel {
  const UserStatsModel({
    this.playlistsCount = 0,
    this.favoritesCount = 0,
    this.libraryCount = 0,
    this.historySongsCount = 0,
    this.totalPlays = 0,
    this.totalDurationPlayedSeconds = 0,
    this.emotionScansCount = 0,
    this.totalMoodLogsCount = 0,
    this.topMood,
  });

  final int playlistsCount;
  final int favoritesCount;
  final int libraryCount;
  final int historySongsCount;
  final int totalPlays;
  final int totalDurationPlayedSeconds;
  final int emotionScansCount;
  final int totalMoodLogsCount;
  final String? topMood;

  factory UserStatsModel.fromJson(Map<String, dynamic> json) {
    int asInt(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
    return UserStatsModel(
      playlistsCount: asInt(json['playlistsCount']),
      favoritesCount: asInt(json['favoritesCount']),
      libraryCount: asInt(json['libraryCount']),
      historySongsCount: asInt(json['historySongsCount']),
      totalPlays: asInt(json['totalPlays']),
      totalDurationPlayedSeconds: asInt(json['totalDurationPlayedSeconds']),
      emotionScansCount: asInt(json['emotionScansCount']),
      totalMoodLogsCount: asInt(json['totalMoodLogsCount']),
      topMood: json['topMood']?.toString(),
    );
  }
}

class UserPreferencesModel {
  const UserPreferencesModel({
    this.autoPlayNext = true,
    this.audioNotifications = true,
  });

  final bool autoPlayNext;
  final bool audioNotifications;

  factory UserPreferencesModel.fromJson(Map<String, dynamic> json) {
    return UserPreferencesModel(
      autoPlayNext: json['autoPlayNext'] != false,
      audioNotifications: json['audioNotifications'] != false,
    );
  }
}

/// Handles favourites, playlists, and listening history via NestJS REST APIs.
class LibraryService {
  LibraryService(this._apiClient);

  final ApiClient _apiClient;

  Future<List<SongModel>> fetchSavedLibrary({String mood = 'All'}) async {
    final data = await _apiClient.get(
      ApiEndpoints.library,
      queryParams: {'mood': mood},
    );
    if (data is Map<String, dynamic> && data['items'] is List) {
      return (data['items'] as List)
          .whereType<Map<String, dynamic>>()
          .map((item) {
            final songMap = item['song'] is Map<String, dynamic>
                ? item['song'] as Map<String, dynamic>
                : item;
            return SongModel.fromJson({
              ...songMap,
              if (item['moodCategory'] != null) 'mood': item['moodCategory'],
              if (item['moods'] != null) 'moods': item['moods'],
              if (item['playCount'] != null) 'playCount': item['playCount'],
              if (item['libraryId'] != null) 'libraryId': item['libraryId'],
              if (item['lastPlayedAt'] != null)
                'lastPlayedAt': item['lastPlayedAt'],
            });
          })
          .toList();
    }
    return [];
  }

  Future<SongModel> savePlayedTrack(
    SongModel song, {
    int durationPlayed = 0,
    bool completed = false,
  }) async {
    final data = await _apiClient.post(
      ApiEndpoints.librarySavePlayed,
      body: {
        ...song.toJson(),
        if (song.mood != null && song.mood!.trim().isNotEmpty)
          'moodCategory': song.mood,
        'durationPlayed': durationPlayed,
        'completed': completed,
      },
    );
    if (data is Map<String, dynamic> && data['song'] is Map<String, dynamic>) {
      return SongModel.fromJson({
        ...(data['song'] as Map<String, dynamic>),
        if (data['moodCategory'] != null) 'mood': data['moodCategory'],
        if (data['moods'] != null) 'moods': data['moods'],
        if (data['playCount'] != null) 'playCount': data['playCount'],
        if (data['libraryId'] != null) 'libraryId': data['libraryId'],
      });
    }
    return song;
  }

  Future<void> updatePlaybackProgress(
    SongModel song, {
    required int durationPlayed,
    bool completed = false,
  }) async {
    await _apiClient.post(
      ApiEndpoints.history,
      body: {
        'songId': song.youtubeVideoId ?? song.id,
        ...song.toJson(),
        if (song.mood != null && song.mood!.trim().isNotEmpty)
          'moodCategory': song.mood,
        'durationPlayed': durationPlayed,
        'completed': completed,
        'isProgressUpdate': true,
      },
    );
  }

  Future<void> saveToLibrary(SongModel song, String moodCategory) async {
    await _apiClient.post(
      ApiEndpoints.libraryDownload,
      body: {
        'audioUrl': song.streamUrl ?? '',
        'title': song.title,
        'artist': song.artist,
        if (song.artworkUrl != null) 'thumbnailUrl': song.artworkUrl,
        'duration': song.durationSeconds,
        'moodCategory': moodCategory,
      },
    );
  }

  Future<void> removeFromLibrary(String songId) async {
    await _apiClient.delete('${ApiEndpoints.library}/$songId');
  }

  Future<List<SongModel>> fetchFavorites() async {
    final data = await _apiClient.get(ApiEndpoints.favorites);
    return _parseSongs(data);
  }

  Future<void> addFavorite(SongModel song) async {
    await _apiClient.post(
      ApiEndpoints.favoriteSong(song.id),
      body: song.toJson(),
    );
  }

  Future<void> removeFavorite(String songId) async {
    await _apiClient.delete(ApiEndpoints.favoriteSong(songId));
  }

  Future<List<PlaylistModel>> fetchPlaylists() async {
    final data = await _apiClient.get(ApiEndpoints.playlists);
    final List<dynamic> list;
    if (data is List) {
      list = data;
    } else if (data is Map<String, dynamic> && data['playlists'] is List) {
      list = data['playlists'] as List;
    } else {
      list = [];
    }
    return list
        .whereType<Map<String, dynamic>>()
        .map(PlaylistModel.fromJson)
        .toList();
  }

  Future<PlaylistModel> fetchPlaylistDetail(String id) async {
    final data = await _apiClient.get(ApiEndpoints.playlistById(id));
    if (data is Map<String, dynamic>) {
      final raw = data['playlist'] is Map<String, dynamic>
          ? data['playlist'] as Map<String, dynamic>
          : data;
      return PlaylistModel.fromJson(raw);
    }
    throw AppException('Unexpected playlist response.');
  }

  Future<PlaylistModel> createPlaylist({
    required String name,
    String? description,
    String? coverUrl,
  }) async {
    final data = await _apiClient.post(
      ApiEndpoints.playlists,
      body: {
        'name': name.trim(),
        if (description != null && description.trim().isNotEmpty)
          'description': description.trim(),
        if (coverUrl != null && coverUrl.trim().isNotEmpty)
          'coverUrl': coverUrl.trim(),
      },
    );
    if (data is Map<String, dynamic>) {
      final raw = data['playlist'] is Map<String, dynamic>
          ? data['playlist'] as Map<String, dynamic>
          : data;
      return PlaylistModel.fromJson(raw);
    }
    throw AppException('Unexpected response when creating playlist.');
  }

  Future<PlaylistModel> renamePlaylist(
    String id, {
    required String name,
    String? description,
  }) async {
    final data = await _apiClient.patch(
      ApiEndpoints.playlistById(id),
      body: {
        'name': name.trim(),
        if (description != null) 'description': description.trim(),
      },
    );
    if (data is Map<String, dynamic>) {
      final raw = data['playlist'] is Map<String, dynamic>
          ? data['playlist'] as Map<String, dynamic>
          : data;
      return PlaylistModel.fromJson(raw);
    }
    throw AppException('Unexpected response when updating playlist.');
  }

  Future<void> deletePlaylist(String id) async {
    await _apiClient.delete(ApiEndpoints.playlistById(id));
  }

  Future<void> addSongToPlaylist(String playlistId, SongModel song) async {
    await _apiClient.post(
      ApiEndpoints.playlistSongs(playlistId),
      body: {
        'songId': song.id,
        ...song.toJson(),
      },
    );
  }

  Future<void> removeSongFromPlaylist(String playlistId, String songId) async {
    await _apiClient.delete(ApiEndpoints.playlistSong(playlistId, songId));
  }

  Future<UserStatsModel> fetchUserStats() async {
    final data = await _apiClient.get(ApiEndpoints.userStats);
    if (data is Map<String, dynamic>) {
      final raw = data['stats'] is Map<String, dynamic>
          ? data['stats'] as Map<String, dynamic>
          : data;
      return UserStatsModel.fromJson(raw);
    }
    return const UserStatsModel();
  }

  Future<UserPreferencesModel> fetchUserPreferences() async {
    final data = await _apiClient.get(ApiEndpoints.userPreferences);
    if (data is Map<String, dynamic>) {
      final raw = data['preferences'] is Map<String, dynamic>
          ? data['preferences'] as Map<String, dynamic>
          : data;
      return UserPreferencesModel.fromJson(raw);
    }
    return const UserPreferencesModel();
  }

  Future<UserPreferencesModel> updateUserPreferences({
    bool? autoPlayNext,
    bool? audioNotifications,
  }) async {
    final data = await _apiClient.patch(
      ApiEndpoints.userPreferences,
      body: {
        'autoPlayNext': ?autoPlayNext,
        'audioNotifications': ?audioNotifications,
      },
    );
    if (data is Map<String, dynamic>) {
      final raw = data['preferences'] is Map<String, dynamic>
          ? data['preferences'] as Map<String, dynamic>
          : data;
      return UserPreferencesModel.fromJson(raw);
    }
    return const UserPreferencesModel();
  }

  Future<List<Map<String, dynamic>>> fetchRecentEmotions({int limit = 10}) async {
    final data = await _apiClient.get(
      ApiEndpoints.emotionsHistory,
      queryParams: {'limit': '$limit'},
    );
    if (data is Map<String, dynamic> && data['history'] is List) {
      return (data['history'] as List)
          .whereType<Map<String, dynamic>>()
          .toList();
    }
    return [];
  }

  Future<List<SongModel>> fetchHistory() async {
    final data = await _apiClient.get(ApiEndpoints.history);
    return _parseSongs(data);
  }

  List<SongModel> _parseSongs(dynamic data) {
    final List<dynamic> list;
    if (data is List) {
      list = data;
    } else if (data is Map<String, dynamic>) {
      final nested =
          data['songs'] ?? data['favorites'] ?? data['history'] ?? data['data'];
      list = nested is List ? nested : [];
    } else {
      list = [];
    }
    return list
        .whereType<Map<String, dynamic>>()
        .map((item) {
          final songMap = item['song'] is Map<String, dynamic>
              ? item['song'] as Map<String, dynamic>
              : item;
          return SongModel.fromJson({
            ...songMap,
            if (item['moodCategory'] != null && songMap['mood'] == null)
              'mood': item['moodCategory'],
            if (item['playCount'] != null) 'playCount': item['playCount'],
            if (item['durationPlayed'] != null)
              'durationPlayed': item['durationPlayed'],
            if (item['playedAt'] != null) 'playedAt': item['playedAt'],
          });
        })
        .toList();
  }
}

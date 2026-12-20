/// REST API endpoint paths coordinated with the NestJS backend.
class ApiEndpoints {
  ApiEndpoints._();

  // Authentication & Profile
  static const String register = '/auth/register';
  static const String login = '/auth/login';
  static const String me = '/auth/me';
  static const String userProfile = '/users/profile';
  static const String userStats = '/users/stats';
  static const String userPreferences = '/users/preferences';

  // Music
  static const String musicSearch = '/music/search';
  static const String musicTrending = '/music/trending';
  static String musicById(String id) => '/music/$id';
  static String musicStream(String id) => '/music/$id/stream';

  // Emotion & Moods
  static const String emotions = '/emotions';
  static const String emotionsDetect = '/emotions/detect';
  static const String emotionsHistory = '/emotions/history';
  static const String moods = '/moods';
  static String moodSongs(String mood) => '/moods/${Uri.encodeComponent(mood)}/songs';

  // Favourites
  static const String favorites = '/favorites';
  static String favoriteSong(String songId) => '/favorites/$songId';

  // Playlists
  static const String playlists = '/playlists';
  static String playlistById(String id) => '/playlists/$id';
  static String playlistSongs(String id) => '/playlists/$id/songs';
  static String playlistSong(String id, String songId) =>
      '/playlists/$id/songs/$songId';
  static String playlistReorder(String id) => '/playlists/$id/reorder';

  // Recommendations
  static const String recommendations = '/recommendations';

  // Personal Library (user_library with mood filters)
  static const String library = '/library';
  static const String librarySavePlayed = '/library/save-played';
  static const String libraryDownload = '/library/download';
  static String libraryStream(String libraryId) => '/library/$libraryId/stream';

  // History
  static const String history = '/history';
}

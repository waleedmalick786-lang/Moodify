import '../../music/models/song_model.dart';

/// User playlist returned by `/api/playlists`.
class PlaylistModel {
  const PlaylistModel({
    required this.id,
    required this.name,
    this.description,
    this.coverUrl,
    this.songs = const [],
    this.songCount = 0,
  });

  final String id;
  final String name;
  final String? description;
  final String? coverUrl;
  final List<SongModel> songs;
  final int songCount;

  int get effectiveCount => songs.isNotEmpty ? songs.length : songCount;

  factory PlaylistModel.fromJson(Map<String, dynamic> json) {
    final rawSongs = json['songs'] ?? json['tracks'];
    final parsedSongs = rawSongs is List
        ? rawSongs
            .whereType<Map<String, dynamic>>()
            .map(SongModel.fromJson)
            .toList()
        : <SongModel>[];

    final rawCount = json['songCount'] ?? json['tracksCount'];
    final parsedCount = rawCount is num
        ? rawCount.toInt()
        : int.tryParse(rawCount?.toString() ?? '') ?? parsedSongs.length;

    return PlaylistModel(
      id: (json['id'] ?? json['_id'] ?? '').toString(),
      name: (json['name'] ?? json['title'] ?? 'Untitled Playlist').toString(),
      description: json['description']?.toString(),
      coverUrl: json['coverUrl']?.toString() ?? json['artworkUrl']?.toString(),
      songs: parsedSongs,
      songCount: parsedCount,
    );
  }
}

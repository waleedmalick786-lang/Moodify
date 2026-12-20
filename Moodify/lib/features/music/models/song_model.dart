/// Track metadata returned by the Express backend (YouTube discovery or authorized audio).
class SongModel {
  const SongModel({
    required this.id,
    required this.title,
    required this.artist,
    this.artworkUrl,
    this.durationSeconds = 0,
    this.genre,
    this.mood,
    this.moods = const [],
    this.streamUrl,
    this.youtubeVideoId,
    this.videoUrl,
    this.publicUrl,
    this.libraryId,
    this.licenseType,
    this.source = 'youtube',
    this.downloadAllowed = false,
    this.embeddable = true,
    this.embedRestrictionReason,
    this.discoveryOrigin,
    this.isFavorite = false,
    this.playCount = 0,
    this.durationPlayed = 0,
    this.playedAt,
  });

  final String id;
  final String title;
  final String artist;
  final String? artworkUrl;
  final int durationSeconds;
  final String? genre;
  final String? mood;
  final List<String> moods;
  final String? streamUrl;
  final String? youtubeVideoId;
  final String? videoUrl;
  final String? publicUrl;
  final String? libraryId;
  final String? licenseType;
  final String source;
  final bool downloadAllowed;
  final bool embeddable;
  final String? embedRestrictionReason;
  final String? discoveryOrigin;
  final bool isFavorite;
  final int playCount;
  final int durationPlayed;
  final DateTime? playedAt;

  Duration get duration => Duration(seconds: durationSeconds);

  bool get isYoutube =>
      (source == 'youtube' || (youtubeVideoId?.isNotEmpty ?? false)) &&
      (streamUrl == null || streamUrl!.isEmpty);

  bool get isNativePlayable =>
      !isYoutube && streamUrl != null && streamUrl!.trim().isNotEmpty;

  String? get shareUrl {
    if (isYoutube && videoUrl != null && videoUrl!.isNotEmpty) {
      return videoUrl;
    }
    if (youtubeVideoId != null && youtubeVideoId!.isNotEmpty) {
      return 'https://www.youtube.com/watch?v=$youtubeVideoId';
    }
    if (publicUrl != null && publicUrl!.startsWith('http')) {
      return publicUrl;
    }
    if (streamUrl != null && streamUrl!.startsWith('http')) {
      return streamUrl;
    }
    return null;
  }

  SongModel copyWith({
    String? id,
    String? title,
    String? artist,
    String? artworkUrl,
    int? durationSeconds,
    String? genre,
    String? mood,
    List<String>? moods,
    String? streamUrl,
    String? youtubeVideoId,
    String? videoUrl,
    String? publicUrl,
    String? libraryId,
    String? licenseType,
    String? source,
    bool? downloadAllowed,
    bool? embeddable,
    String? embedRestrictionReason,
    String? discoveryOrigin,
    bool? isFavorite,
    int? playCount,
    int? durationPlayed,
    DateTime? playedAt,
  }) {
    return SongModel(
      id: id ?? this.id,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      genre: genre ?? this.genre,
      mood: mood ?? this.mood,
      moods: moods ?? this.moods,
      streamUrl: streamUrl ?? this.streamUrl,
      youtubeVideoId: youtubeVideoId ?? this.youtubeVideoId,
      videoUrl: videoUrl ?? this.videoUrl,
      publicUrl: publicUrl ?? this.publicUrl,
      libraryId: libraryId ?? this.libraryId,
      licenseType: licenseType ?? this.licenseType,
      source: source ?? this.source,
      downloadAllowed: downloadAllowed ?? this.downloadAllowed,
      embeddable: embeddable ?? this.embeddable,
      embedRestrictionReason:
          embedRestrictionReason ?? this.embedRestrictionReason,
      discoveryOrigin: discoveryOrigin ?? this.discoveryOrigin,
      isFavorite: isFavorite ?? this.isFavorite,
      playCount: playCount ?? this.playCount,
      durationPlayed: durationPlayed ?? this.durationPlayed,
      playedAt: playedAt ?? this.playedAt,
    );
  }

  factory SongModel.fromJson(Map<String, dynamic> json) {
    final rawArtist = json['artist'] ?? json['user'];
    final artistName = rawArtist is Map<String, dynamic>
        ? (rawArtist['name'] ?? rawArtist['handle'] ?? 'Unknown Artist')
            .toString()
        : (rawArtist ?? json['artistName'] ?? 'Unknown Artist').toString();

    final rawArtwork = json['thumbnailUrl'] ??
        json['artworkUrl'] ??
        json['artwork'] ??
        json['coverUrl'];
    String? artwork;
    if (rawArtwork is String && rawArtwork.isNotEmpty) {
      artwork = rawArtwork;
    } else if (rawArtwork is Map<String, dynamic>) {
      artwork = (rawArtwork['480x480'] ??
              rawArtwork['150x150'] ??
              rawArtwork['1000x1000'])
          ?.toString();
    }

    final rawDuration = json['durationSeconds'] ?? json['duration'] ?? 0;
    final parsedDuration = rawDuration is num
        ? rawDuration.toInt()
        : int.tryParse(rawDuration.toString()) ?? 0;

    final stream = json['streamUrl']?.toString() ?? json['url']?.toString();
    final ytId = json['youtubeVideoId']?.toString();
    final src = json['source']?.toString() ??
        (stream != null && stream.isNotEmpty ? 'authorized' : 'youtube');

    final rawPlayCount = json['playCount'] ?? json['play_count'] ?? 0;
    final parsedPlayCount = rawPlayCount is num
        ? rawPlayCount.toInt()
        : int.tryParse(rawPlayCount.toString()) ?? 0;

    final rawDurPlayed = json['durationPlayed'] ?? json['duration_played'] ?? 0;
    final parsedDurPlayed = rawDurPlayed is num
        ? rawDurPlayed.toInt()
        : int.tryParse(rawDurPlayed.toString()) ?? 0;

    final rawMoods = json['moods'];
    final parsedMoods = rawMoods is List
        ? rawMoods
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : const <String>[];

    final moodVal = json['mood']?.toString() ?? json['moodCategory']?.toString();
    final playedAtRaw = json['playedAt'] ?? json['lastPlayedAt'];

    return SongModel(
      id: (json['id'] ?? json['songId'] ?? ytId ?? json['trackId'] ?? '')
          .toString(),
      title: (json['title'] ?? 'Untitled Track').toString(),
      artist: artistName,
      artworkUrl: artwork,
      durationSeconds: parsedDuration,
      genre: json['genre']?.toString(),
      mood: moodVal,
      moods: parsedMoods.isNotEmpty
          ? parsedMoods
          : (moodVal != null && moodVal.isNotEmpty && moodVal != 'General'
              ? [moodVal]
              : const []),
      streamUrl: stream,
      youtubeVideoId: ytId,
      videoUrl: json['videoUrl']?.toString() ?? json['watchUrl']?.toString(),
      publicUrl: json['publicUrl']?.toString(),
      libraryId: json['libraryId']?.toString(),
      licenseType: json['licenseType']?.toString(),
      source: src,
      downloadAllowed: json['downloadAllowed'] == true,
      embeddable: json['embeddable'] != false,
      embedRestrictionReason: json['embedRestrictionReason']?.toString(),
      discoveryOrigin: json['discoveryOrigin']?.toString(),
      isFavorite: json['isFavorite'] == true || json['isFavourite'] == true,
      playCount: parsedPlayCount,
      durationPlayed: parsedDurPlayed,
      playedAt: playedAtRaw is String ? DateTime.tryParse(playedAtRaw) : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        if (artworkUrl != null) 'thumbnailUrl': artworkUrl,
        'duration': durationSeconds,
        if (genre != null) 'genre': genre,
        if (mood != null) 'mood': mood,
        if (moods.isNotEmpty) 'moods': moods,
        if (streamUrl != null) 'streamUrl': streamUrl,
        if (publicUrl != null) 'publicUrl': publicUrl,
        if (licenseType != null) 'licenseType': licenseType,
        'source': source,
        'downloadAllowed': downloadAllowed,
        'embeddable': embeddable,
        if (embedRestrictionReason != null)
          'embedRestrictionReason': embedRestrictionReason,
        if (youtubeVideoId != null) 'youtubeVideoId': youtubeVideoId,
        if (videoUrl != null) 'videoUrl': videoUrl,
      };
}

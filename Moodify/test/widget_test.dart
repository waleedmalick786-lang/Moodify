import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:moodify/core/network/api_client.dart';
import 'package:moodify/core/utils/duration_formatter.dart';
import 'package:moodify/core/utils/validators.dart';
import 'package:moodify/core/widgets/discovery_warning_banner.dart';
import 'package:moodify/features/emotion/models/emotion_result.dart';
import 'package:moodify/features/emotion/providers/emotion_provider.dart';
import 'package:moodify/features/emotion/screens/emotion_result_screen.dart';
import 'package:moodify/features/emotion/services/emotion_classifier_service.dart';
import 'package:moodify/features/emotion/services/emotion_service.dart';
import 'package:moodify/features/library/models/playlist_model.dart';
import 'package:moodify/features/library/providers/library_provider.dart';
import 'package:moodify/features/library/screens/playlists_screen.dart';
import 'package:moodify/features/library/services/library_service.dart';
import 'package:moodify/features/music/models/song_model.dart';
import 'package:moodify/features/music/providers/music_provider.dart';
import 'package:moodify/features/music/providers/player_provider.dart';
import 'package:moodify/features/music/screens/recommendations_screen.dart';
import 'package:moodify/features/music/services/music_service.dart';
import 'package:provider/provider.dart';

class _StubApiClient extends ApiClient {
  String playlistName = 'Original Playlist';
  String playlistDescription = 'Old notes';
  final List<Map<String, String?>> recommendationCalls = [];

  @override
  Future<dynamic> get(
    String path, {
    Map<String, String>? queryParams,
    bool requiresAuth = true,
  }) async {
    if (path.startsWith('/playlists/pl_1')) {
      return {
        'playlist': {
          'id': 'pl_1',
          'name': playlistName,
          'description': playlistDescription,
          'songs': <Map<String, dynamic>>[],
          'songCount': 0,
        },
      };
    }
    if (path == '/playlists') {
      return {
        'playlists': [
          {
            'id': 'pl_1',
            'name': playlistName,
            'description': playlistDescription,
            'songs': <Map<String, dynamic>>[],
            'songCount': 0,
          },
        ],
      };
    }
    if (path == '/favorites') return {'favorites': <Map<String, dynamic>>[]};
    if (path == '/history') return {'history': <Map<String, dynamic>>[]};
    if (path == '/library') return {'items': <Map<String, dynamic>>[]};
    if (path == '/users/stats') {
      return {
        'stats': {
          'playlistsCount': 1,
          'favoritesCount': 0,
          'libraryCount': 0,
          'historySongsCount': 0,
          'totalPlays': 0,
          'totalDurationPlayedSeconds': 0,
          'emotionScansCount': 0,
        },
      };
    }
    if (path == '/users/preferences') {
      return {
        'preferences': {'autoPlayNext': true, 'audioNotifications': true},
      };
    }
    if (path.startsWith('/emotions/history')) {
      return {'history': <Map<String, dynamic>>[]};
    }
    return {
      'source': 'archive_creative_commons',
      'label': 'Playable In-App Audio (YouTube Unavailable)',
      'youtubeAvailable': false,
      'warning': 'YouTube discovery is temporarily unavailable.',
      'songs': [
        {
          'id': 'ia_1',
          'title': 'Archive Track',
          'artist': 'CC Artist',
          'source': 'authorized',
          'streamUrl': 'https://archive.org/download/DWK123/test.mp3',
          'downloadAllowed': true,
          'embeddable': false,
        },
      ],
    };
  }

  @override
  Future<dynamic> post(
    String path, {
    Object? body,
    bool requiresAuth = true,
  }) async {
    if (path == '/recommendations' && body is Map<String, dynamic>) {
      final mood = body['mood']?.toString() ?? 'Happy';
      final genre = body['genre']?.toString();
      recommendationCalls.add({'mood': mood, 'genre': genre});
      return {
        'source': 'manual',
        'mood': mood,
        'genre': ?genre,
        'discoveryOrigin': 'archive_fallback',
        'youtubeAvailable': true,
        'youtubeStatus': 'cached',
        'songs': [
          {
            'id': 'ia_${mood}_${genre ?? 'all'}',
            'title': genre != null ? '$mood $genre Track' : '$mood Mix Track',
            'artist': 'Test Artist',
            'source': 'authorized',
            'streamUrl': 'https://archive.org/download/DWK123/test.mp3',
            'downloadAllowed': true,
            'embeddable': false,
          },
        ],
      };
    }
    return <String, dynamic>{};
  }

  @override
  Future<dynamic> patch(
    String path, {
    Object? body,
    bool requiresAuth = true,
  }) async {
    if (path == '/playlists/pl_1' && body is Map<String, dynamic>) {
      playlistName = body['name']?.toString() ?? playlistName;
      if (body.containsKey('description')) {
        playlistDescription = body['description']?.toString() ?? '';
      }
      return {
        'playlist': {
          'id': 'pl_1',
          'name': playlistName,
          'description': playlistDescription,
          'songs': <Map<String, dynamic>>[],
          'songCount': 0,
        },
      };
    }
    return <String, dynamic>{};
  }
}

class _SpyAudioPlayer implements AudioPlayer {
  final _playingController = StreamController<bool>.broadcast();
  final _positionController = StreamController<Duration>.broadcast();
  final _durationController = StreamController<Duration?>.broadcast();
  final _processingController = StreamController<ProcessingState>.broadcast();
  final _eventController = StreamController<PlaybackEvent>.broadcast();

  int setAudioSourceCalls = 0;
  int playCalls = 0;
  int stopCalls = 0;
  String? lastUri;

  @override
  Stream<bool> get playingStream => _playingController.stream;

  @override
  Stream<Duration> get positionStream => _positionController.stream;

  @override
  Stream<Duration?> get durationStream => _durationController.stream;

  @override
  Stream<ProcessingState> get processingStateStream =>
      _processingController.stream;

  @override
  Stream<PlaybackEvent> get playbackEventStream => _eventController.stream;

  @override
  bool get playing => false;

  @override
  AudioSource? get audioSource => null;

  @override
  Future<Duration?> setAudioSource(
    AudioSource source, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
  }) async {
    setAudioSourceCalls++;
    if (source is UriAudioSource) {
      lastUri = source.uri.toString();
    }
    return const Duration(seconds: 180);
  }

  @override
  Future<void> play() async {
    playCalls++;
    _processingController.add(ProcessingState.ready);
    _playingController.add(true);
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }

  @override
  Future<void> dispose() async {
    await _playingController.close();
    await _positionController.close();
    await _durationController.close();
    await _processingController.close();
    await _eventController.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Validators', () {
    test('validates email format', () {
      expect(Validators.email(''), isNotNull);
      expect(Validators.email('invalid-email'), isNotNull);
      expect(Validators.email('waleed@moodify.app'), isNull);
    });

    test('validates password length', () {
      expect(Validators.password('123'), isNotNull);
      expect(Validators.password('123456'), isNull);
    });
  });

  group('formatDuration', () {
    test('formats seconds into m:ss', () {
      expect(formatDuration(const Duration(seconds: 0)), '0:00');
      expect(formatDuration(const Duration(seconds: 84)), '1:24');
      expect(formatDuration(const Duration(minutes: 4, seconds: 17)), '4:17');
    });
  });

  group('Models & MoodCatalog', () {
    test('parses SongModel from NestJS/Audius JSON', () {
      final song = SongModel.fromJson({
        'id': 'trk_1',
        'title': 'Good Life',
        'user': {'name': 'OneRepublic'},
        'artwork': {'480x480': 'https://example.com/art.jpg'},
        'duration': 257,
      });
      expect(song.id, 'trk_1');
      expect(song.title, 'Good Life');
      expect(song.artist, 'OneRepublic');
      expect(song.artworkUrl, 'https://example.com/art.jpg');
      expect(song.durationSeconds, 257);
    });

    test('parses PlaylistModel with nested songs', () {
      final playlist = PlaylistModel.fromJson({
        'id': 'pl_1',
        'name': 'Morning Vibes',
        'songs': [
          {'id': '1', 'title': 'Track 1', 'artist': 'Artist 1'},
        ],
      });
      expect(playlist.name, 'Morning Vibes');
      expect(playlist.effectiveCount, 1);
    });

    test('maps primary moods and AI expressions to expected genres and music moods', () {
      expect(MoodCatalog.manualMoods.map((m) => m.name).toList(), [
        'Happy',
        'Sad',
        'Relaxed',
        'Energetic',
        'Romantic',
        'Chill',
      ]);
      expect(MoodCatalog.forName('Happy').genres, contains('Pop'));
      expect(MoodCatalog.forName('Sad').genres, contains('Acoustic'));
      expect(MoodCatalog.forName('Relaxed').genres, contains('Lo-fi'));
      expect(MoodCatalog.forName('Angry').genres, contains('Rock'));

      const aiSurprise = EmotionResult(
        emotion: 'Energetic',
        rawExpression: 'surprise',
        confidence: 0.89,
        source: EmotionSource.aiDetected,
      );
      expect(aiSurprise.effectiveMusicMood, 'Energetic');
      expect(aiSurprise.isLowConfidence, isFalse);

      const aiLow = EmotionResult(
        emotion: 'Relaxed',
        rawExpression: 'fear',
        confidence: 0.41,
        source: EmotionSource.aiDetected,
      );
      expect(aiLow.effectiveMusicMood, 'Relaxed');
      expect(aiLow.isLowConfidence, isTrue);
    });

    test('parses multi-moods, shareUrl, and source flags on SongModel', () {
      final yt = SongModel.fromJson({
        'id': 'vid12345678',
        'youtubeVideoId': 'vid12345678',
        'title': 'Song A',
        'artist': 'Artist A',
        'source': 'youtube',
        'moodCategory': 'Happy',
        'moods': ['Happy', 'Energetic'],
        'playCount': 3,
      });
      expect(yt.isYoutube, isTrue);
      expect(yt.isNativePlayable, isFalse);
      expect(yt.moods, ['Happy', 'Energetic']);
      expect(yt.playCount, 3);
      expect(yt.shareUrl, 'https://www.youtube.com/watch?v=vid12345678');

      final arc = SongModel.fromJson({
        'id': 'ia_1',
        'title': 'CC Track',
        'artist': 'ProleteR',
        'source': 'authorized',
        'streamUrl': 'https://archive.org/download/DWK123/test.mp3',
        'publicUrl': 'https://archive.org/details/DWK123',
        'downloadAllowed': true,
      });
      expect(arc.isYoutube, isFalse);
      expect(arc.isNativePlayable, isTrue);
      expect(arc.shareUrl, 'https://archive.org/details/DWK123');
    });

    testWidgets('DiscoveryWarningBanner renders non-fatal quota notice and Retry',
        (tester) async {
      var retried = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DiscoveryWarningBanner(
              message: 'YouTube discovery is temporarily unavailable.',
              onRetry: () => retried = true,
            ),
          ),
        ),
      );
      expect(
        find.text('YouTube discovery is temporarily unavailable.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Retry'));
      expect(retried, isTrue);
    });

    test('MusicService preserves warning envelope and Archive fallback songs',
        () async {
      final service = MusicService(_StubApiClient());
      final result = await service.fetchPopularResult();
      expect(result.youtubeAvailable, isFalse);
      expect(result.warning, 'YouTube discovery is temporarily unavailable.');
      expect(result.songs, hasLength(1));
      expect(result.songs.first.isNativePlayable, isTrue);
    });

    test('PlayerProvider routes non-embeddable YouTube away from just_audio and plays Archive via just_audio',
        () async {
      final spyPlayer = _SpyAudioPlayer();
      final provider = PlayerProvider(
        MusicService(_StubApiClient()),
        audioPlayer: spyPlayer,
      );

      final blockedYt = SongModel.fromJson({
        'id': 'vid12345678',
        'youtubeVideoId': 'vid12345678',
        'title': 'Blocked Embed',
        'artist': 'YouTube Artist',
        'videoUrl': 'https://www.youtube.com/watch?v=vid12345678',
        'source': 'youtube',
        'embeddable': false,
      });

      await provider.playSong(blockedYt);
      expect(provider.playbackMode, PlaybackMode.youtubeBlocked);
      expect(provider.isLoadingTrack, isFalse);
      expect(provider.canFallbackToExternalYoutube, isTrue);
      expect(spyPlayer.setAudioSourceCalls, 0);

      final archive = SongModel.fromJson({
        'id': 'ia_1',
        'title': 'Archive Track',
        'artist': 'CC Artist',
        'source': 'authorized',
        'streamUrl': 'https://archive.org/download/DWK123/test.mp3',
        'downloadAllowed': true,
        'embeddable': false,
      });

      await provider.playSong(archive);
      await Future<void>.delayed(Duration.zero);
      expect(provider.playbackMode, PlaybackMode.nativeAudio);
      expect(spyPlayer.setAudioSourceCalls, 1);
      expect(spyPlayer.playCalls, 1);
      expect(spyPlayer.lastUri, 'https://archive.org/download/DWK123/test.mp3');

      provider.dispose();
    });

    test('Validators.optionalHttpUrl, UserStatsModel, UserPreferencesModel & discoveryOrigin parse cleanly', () {
      expect(Validators.optionalHttpUrl(''), isNull);
      expect(Validators.optionalHttpUrl('https://example.com/cover.jpg'), isNull);
      expect(Validators.optionalHttpUrl('javascript:alert(1)'), isNotNull);

      final stats = UserStatsModel.fromJson({
        'playlistsCount': 2,
        'favoritesCount': 5,
        'libraryCount': 12,
        'historySongsCount': 9,
        'totalPlays': 24,
        'totalDurationPlayedSeconds': 3600,
        'emotionScansCount': 7,
        'topMood': 'Happy',
      });
      expect(stats.totalPlays, 24);
      expect(stats.emotionScansCount, 7);
      expect(stats.topMood, 'Happy');

      final prefs = UserPreferencesModel.fromJson({
        'autoPlayNext': false,
        'audioNotifications': true,
      });
      expect(prefs.autoPlayNext, isFalse);
      expect(prefs.audioNotifications, isTrue);

      final cachedYt = SongModel.fromJson({
        'id': 'yt_cached_1',
        'youtubeVideoId': 'yt_cached_1',
        'title': 'Cached YT',
        'artist': 'Artist',
        'source': 'youtube',
        'discoveryOrigin': 'youtube_cached',
        'embedRestrictionReason': 'Age restricted',
      });
      expect(cachedYt.discoveryOrigin, 'youtube_cached');
      expect(cachedYt.embedRestrictionReason, 'Age restricted');
    });

    testWidgets('EmotionResultScreen supports manual mood correction without changing AI/manual semantics',
        (tester) async {
      final api = _StubApiClient();
      final emotionProvider = EmotionProvider(
        classifierService: EmotionClassifierService(),
        emotionService: EmotionService(api),
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<EmotionProvider>.value(
          value: emotionProvider,
          child: const MaterialApp(
            home: EmotionResultScreen(),
          ),
        ),
      );

      expect(find.text('Wrong mood? Select manually'), findsOneWidget);
      await tester.tap(find.text('Wrong mood? Select manually'));
      await tester.pumpAndSettle();
      expect(find.text('Select Your Actual Mood'), findsOneWidget);
      await tester.tap(find.text('Chill'));
      await tester.pumpAndSettle();

      expect(emotionProvider.currentResult?.emotion, 'Chill');
      expect(emotionProvider.currentResult?.isAiPredicted, isFalse);
      emotionProvider.dispose();
    });

    testWidgets('PlaylistsScreen renames playlist without TextEditingController disposal crash',
        (tester) async {
      final api = _StubApiClient();
      final musicService = MusicService(api);
      final libraryProvider = LibraryProvider(LibraryService(api));
      final playerProvider = PlayerProvider(
        musicService,
        audioPlayer: _SpyAudioPlayer(),
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<LibraryProvider>.value(value: libraryProvider),
            ChangeNotifierProvider<PlayerProvider>.value(value: playerProvider),
          ],
          child: const MaterialApp(
            home: PlaylistsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Original Playlist'), findsOneWidget);
      await tester.tap(find.text('Original Playlist'));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.more_vert_rounded));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Rename Playlist'));
      await tester.pumpAndSettle();

      final nameField = find.widgetWithText(TextField, 'Original Playlist');
      expect(nameField, findsOneWidget);
      await tester.enterText(nameField, 'Renamed Favorites');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Renamed Favorites'), findsWidgets);

      playerProvider.dispose();
      libraryProvider.dispose();
    });

    testWidgets('RecommendationsScreen genre filter buttons work interactively across moods',
        (tester) async {
      final api = _StubApiClient();
      final musicService = MusicService(api);
      final musicProvider = MusicProvider(musicService);
      final emotionProvider = EmotionProvider(
        classifierService: EmotionClassifierService(),
        emotionService: EmotionService(api),
      );
      final libraryProvider = LibraryProvider(LibraryService(api));
      final playerProvider = PlayerProvider(
        musicService,
        audioPlayer: _SpyAudioPlayer(),
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<MusicProvider>.value(value: musicProvider),
            ChangeNotifierProvider<EmotionProvider>.value(value: emotionProvider),
            ChangeNotifierProvider<LibraryProvider>.value(value: libraryProvider),
            ChangeNotifierProvider<PlayerProvider>.value(value: playerProvider),
          ],
          child: const MaterialApp(
            home: RecommendationsScreen(moodOverride: 'Happy'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('All'), findsOneWidget);
      expect(find.text('Pop'), findsOneWidget);
      expect(find.text('Dance'), findsOneWidget);
      expect(find.text('Upbeat'), findsOneWidget);

      await tester.tap(find.text('Dance'));
      await tester.pumpAndSettle();
      expect(api.recommendationCalls.last['mood'], 'Happy');
      expect(api.recommendationCalls.last['genre'], 'Dance');
      expect(find.text('Happy Dance Track'), findsOneWidget);

      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      expect(api.recommendationCalls.last['genre'], isNull);

      // Verify Sad category renders & filters with its own genres too.
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<MusicProvider>.value(value: musicProvider),
            ChangeNotifierProvider<EmotionProvider>.value(value: emotionProvider),
            ChangeNotifierProvider<LibraryProvider>.value(value: libraryProvider),
            ChangeNotifierProvider<PlayerProvider>.value(value: playerProvider),
          ],
          child: const MaterialApp(
            home: RecommendationsScreen(moodOverride: 'Sad'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Acoustic'), findsOneWidget);
      expect(find.text('Soft'), findsOneWidget);
      expect(find.text('Emotional'), findsOneWidget);

      await tester.tap(find.text('Acoustic'));
      await tester.pumpAndSettle();
      expect(api.recommendationCalls.last['mood'], 'Sad');
      expect(api.recommendationCalls.last['genre'], 'Acoustic');
      expect(find.text('Sad Acoustic Track'), findsOneWidget);

      playerProvider.dispose();
      libraryProvider.dispose();
      emotionProvider.dispose();
      musicProvider.dispose();
    });
  });
}

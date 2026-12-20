import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/network/api_client.dart';
import '../core/theme/app_theme.dart';
import '../features/auth/providers/auth_provider.dart';
import '../features/auth/services/auth_service.dart';
import '../features/emotion/providers/emotion_provider.dart';
import '../features/emotion/services/emotion_classifier_service.dart';
import '../features/emotion/services/emotion_service.dart';
import '../features/library/providers/library_provider.dart';
import '../features/library/services/library_service.dart';
import '../features/music/providers/music_provider.dart';
import '../features/music/providers/player_provider.dart';
import '../features/music/services/music_service.dart';
import 'router.dart';

/// Root Moodify application widget with MultiProvider and GoRouter.
class MoodifyApp extends StatefulWidget {
  const MoodifyApp({super.key});

  @override
  State<MoodifyApp> createState() => _MoodifyAppState();
}

class _MoodifyAppState extends State<MoodifyApp> {
  late final ApiClient _apiClient;
  late final AuthProvider _authProvider;
  late final EmotionProvider _emotionProvider;
  late final MusicProvider _musicProvider;
  late final PlayerProvider _playerProvider;
  late final LibraryProvider _libraryProvider;
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _apiClient = ApiClient();

    final authService = AuthService(_apiClient);
    final musicService = MusicService(_apiClient);
    final emotionService = EmotionService(_apiClient);
    final classifierService = EmotionClassifierService();
    final libraryService = LibraryService(_apiClient);

    _authProvider = AuthProvider(
      apiClient: _apiClient,
      authService: authService,
    );
    _emotionProvider = EmotionProvider(
      classifierService: classifierService,
      emotionService: emotionService,
    );
    _musicProvider = MusicProvider(musicService);
    _playerProvider = PlayerProvider(musicService, apiClient: _apiClient);
    _libraryProvider = LibraryProvider(libraryService);
    _playerProvider.onTrackStarted = (song) => _libraryProvider.recordPlayedSong(song);
    _playerProvider.onTrackCompleted = (song, dur, done) =>
        _libraryProvider.recordTrackCompletion(
          song,
          durationPlayed: dur,
          completed: done,
        );
    _libraryProvider.onPreferencesLoaded = (prefs) {
      _playerProvider.setAutoPlayNext(prefs.autoPlayNext);
    };
    _authProvider.onSessionCleared = () {
      _libraryProvider.clear();
      _musicProvider.clear();
      _emotionProvider.clear();
      unawaited(_playerProvider.clearQueue());
    };

    _router = createAppRouter(_authProvider);
  }

  @override
  void dispose() {
    _router.dispose();
    _authProvider.dispose();
    _emotionProvider.dispose();
    _musicProvider.dispose();
    _playerProvider.dispose();
    _libraryProvider.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<ApiClient>.value(value: _apiClient),
        ChangeNotifierProvider<AuthProvider>.value(value: _authProvider),
        ChangeNotifierProvider<EmotionProvider>.value(value: _emotionProvider),
        ChangeNotifierProvider<MusicProvider>.value(value: _musicProvider),
        ChangeNotifierProvider<PlayerProvider>.value(value: _playerProvider),
        ChangeNotifierProvider<LibraryProvider>.value(value: _libraryProvider),
      ],
      child: MaterialApp.router(
        title: 'Moodify',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.darkTheme,
        routerConfig: _router,
      ),
    );
  }
}

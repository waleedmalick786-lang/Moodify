import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player/youtube_player.dart' as yt;

import '../../../core/errors/app_exception.dart';
import '../../../core/network/api_client.dart';
import '../models/song_model.dart';
import '../services/music_service.dart';

enum RepeatOption { off, all, one }

enum PlaybackMode { idle, nativeAudio, youtubeEmbed, youtubeBlocked }

/// Synchronized audio & official embedded YouTube player + queue controller.
///
/// - Authorized audio (`Archive CC` streams or `/api/library/:id/stream` files)
///   plays natively through `just_audio` + `just_audio_background` lock-screen
///   notification controls.
/// - YouTube tracks play directly inside Moodify's Now Playing screen via the
///   official `youtube_player` plugin when embeddable.
class PlayerProvider extends ChangeNotifier {
  PlayerProvider(
    this._musicService, {
    this._apiClient,
    AudioPlayer? audioPlayer,
  }) : _player = audioPlayer ?? AudioPlayer() {
    _bindPlayerStreams();
  }

  static const Duration _youtubeInitTimeout = Duration(seconds: 20);
  static const Duration _nativeLoadTimeout = Duration(seconds: 20);

  final MusicService _musicService;
  final ApiClient? _apiClient;
  final AudioPlayer _player;

  final List<SongModel> _queue = [];
  int _currentIndex = -1;
  bool _isPlaying = false;
  bool _isLoadingTrack = false;
  bool _shuffleEnabled = false;
  bool _autoPlayNext = true;
  RepeatOption _repeatOption = RepeatOption.off;
  PlaybackMode _playbackMode = PlaybackMode.idle;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  String? _errorMessage;

  yt.YoutubePlayerController? _ytController;
  StreamSubscription<yt.YoutubePlayerValue>? _ytValueSub;
  StreamSubscription<yt.YoutubeVideoState>? _ytStateSub;
  Timer? _ytInitTimer;
  bool _expectingYtAutoPlay = false;
  bool _ytRetriedCuedPlay = false;
  bool _isYoutubeAutoplayBlocked = false;
  yt.PlayerState _youtubePlayerState = yt.PlayerState.unknown;
  bool _handledCurrentCompletion = false;
  String? _reportedPlayKey;
  bool _disposed = false;
  int _loadGeneration = 0;

  /// Fired once per track after real playback genuinely reaches playing state.
  Future<void> Function(SongModel song)? onTrackStarted;

  /// Fired when a track reaches natural completion (for duration/completion history).
  Future<void> Function(SongModel song, int durationPlayed, bool completed)?
      onTrackCompleted;

  final List<StreamSubscription<dynamic>> _subs = [];

  List<SongModel> get queue => List.unmodifiable(_queue);
  int get currentIndex => _currentIndex;
  SongModel? get currentSong =>
      (_currentIndex >= 0 && _currentIndex < _queue.length)
          ? _queue[_currentIndex]
          : null;
  bool get isPlaying => _isPlaying;
  bool get isLoadingTrack => _isLoadingTrack;
  bool get shuffleEnabled => _shuffleEnabled;
  bool get autoPlayNext => _autoPlayNext;
  RepeatOption get repeatOption => _repeatOption;
  PlaybackMode get playbackMode => _playbackMode;
  Duration get position => _position;
  Duration get duration => _duration;
  String? get errorMessage => _errorMessage;
  yt.YoutubePlayerController? get youtubeController => _ytController;
  bool get isYoutubeAutoplayBlocked => _isYoutubeAutoplayBlocked;
  yt.PlayerState get youtubePlayerState => _youtubePlayerState;

  bool get canFallbackToExternalYoutube {
    final s = currentSong;
    return s != null &&
        s.isYoutube &&
        s.videoUrl != null &&
        s.videoUrl!.isNotEmpty;
  }

  List<SongModel> get upcomingSongs {
    if (_currentIndex < 0 || _currentIndex + 1 >= _queue.length) {
      return const [];
    }
    return _queue.sublist(_currentIndex + 1);
  }

  void setAutoPlayNext(bool enabled) {
    if (_autoPlayNext != enabled) {
      _autoPlayNext = enabled;
      _safeNotify();
    }
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  void _handleNativeStreamError(Object error) {
    if (_disposed || _playbackMode != PlaybackMode.nativeAudio) return;
    _isPlaying = false;
    _isLoadingTrack = false;
    if (error is PlayerException) {
      _errorMessage = error.message ??
          'Audio stream failed (${error.code}). Please try another track.';
    } else if (error is PlayerInterruptedException) {
      _errorMessage = error.message ?? 'Audio loading was interrupted.';
    } else {
      _errorMessage =
          'Audio playback failed for "${currentSong?.title ?? 'track'}": $error';
    }
    _safeNotify();
  }

  void _bindPlayerStreams() {
    _subs.add(
      _player.playbackEventStream.listen(
        (_) {},
        onError: (Object error, StackTrace _) => _handleNativeStreamError(error),
      ),
    );
    _subs.add(
      _player.playingStream.listen(
        (playing) {
          if (_playbackMode != PlaybackMode.nativeAudio) return;
          _isPlaying = playing;
          if (playing) {
            _errorMessage = null;
            _reportPlaybackStartedIfNeeded();
          }
          _safeNotify();
        },
        onError: (Object error, StackTrace _) =>
            _handleNativeStreamError(error),
      ),
    );
    _subs.add(
      _player.positionStream.listen(
        (pos) {
          if (_playbackMode != PlaybackMode.nativeAudio) return;
          _position = pos;
          _safeNotify();
        },
        onError: (Object _, StackTrace _) {},
      ),
    );
    _subs.add(
      _player.durationStream.listen(
        (dur) {
          if (_playbackMode != PlaybackMode.nativeAudio) return;
          if (dur != null) {
            _duration = dur;
            _safeNotify();
          }
        },
        onError: (Object _, StackTrace _) {},
      ),
    );
    _subs.add(
      _player.processingStateStream.listen(
        (state) {
          if (_playbackMode != PlaybackMode.nativeAudio) return;
          if (state == ProcessingState.buffering ||
              state == ProcessingState.loading) {
            _isLoadingTrack = true;
            _safeNotify();
          } else if (state == ProcessingState.ready) {
            _isLoadingTrack = false;
            _safeNotify();
          } else if (state == ProcessingState.completed) {
            _isPlaying = false;
            _isLoadingTrack = false;
            _onTrackCompleted();
          }
        },
        onError: (Object error, StackTrace _) =>
            _handleNativeStreamError(error),
      ),
    );
  }

  /// Ensures a YouTube controller exists when [NowPlayingScreen] mounts without
  /// triggering creation or reloads during `build()`.
  void attachYoutubeView() {
    final song = currentSong;
    if (song == null || !song.isYoutube) return;
    if (!song.embeddable) {
      _playbackMode = PlaybackMode.youtubeBlocked;
      _isLoadingTrack = false;
      _errorMessage ??= song.embedRestrictionReason ??
          'Embedded playback is disabled by the owner for "${song.title}". Open in Official YouTube App below or skip to Next.';
      _safeNotify();
      return;
    }
    if (_playbackMode == PlaybackMode.youtubeBlocked) return;
    if (_ytController != null) return;
    final videoId = _extractVideoId(song);
    if (videoId == null) return;

    _playbackMode = PlaybackMode.youtubeEmbed;
    _isLoadingTrack = true;
    _isYoutubeAutoplayBlocked = false;
    _youtubePlayerState = yt.PlayerState.unknown;
    _createYoutubeController(videoId, autoPlay: true);
    _safeNotify();
  }

  /// Called when NowPlayingScreen unmounts; closes embedded WebView per YouTube lifecycle.
  void detachYoutubeView() {
    if (_playbackMode == PlaybackMode.youtubeEmbed) {
      _isPlaying = false;
      _isLoadingTrack = false;
      _isYoutubeAutoplayBlocked = false;
      _youtubePlayerState = yt.PlayerState.unknown;
    }
    _disposeYoutubeController();
    Future.microtask(_safeNotify);
  }

  /// Retries initializing the embedded YouTube player for the active YouTube song.
  Future<void> retryCurrentYoutubeEmbed() async {
    final song = currentSong;
    if (song == null || !song.isYoutube) return;
    _playbackMode = PlaybackMode.youtubeEmbed;
    await _loadAndPlayCurrent(forceEmbedAttempt: true);
  }

  void _startYoutubeInitWatchdog(yt.YoutubePlayerController ctrl, SongModel? song) {
    _ytInitTimer?.cancel();
    _ytInitTimer = Timer(_youtubeInitTimeout, () {
      if (_disposed ||
          ctrl != _ytController ||
          _playbackMode != PlaybackMode.youtubeEmbed) {
        return;
      }
      if (!ctrl.value.isReady &&
          ctrl.value.playerState == yt.PlayerState.unknown) {
        _isPlaying = false;
        _isLoadingTrack = false;
        _isYoutubeAutoplayBlocked = false;
        _playbackMode = PlaybackMode.youtubeBlocked;
        _errorMessage =
            'YouTube embedded player could not initialize for "${song?.title ?? 'this video'}". Tap Open in Official YouTube App below or try Next.';
        _disposeYoutubeController();
        _safeNotify();
      } else if (_isLoadingTrack) {
        // Iframe IS ready; browser autoplay policy is likely waiting for a direct user tap.
        _isLoadingTrack = false;
        if (ctrl.value.playerState != yt.PlayerState.playing) {
          _isYoutubeAutoplayBlocked = true;
        }
        _safeNotify();
      }
    });
  }

  void _handleYoutubeFailure(String message) {
    _ytInitTimer?.cancel();
    _isPlaying = false;
    _isLoadingTrack = false;
    _isYoutubeAutoplayBlocked = false;
    _playbackMode = PlaybackMode.youtubeBlocked;
    _errorMessage = message;
    _disposeYoutubeController();
    _safeNotify();
  }

  void _createYoutubeController(String videoId, {bool autoPlay = true}) {
    _disposeYoutubeController();
    _expectingYtAutoPlay = autoPlay;
    _ytRetriedCuedPlay = false;
    _isYoutubeAutoplayBlocked = false;
    _youtubePlayerState = yt.PlayerState.unknown;
    final songSnapshot = currentSong;

    late final yt.YoutubePlayerController ctrl;
    ctrl = yt.YoutubePlayerController.fromVideoId(
      videoId: videoId,
      autoPlay: autoPlay,
      onLoadError: (loadError) {
        if (_disposed || ctrl != _ytController) return;
        _handleYoutubeFailure(
          'YouTube player failed to load (${loadError.description}). Tap Open in Official YouTube App below or try Next.',
        );
      },
      params: const yt.YoutubePlayerParams(
        showControls: true,
        enableCaption: false,
        showFullscreenButton: true,
        // Use standard youtube.com embed host so music labels/official channels
        // do not fail extra youtube-nocookie.com restrictions in Android WebView.
        privacyEnhancedMode: false,
        appId: 'com.example.moodify',
        strictRelatedVideos: true,
        videoStateUpdateInterval: 500,
      ),
    );
    _ytController = ctrl;
    _startYoutubeInitWatchdog(ctrl, songSnapshot);

    _ytValueSub = ctrl.stream.listen((val) {
      if (_disposed ||
          ctrl != _ytController ||
          _playbackMode != PlaybackMode.youtubeEmbed) {
        return;
      }

      if (val.loadError != null) {
        _handleYoutubeFailure(
          'YouTube player failed to load (${val.loadError!.description}). Tap Open in Official YouTube App below or try Next.',
        );
        return;
      }

      if (val.hasError) {
        final err = val.error;
        final msg = switch (err) {
          yt.YoutubeError.notEmbeddable =>
            'The owner restricted embedded playback for "${currentSong?.title ?? 'this video'}". Tap Open in Official YouTube App below or skip to Next.',
          yt.YoutubeError.missingClientIdentity =>
            'YouTube embed client identity was rejected (error 153). Tap Open in Official YouTube App below or skip to Next.',
          yt.YoutubeError.videoNotFound =>
            'This YouTube video is private, removed, or unavailable. Skip to Next or open externally.',
          _ =>
            'YouTube player error (${err.code}). Tap Open in Official YouTube App below or try Next.',
        };
        _handleYoutubeFailure(msg);
        return;
      }

      _youtubePlayerState = val.playerState;

      if (val.metaData.duration > Duration.zero) {
        _duration = val.metaData.duration;
      }

      if (val.isAutoplayBlocked && val.playerState != yt.PlayerState.playing) {
        _ytInitTimer?.cancel();
        _isLoadingTrack = false;
        _isPlaying = false;
        _isYoutubeAutoplayBlocked = true;
        _safeNotify();
        return;
      }

      switch (val.playerState) {
        case yt.PlayerState.playing:
          _ytInitTimer?.cancel();
          _handledCurrentCompletion = false;
          _isLoadingTrack = false;
          _isPlaying = true;
          _isYoutubeAutoplayBlocked = false;
          _errorMessage = null;
          _reportPlaybackStartedIfNeeded();
          _safeNotify();
        case yt.PlayerState.buffering:
          _isLoadingTrack = true;
          _isYoutubeAutoplayBlocked = false;
          _safeNotify();
        case yt.PlayerState.paused:
          _ytInitTimer?.cancel();
          _isLoadingTrack = false;
          _isPlaying = false;
          _safeNotify();
        case yt.PlayerState.cued:
          if (val.isReady && _expectingYtAutoPlay && !_ytRetriedCuedPlay) {
            _ytRetriedCuedPlay = true;
            ctrl.playVideo();
            _safeNotify();
          } else if (val.isReady) {
            _ytInitTimer?.cancel();
            _isLoadingTrack = false;
            _isPlaying = false;
            _isYoutubeAutoplayBlocked = true;
            _safeNotify();
          }
        case yt.PlayerState.ended:
          _ytInitTimer?.cancel();
          _isLoadingTrack = false;
          _isPlaying = false;
          if (!_handledCurrentCompletion) {
            _handledCurrentCompletion = true;
            _onTrackCompleted();
          } else {
            _safeNotify();
          }
        case yt.PlayerState.unStarted:
        case yt.PlayerState.unknown:
          if (val.isReady && !_expectingYtAutoPlay) {
            _ytInitTimer?.cancel();
            _isLoadingTrack = false;
            _safeNotify();
          }
      }
    });

    _ytStateSub = ctrl.videoStateStream.listen((state) {
      if (_disposed ||
          ctrl != _ytController ||
          _playbackMode != PlaybackMode.youtubeEmbed ||
          !_isPlaying) {
        return;
      }
      if (_duration > Duration.zero && state.position <= _duration) {
        _position = state.position;
        _safeNotify();
      } else if (_duration == Duration.zero) {
        _position = state.position;
        _safeNotify();
      }
    });
  }

  void _disposeYoutubeController() {
    _ytInitTimer?.cancel();
    _ytInitTimer = null;
    unawaited(_ytValueSub?.cancel());
    _ytValueSub = null;
    unawaited(_ytStateSub?.cancel());
    _ytStateSub = null;
    final old = _ytController;
    _ytController = null;
    if (old != null) {
      try {
        old.close();
      } catch (_) {}
    }
  }

  String? _extractVideoId(SongModel song) {
    if (song.youtubeVideoId != null && song.youtubeVideoId!.trim().isNotEmpty) {
      return song.youtubeVideoId!.trim();
    }
    if (song.videoUrl != null && song.videoUrl!.isNotEmpty) {
      return yt.YoutubePlayerController.convertUrlToId(song.videoUrl!);
    }
    if (song.id.length == 11) return song.id;
    return null;
  }

  void _reportPlaybackStartedIfNeeded() {
    final song = currentSong;
    if (song == null) return;
    final key = '${song.id}::${song.youtubeVideoId ?? song.streamUrl ?? ''}';
    if (_reportedPlayKey == key) return;
    _reportedPlayKey = key;

    if (onTrackStarted != null) {
      unawaited(onTrackStarted!(song));
    } else if (song.isNativePlayable) {
      unawaited(_musicService.recordPlayHistory(song.id));
    }
  }

  Future<void> playSong(
    SongModel song, {
    List<SongModel>? queue,
    bool shuffle = false,
  }) async {
    if (queue != null && queue.isNotEmpty) {
      final list = List<SongModel>.of(queue);
      _shuffleEnabled = shuffle;
      if (shuffle) {
        final remaining = list.where((s) => s.id != song.id).toList()..shuffle();
        _queue
          ..clear()
          ..add(song)
          ..addAll(remaining);
        _currentIndex = 0;
      } else {
        _queue
          ..clear()
          ..addAll(list);
        final idx = _queue.indexWhere((s) => s.id == song.id);
        _currentIndex = idx >= 0 ? idx : 0;
      }
    } else {
      final existingIdx = _queue.indexWhere((s) => s.id == song.id);
      if (existingIdx >= 0) {
        _currentIndex = existingIdx;
      } else {
        _queue.add(song);
        _currentIndex = _queue.length - 1;
      }
    }
    await _loadAndPlayCurrent();
  }

  Future<void> playAt(int index) async {
    if (index < 0 || index >= _queue.length) return;
    _currentIndex = index;
    await _loadAndPlayCurrent();
  }

  Future<void> _loadAndPlayCurrent({bool forceEmbedAttempt = false}) async {
    final song = currentSong;
    if (song == null) return;
    final gen = ++_loadGeneration;

    _isLoadingTrack = true;
    _isPlaying = false;
    _isYoutubeAutoplayBlocked = false;
    _youtubePlayerState = yt.PlayerState.unknown;
    _handledCurrentCompletion = false;
    _reportedPlayKey = null;
    _errorMessage = null;
    _position = Duration.zero;
    _duration = song.duration;

    try {
      if (song.isYoutube) {
        if (_player.playing || _player.audioSource != null) {
          unawaited(_player.stop());
        }
        final videoId = _extractVideoId(song);
        if ((!song.embeddable && !forceEmbedAttempt) || videoId == null) {
          _disposeYoutubeController();
          _playbackMode = PlaybackMode.youtubeBlocked;
          _errorMessage = videoId == null
              ? 'Missing YouTube video identifier for "${song.title}".'
              : (song.embedRestrictionReason ??
                  'Embedded playback is disabled by the owner for "${song.title}". Tap Open in Official YouTube App below or skip to Next.');
          _isLoadingTrack = false;
          _safeNotify();
          return;
        }

        _playbackMode = PlaybackMode.youtubeEmbed;
        // Recreate controller cleanly on track transitions so previous track's
        // state, metadata duration, or error flags never bleed into next video.
        _createYoutubeController(videoId, autoPlay: true);
        _safeNotify();
        return;
      }

      // Native authorized audio playback via just_audio + just_audio_background
      _safeNotify();
      _disposeYoutubeController();
      _playbackMode = PlaybackMode.nativeAudio;

      var streamUrl = song.streamUrl;
      if (streamUrl == null || streamUrl.isEmpty) {
        streamUrl = await _musicService.resolveStreamUrl(song.id);
      }
      if (gen != _loadGeneration || _disposed) return;

      final headers = <String, String>{};
      if (streamUrl.startsWith('/') && _apiClient != null) {
        final base = await _apiClient.getBaseUrl();
        final origin = Uri.parse(base).origin;
        streamUrl = '$origin$streamUrl';
        final token = await _apiClient.getToken();
        if (token != null && token.isNotEmpty) {
          headers['Authorization'] = 'Bearer $token';
        }
      }
      if (gen != _loadGeneration || _disposed) return;

      final artUri =
          (song.artworkUrl != null && song.artworkUrl!.startsWith('http'))
              ? Uri.tryParse(song.artworkUrl!)
              : null;

      await _player
          .setAudioSource(
            AudioSource.uri(
              Uri.parse(streamUrl),
              headers: headers,
              tag: MediaItem(
                id: song.id,
                title: song.title,
                artist: song.artist,
                album: song.mood ?? 'Moodify',
                duration: song.duration > Duration.zero ? song.duration : null,
                artUri: artUri,
              ),
            ),
          )
          .timeout(
            _nativeLoadTimeout,
            onTimeout: () => throw TimeoutException(
              'Audio stream timed out while loading "${song.title}".',
            ),
          );

      // Guard against song switch while async setAudioSource was in flight.
      if (gen != _loadGeneration ||
          _disposed ||
          _playbackMode != PlaybackMode.nativeAudio) {
        return;
      }

      unawaited(
        _player.play().catchError((Object error) {
          if (gen == _loadGeneration && !_disposed) {
            _handleNativeStreamError(error);
          }
        }),
      );
    } on AppException catch (e) {
      if (gen != _loadGeneration || _disposed) return;
      _errorMessage = e.message;
      _isPlaying = false;
      _isLoadingTrack = false;
      _safeNotify();
    } on TimeoutException catch (e) {
      if (gen != _loadGeneration || _disposed) return;
      _errorMessage = e.message ?? 'Timed out loading "${song.title}".';
      _isPlaying = false;
      _isLoadingTrack = false;
      unawaited(_player.stop());
      _safeNotify();
    } on PlayerException catch (e) {
      if (gen != _loadGeneration || _disposed) return;
      _errorMessage =
          e.message ?? 'Unable to stream "${song.title}" (${e.code}).';
      _isPlaying = false;
      _isLoadingTrack = false;
      _safeNotify();
    } catch (e) {
      if (gen != _loadGeneration || _disposed) return;
      _errorMessage = 'Unable to play "${song.title}": $e';
      _isPlaying = false;
      _isLoadingTrack = false;
      _safeNotify();
    }
  }

  /// Explicit fallback ONLY when user taps "Open in YouTube" on restricted/non-embeddable items.
  Future<void> openCurrentInExternalYoutube() async {
    final url = currentSong?.videoUrl;
    if (url == null || url.isEmpty) return;
    final launched = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!launched) {
      _errorMessage = 'Could not launch external YouTube link.';
      _safeNotify();
    }
  }

  Future<void> togglePlayPause() async {
    final song = currentSong;
    if (song == null) return;

    if (song.isYoutube) {
      if (_playbackMode == PlaybackMode.youtubeBlocked) {
        await openCurrentInExternalYoutube();
        return;
      }
      if (_ytController != null) {
        if (_isPlaying) {
          _ytController!.pauseVideo();
        } else {
          _ytController!.playVideo();
        }
        return;
      }
      await _loadAndPlayCurrent();
      return;
    }

    if (_isPlaying) {
      await _player.pause();
    } else {
      if (_player.audioSource == null || _errorMessage != null) {
        await _loadAndPlayCurrent();
      } else {
        unawaited(
          _player.play().catchError((Object error) {
            if (!_disposed && _playbackMode == PlaybackMode.nativeAudio) {
              _handleNativeStreamError(error);
            }
          }),
        );
      }
    }
  }

  Future<void> seek(Duration target) async {
    if (_playbackMode == PlaybackMode.youtubeEmbed && _ytController != null) {
      _position = target;
      _safeNotify();
      _ytController!.seekTo(
        seconds: target.inMilliseconds / 1000.0,
        allowSeekAhead: true,
      );
      return;
    }
    if (_playbackMode == PlaybackMode.nativeAudio) {
      await _player.seek(target);
    }
  }

  Future<void> next() async {
    if (_queue.isEmpty) return;
    if (_shuffleEnabled && _queue.length > 1) {
      final rng = Random();
      var nextIdx = rng.nextInt(_queue.length);
      while (nextIdx == _currentIndex) {
        nextIdx = rng.nextInt(_queue.length);
      }
      _currentIndex = nextIdx;
    } else if (_currentIndex + 1 < _queue.length) {
      _currentIndex++;
    } else if (_repeatOption == RepeatOption.all) {
      _currentIndex = 0;
    } else {
      _isPlaying = false;
      if (_playbackMode == PlaybackMode.nativeAudio) {
        await _player.pause();
        await _player.seek(Duration.zero);
      } else if (_playbackMode == PlaybackMode.youtubeEmbed &&
          _ytController != null) {
        _ytController!.pauseVideo();
      }
      _safeNotify();
      return;
    }
    await _loadAndPlayCurrent();
  }

  Future<void> previous() async {
    if (_queue.isEmpty) return;
    if (_position.inSeconds > 3) {
      await seek(Duration.zero);
      return;
    }
    if (_currentIndex > 0) {
      _currentIndex--;
    } else if (_repeatOption == RepeatOption.all) {
      _currentIndex = _queue.length - 1;
    } else {
      await seek(Duration.zero);
      return;
    }
    await _loadAndPlayCurrent();
  }

  void toggleShuffle() {
    _shuffleEnabled = !_shuffleEnabled;
    notifyListeners();
  }

  void cycleRepeat() {
    switch (_repeatOption) {
      case RepeatOption.off:
        _repeatOption = RepeatOption.all;
      case RepeatOption.all:
        _repeatOption = RepeatOption.one;
      case RepeatOption.one:
        _repeatOption = RepeatOption.off;
    }
    notifyListeners();
  }

  void addToQueue(SongModel song) {
    if (!_queue.any((s) => s.id == song.id)) {
      _queue.add(song);
      if (_currentIndex == -1) {
        _currentIndex = 0;
      }
      notifyListeners();
    }
  }

  void removeFromQueue(int index) {
    if (index < 0 || index >= _queue.length) return;
    final wasCurrent = index == _currentIndex;
    _queue.removeAt(index);
    if (_queue.isEmpty) {
      _currentIndex = -1;
      _playbackMode = PlaybackMode.idle;
      _isPlaying = false;
      _isYoutubeAutoplayBlocked = false;
      unawaited(_player.stop());
      _disposeYoutubeController();
    } else if (wasCurrent) {
      _currentIndex = index.clamp(0, _queue.length - 1);
      unawaited(_loadAndPlayCurrent());
    } else if (index < _currentIndex) {
      _currentIndex--;
    }
    _safeNotify();
  }

  void reorderQueue(int oldIndex, int newIndex) {
    if (oldIndex < newIndex) newIndex -= 1;
    if (oldIndex < 0 ||
        oldIndex >= _queue.length ||
        newIndex < 0 ||
        newIndex >= _queue.length) {
      return;
    }
    final moved = _queue.removeAt(oldIndex);
    _queue.insert(newIndex, moved);
    if (_currentIndex == oldIndex) {
      _currentIndex = newIndex;
    } else if (oldIndex < _currentIndex && newIndex >= _currentIndex) {
      _currentIndex--;
    } else if (oldIndex > _currentIndex && newIndex <= _currentIndex) {
      _currentIndex++;
    }
    _safeNotify();
  }

  Future<void> clearQueue() async {
    _queue.clear();
    _currentIndex = -1;
    _position = Duration.zero;
    _duration = Duration.zero;
    _isPlaying = false;
    _isLoadingTrack = false;
    _isYoutubeAutoplayBlocked = false;
    _youtubePlayerState = yt.PlayerState.unknown;
    _playbackMode = PlaybackMode.idle;
    _errorMessage = null;
    await _player.stop();
    _disposeYoutubeController();
    _safeNotify();
  }

  void _onTrackCompleted() {
    final finished = currentSong;
    if (finished != null && onTrackCompleted != null) {
      final dur = _duration.inSeconds > 0
          ? _duration.inSeconds
          : (_position.inSeconds > 0
              ? _position.inSeconds
              : finished.durationSeconds);
      unawaited(onTrackCompleted!(finished, dur, true));
    }
    if (_repeatOption == RepeatOption.one) {
      if (_playbackMode == PlaybackMode.youtubeEmbed && _ytController != null) {
        _ytController!.seekTo(seconds: 0, allowSeekAhead: true);
        _ytController!.playVideo();
      } else {
        unawaited(_player.seek(Duration.zero).then((_) => _player.play()));
      }
    } else if (_autoPlayNext) {
      unawaited(next());
    } else {
      _isPlaying = false;
      _safeNotify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final sub in _subs) {
      sub.cancel();
    }
    _disposeYoutubeController();
    _player.dispose();
    super.dispose();
  }
}

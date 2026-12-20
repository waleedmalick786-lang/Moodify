import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:youtube_player/youtube_player.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/notification_permission_service.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/utils/duration_formatter.dart';
import '../../../core/widgets/artwork_image.dart';
import '../../../core/widgets/moodify_back_button.dart';
import '../../../core/widgets/moodify_background.dart';
import '../../../core/widgets/song_actions.dart';
import '../../library/providers/library_provider.dart';
import '../providers/player_provider.dart';

/// 08 Now Playing Screen — native just_audio player for authorized audio +
/// official YouTube IFrame embedded player inside the app for YouTube tracks.
class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({super.key});

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  PlayerProvider? _playerRef;
  double? _scrubMs;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final player = context.read<PlayerProvider>();
      player.attachYoutubeView();
      final song = player.currentSong;
      if (song != null && song.isNativePlayable) {
        NotificationPermissionService.promptOnceIfNeeded(context);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _playerRef ??= context.read<PlayerProvider>();
  }

  @override
  void dispose() {
    _playerRef?.detachYoutubeView();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final library = context.watch<LibraryProvider>();
    final song = player.currentSong;

    if (song == null) {
      return Scaffold(
        body: MoodifyBackground(
          child: SafeArea(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.music_off_rounded,
                    size: 56,
                    color: AppColors.mutedText,
                  ),
                  const SizedBox(height: 14),
                  Text('No track is currently playing',
                      style: AppTextStyles.titleMedium),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: () => context.pop(),
                    child: const Text(
                      'Go Back',
                      style: TextStyle(color: AppColors.orangeLight),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final isFav = library.isFavoriteSong(song);
    final isBlocked = player.playbackMode == PlaybackMode.youtubeBlocked;
    final ytController =
        (song.isYoutube && song.embeddable && !isBlocked)
            ? player.youtubeController
            : null;
    final totalMs =
        player.duration.inMilliseconds > 0 ? player.duration.inMilliseconds : 1;
    final currentPosMs = player.position.inMilliseconds.clamp(0, totalMs);
    final posMs = (_scrubMs != null ? _scrubMs!.round() : currentPosMs)
        .clamp(0, totalMs);
    final upcoming = player.upcomingSongs;

    return Scaffold(
      body: MoodifyBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
            child: Column(
              children: [
                // Top Bar
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    MoodifyBackButton(onPressed: () => context.pop()),
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Share',
                          onPressed: () => SongActions.shareSong(context, song),
                          icon: const Icon(
                            Icons.share_rounded,
                            color: AppColors.secondaryText,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Add to Playlist',
                          onPressed: () =>
                              SongActions.showAddToPlaylistSheet(context, song),
                          icon: const Icon(
                            Icons.playlist_add_rounded,
                            color: AppColors.secondaryText,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Material(
                          color: AppColors.inputFill.withValues(alpha: 0.8),
                          shape: const CircleBorder(
                            side: BorderSide(color: AppColors.inputBorder),
                          ),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => SongActions.toggleFavorite(context, song),
                            child: SizedBox(
                              width: 44,
                              height: 44,
                              child: Icon(
                                isFav
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                color: isFav
                                    ? AppColors.orangeLight
                                    : AppColors.primaryText,
                                size: 22,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                if (player.errorMessage != null)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.error.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.error.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          player.errorMessage!,
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.error,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        if (song.isYoutube)
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            children: [
                              if (player.canFallbackToExternalYoutube)
                                TextButton(
                                  onPressed: player.openCurrentInExternalYoutube,
                                  child: const Text(
                                    'Open in Official YouTube App',
                                    style: TextStyle(color: AppColors.orangeLight),
                                  ),
                                ),
                              if (song.embeddable)
                                TextButton(
                                  onPressed: player.retryCurrentYoutubeEmbed,
                                  child: const Text(
                                    'Retry Embed',
                                    style: TextStyle(
                                      color: AppColors.secondaryText,
                                    ),
                                  ),
                                ),
                              if (player.queue.length > 1)
                                TextButton(
                                  onPressed: player.next,
                                  child: const Text(
                                    'Skip to Next',
                                    style: TextStyle(
                                      color: AppColors.primaryText,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),

                const Spacer(),

                // Official Embedded YouTube Player (when YouTube track is embeddable)
                // OR Glowing Circular Cover Art (when native just_audio stream is playing)
                if (ytController != null && !isBlocked)
                  Container(
                    width: double.infinity,
                    constraints: const BoxConstraints(maxWidth: 380),
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: AppColors.orangeLight.withValues(alpha: 0.65),
                        width: 2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.orangeLight.withValues(alpha: 0.25),
                          blurRadius: 28,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: YoutubePlayer(
                      key: ValueKey(ytController),
                      controller: ytController,
                      // 4/3 guarantees height >= 234dp on 360dp phones (exceeding YouTube's >= 200px minimum).
                      aspectRatio: 4 / 3,
                      autoPlayWhenVisible: false,
                    ),
                  )
                else
                  Builder(
                    builder: (_) {
                      final artDiameter =
                          player.errorMessage != null ? 180.0 : 236.0;
                      return Container(
                        width: artDiameter,
                        height: artDiameter,
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              AppColors.orangeLight,
                              AppColors.purpleGlow,
                            ],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color:
                                  AppColors.orangeLight.withValues(alpha: 0.25),
                              blurRadius: 34,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: ClipOval(
                          child: ArtworkImage(
                            url: song.artworkUrl,
                            size: artDiameter - 10,
                            borderRadius: 120,
                          ),
                        ),
                      );
                    },
                  ),

                const SizedBox(height: 20),
                Text(
                  song.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.displayLarge.copyWith(fontSize: 25),
                ),
                const SizedBox(height: 4),
                Text(
                  song.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.subtitleText,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.inputFill,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.inputBorder),
                  ),
                  child: Text(
                    isBlocked
                        ? 'Embed Restricted • External Link Only'
                        : player.isYoutubeAutoplayBlocked && song.isYoutube
                            ? 'Tap Video Frame Above to Play'
                            : song.isYoutube
                                ? (player.isPlaying
                                    ? 'Playing via YouTube Official Player'
                                    : 'YouTube Official Player')
                                : 'In-App Audio • Background Play',
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.orangeLight,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Real Seek Slider + Timestamps (live for both Native Audio & Embedded YouTube)
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 5,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 7,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 14,
                    ),
                  ),
                  child: Slider(
                    min: 0,
                    max: totalMs.toDouble(),
                    value: posMs.toDouble(),
                    onChanged: (isBlocked || player.duration == Duration.zero)
                        ? null
                        : (value) {
                            setState(() => _scrubMs = value);
                          },
                    onChangeEnd: (isBlocked || player.duration == Duration.zero)
                        ? null
                        : (value) {
                            setState(() => _scrubMs = null);
                            player.seek(Duration(milliseconds: value.round()));
                          },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        formatDuration(Duration(milliseconds: posMs)),
                        style: AppTextStyles.bodySmall.copyWith(
                          color: const Color(0xFFA99AC8),
                        ),
                      ),
                      Text(
                        formatDuration(player.duration),
                        style: AppTextStyles.bodySmall.copyWith(
                          color: const Color(0xFFA99AC8),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Playback Controls
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    IconButton(
                      onPressed: player.toggleShuffle,
                      icon: Icon(
                        Icons.shuffle_rounded,
                        color: player.shuffleEnabled
                            ? AppColors.orangeLight
                            : AppColors.secondaryText,
                        size: 26,
                      ),
                    ),
                    IconButton(
                      onPressed: player.previous,
                      icon: const Icon(
                        Icons.skip_previous_rounded,
                        color: AppColors.primaryText,
                        size: 34,
                      ),
                    ),
                    GestureDetector(
                      onTap: player.togglePlayPause,
                      child: Container(
                        width: 78,
                        height: 78,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: AppColors.primaryButtonGradient,
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x80FF6600),
                              blurRadius: 22,
                              offset: Offset(0, 8),
                            ),
                          ],
                        ),
                        child: player.isLoadingTrack
                            ? const Center(
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                ),
                              )
                            : Icon(
                                player.isPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 40,
                              ),
                      ),
                    ),
                    IconButton(
                      onPressed: player.next,
                      icon: const Icon(
                        Icons.skip_next_rounded,
                        color: AppColors.primaryText,
                        size: 34,
                      ),
                    ),
                    IconButton(
                      onPressed: player.cycleRepeat,
                      icon: Icon(
                        player.repeatOption == RepeatOption.one
                            ? Icons.repeat_one_rounded
                            : Icons.repeat_rounded,
                        color: player.repeatOption != RepeatOption.off
                            ? AppColors.orangeLight
                            : AppColors.secondaryText,
                        size: 26,
                      ),
                    ),
                  ],
                ),

                const Spacer(),

                // Up Next Row -> opens Queue Screen
                Align(
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Up Next',
                        style: AppTextStyles.titleMedium.copyWith(fontSize: 15),
                      ),
                      GestureDetector(
                        onTap: () => context.push('/queue'),
                        child: Text(
                          'Open Queue (${player.queue.length})',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.orangeLight,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Material(
                  color: AppColors.inputFill,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: const BorderSide(color: AppColors.inputBorder),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => context.push('/queue'),
                    child: SizedBox(
                      height: 68,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: upcoming.isEmpty
                            ? Row(
                                children: [
                                  const Icon(
                                    Icons.queue_music_rounded,
                                    color: AppColors.mutedText,
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    'End of queue — tap to manage queue',
                                    style: AppTextStyles.bodyMedium,
                                  ),
                                ],
                              )
                            : Row(
                                children: [
                                  ArtworkImage(
                                    url: upcoming.first.artworkUrl,
                                    size: 48,
                                    borderRadius: 12,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          upcoming.first.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTextStyles.titleMedium,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          upcoming.first.artist,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTextStyles.bodySmall
                                              .copyWith(
                                            color: const Color(0xFFA99AC8),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(
                                    Icons.drag_indicator_rounded,
                                    color: AppColors.mutedText,
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/widgets/discovery_warning_banner.dart';
import '../../../core/widgets/mini_player_bar.dart';
import '../../../core/widgets/moodify_back_button.dart';
import '../../../core/widgets/moodify_background.dart';
import '../../../core/widgets/moodify_bottom_nav.dart';
import '../../../core/widgets/song_actions.dart';
import '../../../core/widgets/song_tile.dart';
import '../../emotion/models/emotion_result.dart';
import '../../emotion/providers/emotion_provider.dart';
import '../../library/providers/library_provider.dart';
import '../providers/music_provider.dart';
import '../providers/player_provider.dart';

/// 07 Mood Recommendations Screen — fetches & displays songs for the active mood.
class RecommendationsScreen extends StatefulWidget {
  const RecommendationsScreen({super.key, this.moodOverride});

  final String? moodOverride;

  @override
  State<RecommendationsScreen> createState() => _RecommendationsScreenState();
}

class _RecommendationsScreenState extends State<RecommendationsScreen> {
  String? _selectedGenre;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didUpdateWidget(covariant RecommendationsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.moodOverride != widget.moodOverride) {
      _selectedGenre = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }
  }

  Future<void> _load() async {
    final emotionResult = context.read<EmotionProvider>().currentResult;
    if (widget.moodOverride != null) {
      await context.read<MusicProvider>().loadRecommendationsForMood(
            widget.moodOverride!,
            genre: _selectedGenre,
          );
      return;
    }
    if (emotionResult != null) {
      await context.read<MusicProvider>().loadRecommendationsForEmotion(
            emotionResult,
            genre: _selectedGenre,
          );
      return;
    }
    await context.read<MusicProvider>().loadRecommendationsForMood(
          'Happy',
          genre: _selectedGenre,
        );
  }

  void _selectGenre(String? genre) {
    final next = (genre == _selectedGenre) ? null : genre;
    if (next == _selectedGenre) return;
    setState(() => _selectedGenre = next);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final emotionResult = context.watch<EmotionProvider>().currentResult;
    final moodName =
        widget.moodOverride ?? emotionResult?.effectiveMusicMood ?? 'Happy';
    final descriptor = MoodCatalog.forName(moodName);
    final music = context.watch<MusicProvider>();
    final player = context.read<PlayerProvider>();

    return Scaffold(
      body: MoodifyBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 14, 22, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        MoodifyBackButton(onPressed: () => context.pop()),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            '${descriptor.name} Vibes ${descriptor.emoji}',
                            style: AppTextStyles.headingLarge,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Text(
                          'Songs to match your mood',
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: AppColors.subtitleText,
                          ),
                        ),
                        const SizedBox(width: 10),
                        if (emotionResult != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.inputFill,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.inputBorder),
                            ),
                            child: Text(
                              (emotionResult.isAiPredicted &&
                                      widget.moodOverride == null)
                                  ? 'AI • ${emotionResult.descriptor.name}'
                                  : 'Manual',
                              style: AppTextStyles.bodySmall.copyWith(
                                color: AppColors.orangeLight,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        if (music.recommendationsOriginLabel != null) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              music.recommendationsOriginLabel!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.bodySmall.copyWith(
                                color: AppColors.secondaryText,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _GenreFilterButton(
                            label: 'All',
                            selected: _selectedGenre == null,
                            onTap: music.isLoadingRecommendations
                                ? null
                                : () {
                                    if (_selectedGenre != null) {
                                      _selectGenre(null);
                                    }
                                  },
                          ),
                          ...descriptor.genres.map(
                            (g) => Padding(
                              padding: const EdgeInsets.only(left: 8),
                              child: _GenreFilterButton(
                                label: g,
                                selected: _selectedGenre == g,
                                onTap: music.isLoadingRecommendations
                                    ? null
                                    : () => _selectGenre(g),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _buildList(music, player),
              ),
              const MiniPlayerBar(),
              const MoodifyBottomNav(currentIndex: 0),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildList(MusicProvider music, PlayerProvider player) {
    if (music.isLoadingRecommendations) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.orangeLight),
      );
    }
    if (music.recommendationsError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                color: AppColors.error,
                size: 44,
              ),
              const SizedBox(height: 12),
              Text(
                music.recommendationsError!,
                textAlign: TextAlign.center,
                style: AppTextStyles.bodyMedium,
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.orangeLight,
                  foregroundColor: Colors.white,
                ),
                onPressed: _load,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    if (music.recommendations.isEmpty) {
      return Center(
        child: Text(
          'No recommendations returned for this mood yet.',
          style: AppTextStyles.bodyMedium,
        ),
      );
    }
      return RefreshIndicator(
      color: AppColors.orangeLight,
      onRefresh: _load,
      child: Builder(
        builder: (context) {
          final library = context.watch<LibraryProvider>();
          final moodCat = widget.moodOverride ??
              context.read<EmotionProvider>().currentResult?.effectiveMusicMood ??
              'Happy';
          return ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
            itemCount: music.recommendations.length +
                (music.recommendationsWarning != null ? 1 : 0),
            itemBuilder: (_, index) {
              if (music.recommendationsWarning != null && index == 0) {
                return DiscoveryWarningBanner(
                  message: music.recommendationsWarning!,
                  onRetry: _load,
                );
              }
              final songIdx =
                  music.recommendationsWarning != null ? index - 1 : index;
              final song = music.recommendations[songIdx];
              final saved = library.isSavedSong(song);
              return SongTile(
            song: song,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  icon: const Icon(
                    Icons.more_vert_rounded,
                    color: AppColors.secondaryText,
                    size: 19,
                  ),
                  color: AppColors.elevatedSurface,
                  onSelected: (action) async {
                    if (action == 'playlist') {
                      SongActions.showAddToPlaylistSheet(context, song);
                    } else if (action == 'queue') {
                      player.addToQueue(song);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Added "${song.title}" to queue')),
                      );
                    } else if (action == 'share') {
                      SongActions.shareSong(context, song);
                    } else if (action == 'download') {
                      final messenger = ScaffoldMessenger.of(context);
                      final ok = await library.saveSongToLibrary(song, moodCat);
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? 'Saved "${song.title}" offline under $moodCat'
                                : (library.errorMessage ?? 'Failed to save song'),
                          ),
                        ),
                      );
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'playlist',
                      child: Row(
                        children: [
                          Icon(Icons.playlist_add_rounded,
                              color: AppColors.primaryText, size: 19),
                          SizedBox(width: 8),
                          Text('Add to Playlist'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'queue',
                      child: Row(
                        children: [
                          Icon(Icons.queue_music_rounded,
                              color: AppColors.primaryText, size: 19),
                          SizedBox(width: 8),
                          Text('Add to Queue'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'share',
                      child: Row(
                        children: [
                          Icon(Icons.share_rounded,
                              color: AppColors.orangeLight, size: 19),
                          SizedBox(width: 8),
                          Text('Share'),
                        ],
                      ),
                    ),
                    if (song.downloadAllowed)
                      PopupMenuItem(
                        value: 'download',
                        enabled: !saved,
                        child: Row(
                          children: [
                            Icon(
                              saved
                                  ? Icons.download_done_rounded
                                  : Icons.download_for_offline_outlined,
                              color: saved
                                  ? AppColors.success
                                  : AppColors.secondaryText,
                              size: 19,
                            ),
                            const SizedBox(width: 8),
                            Text(saved ? 'Saved Offline' : 'Save Audio Offline'),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 2),
                GestureDetector(
                  onTap: () {
                    player.playSong(song, queue: music.recommendations);
                    context.push('/now-playing');
                  },
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: AppColors.primaryButtonGradient,
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      color: AppColors.primaryText,
                      size: 20,
                    ),
                  ),
                ),
              ],
            ),
            onPlay: () {
              player.playSong(song, queue: music.recommendations);
              context.push('/now-playing');
            },
          );
        },
      );
    },
  ),
);
  }
}

class _GenreFilterButton extends StatelessWidget {
  const _GenreFilterButton({
    required this.label,
    required this.selected,
    this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            gradient: selected ? AppColors.primaryButtonGradient : null,
            color: selected ? null : AppColors.inputFill,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? AppColors.orangeLight : AppColors.inputBorder,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: AppColors.orangeLight.withValues(alpha: 0.28),
                      blurRadius: 10,
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: AppTextStyles.bodySmall.copyWith(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? Colors.white : AppColors.secondaryText,
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/widgets/artwork_image.dart';
import '../../../core/widgets/mini_player_bar.dart';
import '../../../core/widgets/moodify_background.dart';
import '../../../core/widgets/moodify_bottom_nav.dart';
import '../../../core/widgets/song_actions.dart';
import '../../../core/widgets/song_tile.dart';
import '../../music/providers/player_provider.dart';
import '../providers/library_provider.dart';

/// 10 Music Library Screen — displays Liked Songs, Playlists, and History.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  late int _selectedTab = widget.initialTab.clamp(0, 3); // 0 = Saved, 1 = Liked, 2 = Playlists, 3 = History
  static const List<String> _moodFilters = [
    'All',
    'Happy',
    'Sad',
    'Relaxed',
    'Energetic',
    'Romantic',
    'Chill',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<LibraryProvider>().loadAll();
    });
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final player = context.read<PlayerProvider>();

    return Scaffold(
      body: MoodifyBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 16, 22, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Your Library', style: AppTextStyles.headingLarge),
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Playlists',
                          onPressed: () => context.push('/playlists'),
                          icon: const Icon(
                            Icons.queue_music_rounded,
                            color: AppColors.secondaryText,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Create Playlist',
                          onPressed: () => context.push('/create-playlist'),
                          icon: const Icon(
                            Icons.add_circle_outline_rounded,
                            color: AppColors.orangeLight,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // Segmented tabs
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _TabChip(
                        label: 'Saved (${library.savedSongs.length})',
                        selected: _selectedTab == 0,
                        onTap: () => setState(() => _selectedTab = 0),
                      ),
                      const SizedBox(width: 8),
                      _TabChip(
                        label: 'Liked (${library.favorites.length})',
                        selected: _selectedTab == 1,
                        onTap: () => setState(() => _selectedTab = 1),
                      ),
                      const SizedBox(width: 8),
                      _TabChip(
                        label: 'Playlists (${library.playlists.length})',
                        selected: _selectedTab == 2,
                        onTap: () => setState(() => _selectedTab = 2),
                      ),
                      const SizedBox(width: 8),
                      _TabChip(
                        label: 'History (${library.history.length})',
                        selected: _selectedTab == 3,
                        onTap: () => setState(() => _selectedTab = 3),
                      ),
                    ],
                  ),
                ),
              ),
              if (_selectedTab == 0) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    scrollDirection: Axis.horizontal,
                    itemCount: _moodFilters.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, idx) {
                      final mood = _moodFilters[idx];
                      final selected = library.selectedMoodFilter == mood;
                      return ChoiceChip(
                        selected: selected,
                        selectedColor: AppColors.primaryPurple,
                        backgroundColor: AppColors.inputFill,
                        side: BorderSide(
                          color: selected
                              ? AppColors.purpleGlow
                              : AppColors.inputBorder,
                        ),
                        label: Text(
                          mood,
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.primaryText,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w400,
                          ),
                        ),
                        onSelected: (_) => library.loadSavedByMood(mood),
                      );
                    },
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Expanded(
                child: RefreshIndicator(
                  color: AppColors.orangeLight,
                  onRefresh: () => library.loadAll(),
                  child: _buildTabContent(library, player),
                ),
              ),
              const MiniPlayerBar(),
              const MoodifyBottomNav(currentIndex: 2),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTabContent(LibraryProvider library, PlayerProvider player) {
    if (library.isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.orangeLight),
      );
    }

    if (library.errorMessage != null &&
        library.favorites.isEmpty &&
        library.playlists.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            library.errorMessage!,
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyMedium.copyWith(color: AppColors.error),
          ),
        ],
      );
    }

    if (_selectedTab == 0) {
      if (library.savedSongs.isEmpty) {
        return ListView(
          padding: const EdgeInsets.all(32),
          children: [
            const Icon(Icons.library_music_outlined,
                size: 52, color: AppColors.mutedText),
            const SizedBox(height: 12),
            Text(
              'No saved songs for "${library.selectedMoodFilter}"',
              textAlign: TextAlign.center,
              style: AppTextStyles.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'Songs you play automatically appear here and can be filtered by mood.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodySmall,
            ),
          ],
        );
      }
      return ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
        itemCount: library.savedSongs.length,
        itemBuilder: (_, index) {
          final song = library.savedSongs[index];
          return SongTile(
            song: song,
            showHistoryMeta: true,
            trailing: PopupMenuButton<String>(
              icon: const Icon(
                Icons.more_vert_rounded,
                color: AppColors.secondaryText,
                size: 20,
              ),
              color: AppColors.elevatedSurface,
              onSelected: (action) async {
                if (action == 'play') {
                  player.playSong(song, queue: library.savedSongs);
                  context.push('/now-playing');
                } else if (action == 'playlist') {
                  SongActions.showAddToPlaylistSheet(context, song);
                } else if (action == 'share') {
                  SongActions.shareSong(context, song);
                } else if (action == 'remove') {
                  final messenger = ScaffoldMessenger.of(context);
                  final ok = await library.removeSongFromLibrary(song.id);
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        ok
                            ? 'Removed "${song.title}" from library'
                            : (library.errorMessage ?? 'Failed to remove song'),
                      ),
                    ),
                  );
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'play',
                  child: Row(
                    children: [
                      Icon(Icons.play_arrow_rounded,
                          color: AppColors.orangeLight, size: 20),
                      SizedBox(width: 8),
                      Text('Play'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'playlist',
                  child: Row(
                    children: [
                      Icon(Icons.playlist_add_rounded,
                          color: AppColors.primaryText, size: 20),
                      SizedBox(width: 8),
                      Text('Add to Playlist'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'share',
                  child: Row(
                    children: [
                      Icon(Icons.share_rounded,
                          color: AppColors.orangeLight, size: 20),
                      SizedBox(width: 8),
                      Text('Share'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'remove',
                  child: Row(
                    children: [
                      Icon(Icons.delete_outline_rounded,
                          color: AppColors.error, size: 20),
                      SizedBox(width: 8),
                      Text('Remove from Library'),
                    ],
                  ),
                ),
              ],
            ),
            onPlay: () {
              player.playSong(song, queue: library.savedSongs);
              context.push('/now-playing');
            },
          );
        },
      );
    }

    if (_selectedTab == 1) {
      if (library.favorites.isEmpty) {
        return ListView(
          padding: const EdgeInsets.all(32),
          children: [
            const Icon(Icons.favorite_border_rounded,
                size: 52, color: AppColors.mutedText),
            const SizedBox(height: 12),
            Text(
              'No liked songs yet',
              textAlign: TextAlign.center,
              style: AppTextStyles.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'Tap the heart icon on any track to save it here.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodySmall,
            ),
          ],
        );
      }
      return ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
        itemCount: library.favorites.length,
        itemBuilder: (_, index) {
          final song = library.favorites[index];
          return SongTile(
            song: song,
            onPlay: () {
              player.playSong(song, queue: library.favorites);
              context.push('/now-playing');
            },
          );
        },
      );
    }

    if (_selectedTab == 2) {
      if (library.playlists.isEmpty) {
        return ListView(
          padding: const EdgeInsets.all(32),
          children: [
            const Icon(Icons.library_music_outlined,
                size: 52, color: AppColors.mutedText),
            const SizedBox(height: 12),
            Text(
              'No playlists yet',
              textAlign: TextAlign.center,
              style: AppTextStyles.titleMedium,
            ),
            const SizedBox(height: 12),
            Center(
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.orangeLight,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => context.push('/create-playlist'),
                child: const Text('Create Playlist'),
              ),
            ),
          ],
        );
      }
      return ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
        itemCount: library.playlists.length,
        itemBuilder: (_, index) {
          final pl = library.playlists[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Material(
              color: AppColors.inputFill,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: AppColors.inputBorder),
              ),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                onTap: () => context.push('/playlists?id=${Uri.encodeComponent(pl.id)}'),
                leading: ArtworkImage(
                  url: pl.coverUrl,
                  size: 52,
                  borderRadius: 12,
                  fallbackIcon: Icons.queue_music_rounded,
                ),
                title: Text(pl.name, style: AppTextStyles.titleMedium),
                subtitle: Text(
                  '${pl.effectiveCount} songs',
                  style: AppTextStyles.bodySmall,
                ),
                trailing: const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.mutedText,
                ),
              ),
            ),
          );
        },
      );
    }

    // History tab
    if (library.history.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(32),
        children: [
          const Icon(Icons.history_rounded,
              size: 52, color: AppColors.mutedText),
          const SizedBox(height: 12),
          Text(
            'No listening history yet',
            textAlign: TextAlign.center,
            style: AppTextStyles.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            'Songs you play automatically appear here with play counts and mood tags.',
            textAlign: TextAlign.center,
            style: AppTextStyles.bodySmall,
          ),
        ],
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
      itemCount: library.history.length,
      itemBuilder: (_, index) {
        final song = library.history[index];
        return SongTile(
          song: song,
          showHistoryMeta: true,
          onPlay: () {
            player.playSong(song, queue: library.history);
            context.push('/now-playing');
          },
        );
      },
    );
  }
}

class _TabChip extends StatelessWidget {
  const _TabChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: selected ? AppColors.primaryButtonGradient : null,
          color: selected ? null : AppColors.inputFill,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppColors.orangeLight : AppColors.inputBorder,
          ),
        ),
        child: Text(
          label,
          style: AppTextStyles.bodySmall.copyWith(
            color: AppColors.primaryText,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

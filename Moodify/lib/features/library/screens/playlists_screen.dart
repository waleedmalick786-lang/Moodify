import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/widgets/artwork_image.dart';
import '../../../core/widgets/mini_player_bar.dart';
import '../../../core/widgets/moodify_back_button.dart';
import '../../../core/widgets/moodify_background.dart';
import '../../../core/widgets/song_actions.dart';
import '../../../core/widgets/song_tile.dart';
import '../../music/models/song_model.dart';
import '../../music/providers/player_provider.dart';
import '../models/playlist_model.dart';
import '../providers/library_provider.dart';

/// 11 Playlists Screen — view, open details, rename, play/shuffle, add/remove songs, delete.
class PlaylistsScreen extends StatefulWidget {
  const PlaylistsScreen({super.key, this.initialPlaylistId});

  final String? initialPlaylistId;

  @override
  State<PlaylistsScreen> createState() => _PlaylistsScreenState();
}

class _PlaylistsScreenState extends State<PlaylistsScreen> {
  bool _openedInitial = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final library = context.read<LibraryProvider>();
      await library.loadAll();
      if (!mounted || _openedInitial) return;
      final initId = widget.initialPlaylistId;
      if (initId != null && initId.isNotEmpty) {
        _openedInitial = true;
        final match = library.playlists.where((p) => p.id == initId);
        if (match.isNotEmpty) {
          await _openPlaylistDetail(match.first);
        }
      }
    });
  }

  Future<void> _openPlaylistDetail(PlaylistModel playlist) async {
    final library = context.read<LibraryProvider>();
    var detail = await library.fetchPlaylistDetail(playlist.id) ?? playlist;
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.backgroundSecondary,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final player = context.read<PlayerProvider>();
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) {
            Future<void> reloadDetail() async {
              final fresh = await library.fetchPlaylistDetail(detail.id);
              if (fresh != null && sheetCtx.mounted) {
                setSheetState(() => detail = fresh);
              }
            }

            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.72,
              maxChildSize: 0.92,
              builder: (_, scrollCtrl) => Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        ArtworkImage(
                          url: detail.coverUrl,
                          size: 58,
                          borderRadius: 14,
                          fallbackIcon: Icons.queue_music_rounded,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                detail.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.headingMedium,
                              ),
                              if (detail.description != null &&
                                  detail.description!.trim().isNotEmpty)
                                Text(
                                  detail.description!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.bodySmall,
                                ),
                              Text(
                                '${detail.songs.length} songs',
                                style: AppTextStyles.bodySmall.copyWith(
                                  color: AppColors.orangeLight,
                                ),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuButton<String>(
                          icon: const Icon(
                            Icons.more_vert_rounded,
                            color: AppColors.secondaryText,
                          ),
                          color: AppColors.elevatedSurface,
                        onSelected: (action) async {
                            if (action == 'rename') {
                              final updated = await _showRenameDialog(detail);
                              if (updated != null) {
                                if (sheetCtx.mounted) {
                                  setSheetState(() => detail = updated);
                                }
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Playlist renamed to "${updated.name}"',
                                      ),
                                      backgroundColor: AppColors.success,
                                    ),
                                  );
                                }
                              }
                            } else if (action == 'add') {
                              await _showAddTracksToPlaylistSheet(
                                detail,
                                reloadDetail,
                              );
                            } else if (action == 'share') {
                              await SongActions.sharePlaylist(context, detail);
                            } else if (action == 'delete') {
                              Navigator.pop(ctx);
                              await _confirmDelete(detail);
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'add',
                              child: Row(
                                children: [
                                  Icon(Icons.add_circle_outline_rounded,
                                      color: AppColors.orangeLight, size: 19),
                                  SizedBox(width: 8),
                                  Text('Add Songs'),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'rename',
                              child: Row(
                                children: [
                                  Icon(Icons.edit_outlined,
                                      color: AppColors.primaryText, size: 19),
                                  SizedBox(width: 8),
                                  Text('Rename Playlist'),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'share',
                              child: Row(
                                children: [
                                  Icon(Icons.share_rounded,
                                      color: AppColors.primaryText, size: 19),
                                  SizedBox(width: 8),
                                  Text('Share Playlist'),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Row(
                                children: [
                                  Icon(Icons.delete_outline_rounded,
                                      color: AppColors.error, size: 19),
                                  SizedBox(width: 8),
                                  Text('Delete Playlist'),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.orangeLight,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: detail.songs.isEmpty
                                ? null
                                : () {
                                    Navigator.pop(ctx);
                                    player.playSong(
                                      detail.songs.first,
                                      queue: detail.songs,
                                      shuffle: false,
                                    );
                                    context.push('/now-playing');
                                  },
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: const Text('Play All'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primaryText,
                              side: const BorderSide(
                                color: AppColors.primaryPurple,
                              ),
                            ),
                            onPressed: detail.songs.isEmpty
                                ? null
                                : () {
                                    Navigator.pop(ctx);
                                    final shuffled =
                                        List<SongModel>.of(detail.songs)
                                          ..shuffle();
                                    player.playSong(
                                      shuffled.first,
                                      queue: shuffled,
                                      shuffle: true,
                                    );
                                    context.push('/now-playing');
                                  },
                            icon: const Icon(Icons.shuffle_rounded),
                            label: const Text('Shuffle'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: detail.songs.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.music_note_rounded,
                                    size: 46,
                                    color: AppColors.mutedText,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'No songs in this playlist yet.',
                                    style: AppTextStyles.bodyMedium,
                                  ),
                                  const SizedBox(height: 12),
                                  OutlinedButton.icon(
                                    onPressed: () =>
                                        _showAddTracksToPlaylistSheet(
                                      detail,
                                      reloadDetail,
                                    ),
                                    icon: const Icon(Icons.add_rounded),
                                    label: const Text('Add Songs'),
                                  ),
                                ],
                              ),
                            )
                          : ListView.builder(
                              controller: scrollCtrl,
                              itemCount: detail.songs.length,
                              itemBuilder: (_, idx) {
                                final song = detail.songs[idx];
                                return SongTile(
                                  song: song,
                                  onPlay: () {
                                    Navigator.pop(ctx);
                                    player.playSong(
                                      song,
                                      queue: detail.songs,
                                      shuffle: false,
                                    );
                                    context.push('/now-playing');
                                  },
                                  trailing: IconButton(
                                    tooltip: 'Remove from Playlist',
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      color: AppColors.mutedText,
                                    ),
                                    onPressed: () async {
                                      final messenger =
                                          ScaffoldMessenger.of(context);
                                      final ok =
                                          await library.removeSongFromPlaylist(
                                        detail.id,
                                        song.id,
                                      );
                                      if (ok) {
                                        await reloadDetail();
                                      }
                                      messenger.showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            ok
                                                ? 'Removed "${song.title}"'
                                                : (library.errorMessage ??
                                                    'Failed to remove song'),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<PlaylistModel?> _showRenameDialog(PlaylistModel playlist) {
    return showDialog<PlaylistModel>(
      context: context,
      builder: (_) => _EditPlaylistDialog(playlist: playlist),
    );
  }

  Future<void> _showAddTracksToPlaylistSheet(
    PlaylistModel detail,
    Future<void> Function() onAdded,
  ) async {
    final library = context.read<LibraryProvider>();
    // Combine Saved Library + Favorites deduplicated for easy in-app adding
    final candidates = <SongModel>[];
    final seenIds = <String>{};
    for (final s in [...library.savedSongs, ...library.favorites]) {
      final key = s.youtubeVideoId ?? s.streamUrl ?? s.id;
      if (seenIds.add(key)) {
        candidates.add(s);
      }
    }

    final addedKeys = <String>{};
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.backgroundSecondary,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (innerCtx, setInnerState) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          maxChildSize: 0.85,
          builder: (_, scrollCtrl) => Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Add Songs to Playlist', style: AppTextStyles.headingMedium),
                    TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        context.push('/search');
                      },
                      child: const Text(
                        'Search Online',
                        style: TextStyle(color: AppColors.orangeLight),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: candidates.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Play or like songs first, or search online to add tracks.',
                                textAlign: TextAlign.center,
                                style: AppTextStyles.bodyMedium,
                              ),
                              const SizedBox(height: 12),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.orangeLight,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  context.push('/search');
                                },
                                child: const Text('Go to Search'),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          controller: scrollCtrl,
                          itemCount: candidates.length,
                          itemBuilder: (_, idx) {
                            final song = candidates[idx];
                            final songKey =
                                song.youtubeVideoId ?? song.streamUrl ?? song.id;
                            final alreadyAdded = addedKeys.contains(songKey) ||
                                detail.songs.any(
                                  (existing) =>
                                      existing.id == song.id ||
                                      (song.youtubeVideoId != null &&
                                          existing.youtubeVideoId ==
                                              song.youtubeVideoId),
                                );
                            return SongTile(
                              song: song,
                              showFavorite: false,
                              onPlay: () {
                                context
                                    .read<PlayerProvider>()
                                    .playSong(song, queue: candidates);
                                context.push('/now-playing');
                              },
                              trailing: IconButton(
                                icon: Icon(
                                  alreadyAdded
                                      ? Icons.check_circle_rounded
                                      : Icons.add_circle_outline_rounded,
                                  color: alreadyAdded
                                      ? AppColors.success
                                      : AppColors.orangeLight,
                                ),
                                onPressed: alreadyAdded
                                    ? null
                                    : () async {
                                        final messenger =
                                            ScaffoldMessenger.of(context);
                                        final ok = await library.addSongToPlaylist(
                                          detail.id,
                                          song,
                                        );
                                        if (ok) {
                                          if (innerCtx.mounted) {
                                            setInnerState(
                                                () => addedKeys.add(songKey));
                                          }
                                          await onAdded();
                                        }
                                        messenger.showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              ok
                                                  ? 'Added "${song.title}"'
                                                  : (library.errorMessage ??
                                                      'Could not add song'),
                                            ),
                                          ),
                                        );
                                      },
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(PlaylistModel playlist) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardBackground,
        title: Text('Delete Playlist?', style: AppTextStyles.titleMedium),
        content: Text(
          'Remove "${playlist.name}" permanently?',
          style: AppTextStyles.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Delete',
              style: TextStyle(color: AppColors.error),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await context.read<LibraryProvider>().deletePlaylist(playlist.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();

    return Scaffold(
      body: MoodifyBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 14, 22, 12),
                child: Row(
                  children: [
                    MoodifyBackButton(onPressed: () => context.pop()),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        'Your Playlists',
                        style: AppTextStyles.headingMedium,
                      ),
                    ),
                    IconButton(
                      onPressed: () => context.push('/create-playlist'),
                      icon: const Icon(
                        Icons.add_circle_rounded,
                        color: AppColors.orangeLight,
                        size: 28,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: library.isLoading
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: AppColors.orangeLight,
                        ),
                      )
                    : library.playlists.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.queue_music_rounded,
                                  size: 56,
                                  color: AppColors.mutedText,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'No playlists created yet',
                                  style: AppTextStyles.titleMedium,
                                ),
                                const SizedBox(height: 14),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.orangeLight,
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: () =>
                                      context.push('/create-playlist'),
                                  child: const Text('Create Playlist'),
                                ),
                              ],
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 8,
                            ),
                            itemCount: library.playlists.length,
                            itemBuilder: (_, index) {
                              final pl = library.playlists[index];
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Material(
                                  color: AppColors.inputFill,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                    side: const BorderSide(
                                      color: AppColors.inputBorder,
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: ListTile(
                                    onTap: () => _openPlaylistDetail(pl),
                                    leading: ArtworkImage(
                                      url: pl.coverUrl,
                                      size: 54,
                                      borderRadius: 12,
                                      fallbackIcon: Icons.queue_music_rounded,
                                    ),
                                    title: Text(
                                      pl.name,
                                      style: AppTextStyles.titleMedium,
                                    ),
                                    subtitle: Text(
                                      '${pl.effectiveCount} songs',
                                      style: AppTextStyles.bodySmall,
                                    ),
                                    trailing: IconButton(
                                      onPressed: () => _confirmDelete(pl),
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        color: AppColors.mutedText,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
              ),
              const MiniPlayerBar(),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditPlaylistDialog extends StatefulWidget {
  const _EditPlaylistDialog({required this.playlist});

  final PlaylistModel playlist;

  @override
  State<_EditPlaylistDialog> createState() => _EditPlaylistDialogState();
}

class _EditPlaylistDialogState extends State<_EditPlaylistDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.playlist.name);
    _descCtrl = TextEditingController(text: widget.playlist.description ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final nextName = _nameCtrl.text.trim();
    if (nextName.isEmpty) {
      setState(() => _error = 'Playlist name cannot be empty.');
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    final library = context.read<LibraryProvider>();
    final updated = await library.renamePlaylist(
      widget.playlist.id,
      name: nextName,
      description: _descCtrl.text,
    );

    if (!mounted) return;
    if (updated != null) {
      FocusScope.of(context).unfocus();
      Navigator.of(context).pop(updated);
    } else {
      setState(() {
        _isSaving = false;
        _error = library.errorMessage ?? 'Could not rename playlist.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.cardBackground,
      title: Text('Edit Playlist', style: AppTextStyles.titleMedium),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _nameCtrl,
            enabled: !_isSaving,
            style: AppTextStyles.titleMedium,
            decoration: const InputDecoration(
              labelText: 'Playlist Name',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _descCtrl,
            enabled: !_isSaving,
            style: AppTextStyles.bodyMedium,
            decoration: const InputDecoration(
              labelText: 'Description (optional)',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.error),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.orangeLight,
            foregroundColor: Colors.white,
          ),
          onPressed: _isSaving ? null : _save,
          child: _isSaving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Save'),
        ),
      ],
    );
  }
}

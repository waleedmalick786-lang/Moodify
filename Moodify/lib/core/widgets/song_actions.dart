import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../features/library/models/playlist_model.dart';
import '../../features/library/providers/library_provider.dart';
import '../../features/music/models/song_model.dart';
import '../constants/app_colors.dart';
import '../theme/text_styles.dart';

/// Shared UI helpers for favourite toggling, playlists, and native sharing.
class SongActions {
  SongActions._();

  static Future<void> toggleFavorite(
    BuildContext context,
    SongModel song,
  ) async {
    final library = context.read<LibraryProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final ok = await library.toggleFavorite(song);
    if (!ok) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            library.errorMessage ?? 'Failed to update favourite status.',
          ),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  static Future<void> shareSong(BuildContext context, SongModel song) async {
    final publicLink = song.shareUrl;
    if (publicLink == null || publicLink.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No public share link is available for this private audio track.',
          ),
        ),
      );
      return;
    }

    final buffer = StringBuffer()
      ..writeln('Listen to "${song.title}" by ${song.artist} on Moodify')
      ..write(publicLink);

    await SharePlus.instance.share(
      ShareParams(
        text: buffer.toString(),
        subject: '${song.title} - ${song.artist}',
      ),
    );
  }

  static Future<void> sharePlaylist(
    BuildContext context,
    PlaylistModel playlist,
  ) async {
    final buffer = StringBuffer('Moodify Playlist: ${playlist.name}');
    if (playlist.description != null && playlist.description!.trim().isNotEmpty) {
      buffer.write('\n${playlist.description!.trim()}');
    }
    if (playlist.songs.isEmpty) {
      buffer.write('\n(${playlist.effectiveCount} songs)');
    } else {
      buffer.write('\n');
      for (var i = 0; i < playlist.songs.length; i++) {
        final s = playlist.songs[i];
        buffer.write('\n${i + 1}. ${s.title} - ${s.artist}');
        final link = s.shareUrl;
        if (link != null && link.isNotEmpty) {
          buffer.write('\n   $link');
        }
      }
    }

    await SharePlus.instance.share(
      ShareParams(
        text: buffer.toString(),
        subject: 'Moodify Playlist: ${playlist.name}',
      ),
    );
  }

  static void showAddToPlaylistSheet(BuildContext context, SongModel song) {
    final library = context.read<LibraryProvider>();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.backgroundSecondary,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Add to Playlist', style: AppTextStyles.headingMedium),
            const SizedBox(height: 6),
            Text(
              song.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.orangeLight),
            ),
            const SizedBox(height: 12),
            if (library.playlists.isEmpty)
              ListTile(
                leading: const Icon(
                  Icons.add_circle_outline_rounded,
                  color: AppColors.orangeLight,
                ),
                title: Text(
                  'Create a new playlist',
                  style: AppTextStyles.titleMedium,
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  context.push('/create-playlist');
                },
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    ...library.playlists.map(
                      (pl) => ListTile(
                        leading: const Icon(
                          Icons.queue_music_rounded,
                          color: AppColors.orangeLight,
                        ),
                        title: Text(pl.name, style: AppTextStyles.titleMedium),
                        subtitle: Text(
                          '${pl.effectiveCount} songs',
                          style: AppTextStyles.bodySmall,
                        ),
                        onTap: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          Navigator.pop(ctx);
                          final ok = await library.addSongToPlaylist(pl.id, song);
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                ok
                                    ? 'Added "${song.title}" to "${pl.name}"'
                                    : (library.errorMessage ??
                                        'Failed to add song'),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    ListTile(
                      leading: const Icon(
                        Icons.add_circle_outline_rounded,
                        color: AppColors.secondaryText,
                      ),
                      title: Text(
                        'Create another playlist',
                        style: AppTextStyles.bodyMedium,
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        context.push('/create-playlist');
                      },
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

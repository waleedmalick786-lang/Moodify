import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../features/library/providers/library_provider.dart';
import '../../features/music/models/song_model.dart';
import '../../features/music/providers/player_provider.dart';
import '../constants/app_colors.dart';
import '../theme/text_styles.dart';
import 'artwork_image.dart';
import 'song_actions.dart';

/// Reusable song row with artwork, title, artist, favourite toggle, and orange play button.
class SongTile extends StatelessWidget {
  const SongTile({
    super.key,
    required this.song,
    required this.onPlay,
    this.showFavorite = true,
    this.showMoreActions = true,
    this.showHistoryMeta = false,
    this.trailing,
    this.compact = false,
  });

  final SongModel song;
  final VoidCallback onPlay;
  final bool showFavorite;
  final bool showMoreActions;
  final bool showHistoryMeta;
  final Widget? trailing;
  final bool compact;

  String _subtitleText() {
    final base = '${song.artist} • ${song.isNativePlayable ? 'Audio' : 'YouTube'}';
    if (!showHistoryMeta) return base;
    final parts = <String>[base];
    if (song.mood != null &&
        song.mood!.isNotEmpty &&
        song.mood != 'General') {
      parts.add(song.mood!);
    }
    if (song.playCount > 1) {
      parts.add('${song.playCount} plays');
    }
    if (song.playedAt != null) {
      final diff = DateTime.now().difference(song.playedAt!);
      if (diff.inMinutes < 1) {
        parts.add('Just now');
      } else if (diff.inHours < 1) {
        parts.add('${diff.inMinutes}m ago');
      } else if (diff.inDays < 1) {
        parts.add('${diff.inHours}h ago');
      } else {
        parts.add('${diff.inDays}d ago');
      }
    }
    return parts.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final library = context.watch<LibraryProvider>();
    final isCurrent = player.currentSong?.id == song.id;
    final isFav = library.isFavoriteSong(song);

    return Container(
      margin: EdgeInsets.only(bottom: compact ? 8 : 12),
      decoration: BoxDecoration(
        color: isCurrent
            ? AppColors.elevatedSurface
            : AppColors.inputFill.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
        border: isCurrent
            ? Border.all(color: AppColors.orangeLight.withValues(alpha: 0.45))
            : null,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onPlay,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 10,
            vertical: compact ? 6 : 8,
          ),
          child: Row(
            children: [
              ArtworkImage(
                url: song.artworkUrl,
                size: compact ? 52 : 60,
                borderRadius: 12,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.titleMedium.copyWith(
                        color: isCurrent
                            ? AppColors.orangeLight
                            : AppColors.primaryText,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _subtitleText(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodySmall.copyWith(
                        color: const Color(0xFFA99AC8),
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              if (showFavorite)
                IconButton(
                  constraints: const BoxConstraints(
                    minWidth: 34,
                    minHeight: 34,
                  ),
                  padding: const EdgeInsets.all(4),
                  onPressed: () => SongActions.toggleFavorite(context, song),
                  icon: Icon(
                    isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                    color: isFav ? AppColors.orangeLight : AppColors.mutedText,
                    size: 20,
                  ),
                ),
              if (trailing != null)
                trailing!
              else ...[
                if (showMoreActions)
                  PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    icon: const Icon(
                      Icons.more_vert_rounded,
                      color: AppColors.secondaryText,
                      size: 19,
                    ),
                    color: AppColors.elevatedSurface,
                    onSelected: (value) {
                      if (value == 'playlist') {
                        SongActions.showAddToPlaylistSheet(context, song);
                      } else if (value == 'share') {
                        SongActions.shareSong(context, song);
                      } else if (value == 'queue') {
                        player.addToQueue(song);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Added "${song.title}" to queue'),
                          ),
                        );
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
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
                      PopupMenuItem(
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
                      PopupMenuItem(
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
                    ],
                  ),
                const SizedBox(width: 2),
                GestureDetector(
                  onTap: isCurrent && !song.isYoutube
                      ? () => player.togglePlayPause()
                      : onPlay,
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: AppColors.primaryButtonGradient,
                    ),
                    child: Icon(
                      isCurrent && player.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: AppColors.primaryText,
                      size: 20,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

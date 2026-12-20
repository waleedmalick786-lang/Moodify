import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/widgets/artwork_image.dart';
import '../../../core/widgets/moodify_back_button.dart';
import '../../../core/widgets/moodify_background.dart';
import '../providers/player_provider.dart';

/// 09 Music Queue Screen — matches Figma "Up Next" layout with Clear & Add to Queue.
class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final queue = player.queue;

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
                        'Up Next',
                        style: AppTextStyles.displayLarge.copyWith(fontSize: 30),
                      ),
                    ),
                    if (queue.isNotEmpty)
                      TextButton(
                        onPressed: () => player.clearQueue(),
                        child: Text(
                          'Clear',
                          style: AppTextStyles.labelBold.copyWith(
                            color: AppColors.orangeLight,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: queue.isEmpty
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
                              'Your queue is empty',
                              style: AppTextStyles.titleMedium,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Tap "+ Add to Queue" below to find tracks.',
                              style: AppTextStyles.bodySmall,
                            ),
                          ],
                        ),
                      )
                    : ReorderableListView.builder(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 8,
                        ),
                        itemCount: queue.length,
                        onReorderItem: (oldIndex, newIndex) {
                          final adjustedNew =
                              oldIndex < newIndex ? newIndex + 1 : newIndex;
                          player.reorderQueue(oldIndex, adjustedNew);
                        },
                        itemBuilder: (_, index) {
                          final song = queue[index];
                          final isCurrent = index == player.currentIndex;
                          return Padding(
                            key: ValueKey('${song.id}_$index'),
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Material(
                              color: isCurrent
                                  ? AppColors.inputFill.withValues(alpha: 0.7)
                                  : Colors.transparent,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: isCurrent
                                    ? BorderSide(
                                        color: AppColors.orangeLight
                                            .withValues(alpha: 0.45),
                                      )
                                    : BorderSide.none,
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 4,
                                ),
                                child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              onTap: () => player.playAt(index),
                              leading: ArtworkImage(
                                url: song.artworkUrl,
                                size: 60,
                                borderRadius: 14,
                              ),
                              title: Text(
                                song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.titleMedium.copyWith(
                                  fontSize: 17,
                                  color: isCurrent
                                      ? AppColors.orangeLight
                                      : AppColors.primaryText,
                                ),
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  song.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.bodySmall.copyWith(
                                    color: const Color(0xFFA99AC8),
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    onPressed: () =>
                                        player.removeFromQueue(index),
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      color: AppColors.mutedText,
                                      size: 18,
                                    ),
                                  ),
                                  ReorderableDragStartListener(
                                    index: index,
                                    child: const Icon(
                                      Icons.drag_indicator_rounded,
                                      color: AppColors.secondaryText,
                                      size: 24,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                        },
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 8, 22, 20),
                child: Material(
                  color: const Color(0xFF1F1638),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: const BorderSide(color: AppColors.inputBorder),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => context.push('/search'),
                    child: SizedBox(
                      height: 58,
                      width: double.infinity,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.add_rounded,
                            color: Color(0xFFE6DDF8),
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Add to Queue',
                            style: AppTextStyles.titleMedium.copyWith(
                              color: const Color(0xFFE6DDF8),
                              fontWeight: FontWeight.w500,
                            ),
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
    );
  }
}

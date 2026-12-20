import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/widgets/moodify_back_button.dart';
import '../../../core/widgets/moodify_background.dart';
import '../../../core/widgets/moodify_button.dart';
import '../models/emotion_result.dart';
import '../providers/emotion_provider.dart';

/// 06 Emotion Result Screen — displays predicted/selected mood, confidence,
/// source badge (AI vs Manual), retry, and manual mood correction.
class EmotionResultScreen extends StatelessWidget {
  const EmotionResultScreen({super.key});

  void _showManualMoodCorrection(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.backgroundSecondary,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Select Your Actual Mood', style: AppTextStyles.headingMedium),
            const SizedBox(height: 6),
            Text(
              'Manual selection is kept separate from AI facial detection.',
              style: AppTextStyles.bodySmall,
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: MoodCatalog.manualMoods.map((mood) {
                return ActionChip(
                  backgroundColor: AppColors.inputFill,
                  side: const BorderSide(color: AppColors.inputBorder),
                  avatar: Text(mood.emoji),
                  label: Text(mood.name, style: AppTextStyles.labelBold),
                  onPressed: () {
                    Navigator.pop(ctx);
                    context.read<EmotionProvider>().selectManualMood(mood.name);
                  },
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final emotionProvider = context.watch<EmotionProvider>();
    final result = emotionProvider.currentResult ??
        const EmotionResult(
          emotion: 'Neutral',
          source: EmotionSource.manualSelection,
        );
    final descriptor = result.descriptor;

    return Scaffold(
      body: MoodifyBackground(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (_, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 32).clamp(0, double.infinity),
                ),
                child: IntrinsicHeight(
                  child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    MoodifyBackButton(onPressed: () => context.pop()),
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0xCC2A1B4E),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.music_note_rounded,
                        color: AppColors.secondaryText,
                        size: 22,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                // Glowing Orange Emotion Ring
                Container(
                  width: 220,
                  height: 220,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.backgroundMid,
                    border: Border.all(
                      color: AppColors.orangeLight,
                      width: 7,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.orangeLight.withValues(alpha: 0.35),
                        blurRadius: 36,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text(
                      descriptor.emoji,
                      style: const TextStyle(fontSize: 92),
                    ),
                  ),
                ),
                const SizedBox(height: 28),
                Text(
                  descriptor.name,
                  style: AppTextStyles.displayLarge.copyWith(fontSize: 40),
                ),
                const SizedBox(height: 10),
                // Clear distinction between AI prediction and Manual Selection
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: result.isAiPredicted
                        ? AppColors.primaryPurple.withValues(alpha: 0.25)
                        : AppColors.inputFill,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: result.isAiPredicted
                          ? AppColors.purpleGlow
                          : AppColors.inputBorder,
                    ),
                  ),
                  child: Text(
                    result.isAiPredicted
                        ? '${result.confidencePercent}% Confidence • AI Detected'
                        : 'Manually Selected Mood',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: const Color(0xFFE6DDF8),
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: () => _showManualMoodCorrection(context),
                  icon: const Icon(
                    Icons.tune_rounded,
                    size: 16,
                    color: AppColors.orangeLight,
                  ),
                  label: Text(
                    'Wrong mood? Select manually',
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.orangeLight,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  result.isAiPredicted &&
                          result.effectiveMusicMood.toLowerCase() !=
                              descriptor.name.toLowerCase()
                      ? 'Detected: ${descriptor.name}\nRecommending ${result.effectiveMusicMood} Vibes'
                      : 'Your mood is ${descriptor.name}!\n${descriptor.tagline}',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.bodyMedium.copyWith(height: 1.5),
                ),
                if (result.isLowConfidence) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppColors.warning.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: AppColors.warning,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Low confidence prediction. You can retry the scan in better lighting.',
                            style: AppTextStyles.bodySmall.copyWith(
                              color: AppColors.warning,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const Spacer(),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => context.pushReplacement('/camera'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(110, 58),
                        side: const BorderSide(color: AppColors.inputBorder),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      icon: const Icon(
                        Icons.refresh_rounded,
                        color: AppColors.primaryText,
                      ),
                      label: Text('Retry', style: AppTextStyles.labelBold),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: MoodifyButton(
                        label: 'Get Recommendations',
                        onPressed: () => context.push('/recommendations'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
            ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

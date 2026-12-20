import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/widgets/discovery_warning_banner.dart';
import '../../../core/widgets/mini_player_bar.dart';
import '../../../core/widgets/moodify_background.dart';
import '../../../core/widgets/moodify_bottom_nav.dart';
import '../../../core/widgets/song_tile.dart';
import '../../auth/providers/auth_provider.dart';
import '../../emotion/models/emotion_result.dart';
import '../../emotion/providers/emotion_provider.dart';
import '../../library/providers/library_provider.dart';
import '../../music/providers/music_provider.dart';
import '../../music/providers/player_provider.dart';

/// 04 Home Screen — greeting, search bar, emotion banner, mood grid, trending songs.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final music = context.read<MusicProvider>();
      if (music.trending.isEmpty && !music.isLoadingTrending) {
        music.loadTrending();
      }
      final library = context.read<LibraryProvider>();
      if (library.stats == null && !library.isLoading) {
        library.loadAll();
      }
    });
  }

  void _showActivitySheet(BuildContext context) {
    final library = context.read<LibraryProvider>();
    final music = context.read<MusicProvider>();
    final player = context.read<PlayerProvider>();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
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
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Recent Activity', style: AppTextStyles.headingMedium),
                TextButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    context.push('/settings');
                  },
                  child: const Text(
                    'Settings',
                    style: TextStyle(color: AppColors.orangeLight),
                  ),
                ),
              ],
            ),
            if (music.trendingWarning != null) ...[
              DiscoveryWarningBanner(message: music.trendingWarning!),
            ] else if (music.trendingOriginLabel != null) ...[
              Text(
                'Discovery Source: ${music.trendingOriginLabel}',
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.success,
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (library.recentEmotions.isNotEmpty) ...[
              Text('Recent Mood Scans', style: AppTextStyles.labelBold),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: library.recentEmotions.take(4).map((e) {
                  final emo = (e['emotion'] ?? 'neutral').toString();
                  final src = e['source'] == 'manual' ? 'Manual' : 'AI';
                  final conf = e['confidence'] is num
                      ? ' ${((e['confidence'] as num) * 100).round()}%'
                      : '';
                  return ActionChip(
                    backgroundColor: AppColors.inputFill,
                    side: const BorderSide(color: AppColors.inputBorder),
                    label: Text(
                      '$src • ${emo[0].toUpperCase()}${emo.substring(1)}$conf',
                      style: AppTextStyles.bodySmall,
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openMoodRecommendations(
                        MoodCatalog.forName(emo).mappedMood ?? emo,
                      );
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
            ],
            Text('Recently Played', style: AppTextStyles.labelBold),
            const SizedBox(height: 8),
            if (library.history.isEmpty)
              Text(
                'No songs played yet. Start a track to see live activity.',
                style: AppTextStyles.bodySmall,
              )
            else
              ...library.history.take(3).map(
                    (song) => SongTile(
                      song: song,
                      compact: true,
                      showHistoryMeta: true,
                      onPlay: () {
                        Navigator.pop(ctx);
                        player.playSong(song, queue: library.history);
                        context.push('/now-playing');
                      },
                    ),
                  ),
          ],
        ),
      ),
    );
  }

  void _openMoodRecommendations(String moodName) {
    context.read<EmotionProvider>().selectManualMood(moodName);
    context.push('/recommendations');
  }

  void _showAllMoodsSheet() {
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
            Text('All Moods', style: AppTextStyles.headingMedium),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: MoodCatalog.homeTiles.map((mood) {
                return ActionChip(
                  backgroundColor: AppColors.inputFill,
                  side: const BorderSide(color: AppColors.inputBorder),
                  avatar: Text(mood.emoji),
                  label: Text(
                    '${mood.name} (${mood.genres.join(', ')})',
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.primaryText,
                    ),
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _openMoodRecommendations(mood.name);
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final music = context.watch<MusicProvider>();
    final player = context.read<PlayerProvider>();

    return Scaffold(
      body: MoodifyBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Expanded(
                child: RefreshIndicator(
                  color: AppColors.orangeLight,
                  backgroundColor: AppColors.cardBackground,
                  onRefresh: () => music.loadTrending(),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
                    children: [
                      // Header
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Hello, ${user?.firstName ?? 'Listener'} 👋',
                                  style: AppTextStyles.headingLarge,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  AppStrings.homeSubtitle,
                                  style: AppTextStyles.bodyMedium.copyWith(
                                    color: AppColors.subtitleText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: AppColors.inputFill,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.inputBorder),
                            ),
                            child: IconButton(
                              tooltip: 'Activity',
                              onPressed: () => _showActivitySheet(context),
                              icon: const Icon(
                                Icons.notifications_none_rounded,
                                color: AppColors.primaryText,
                                size: 22,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      // Search Bar
                      GestureDetector(
                        onTap: () => context.go('/search'),
                        child: Container(
                          height: 52,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          decoration: BoxDecoration(
                            color: AppColors.inputFill,
                            borderRadius: BorderRadius.circular(26),
                            border: Border.all(color: AppColors.inputBorder),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.search_rounded,
                                color: AppColors.subtitleText,
                                size: 22,
                              ),
                              const SizedBox(width: 12),
                              Text(
                                AppStrings.searchHint,
                                style: AppTextStyles.bodyMedium.copyWith(
                                  color: AppColors.subtitleText,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Detect Your Emotion Banner
                      _DetectEmotionBanner(
                        onTap: () => context.push('/camera'),
                      ),
                      const SizedBox(height: 24),

                      // Mood Categories Header
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            AppStrings.moodCategories,
                            style: AppTextStyles.sectionTitle,
                          ),
                          GestureDetector(
                            onTap: _showAllMoodsSheet,
                            child: Text(
                              AppStrings.seeAll,
                              style: AppTextStyles.labelBold.copyWith(
                                color: AppColors.orangeLight,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // 3x2 Mood Grid
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: MoodCatalog.homeTiles.length,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: 1.12,
                        ),
                        itemBuilder: (_, index) {
                          final mood = MoodCatalog.homeTiles[index];
                          return _MoodTile(
                            mood: mood,
                            onTap: () => _openMoodRecommendations(mood.name),
                          );
                        },
                      ),
                      const SizedBox(height: 24),

                      // Popular Music Header
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              music.trendingLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.sectionTitle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () => context.go('/search'),
                            child: Text(
                              AppStrings.seeAll,
                              style: AppTextStyles.labelBold.copyWith(
                                color: AppColors.orangeLight,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      if (music.isLoadingTrending)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 28),
                          child: Center(
                            child: CircularProgressIndicator(
                              color: AppColors.orangeLight,
                            ),
                          ),
                        )
                      else if (music.trendingError != null)
                        _ErrorBanner(
                          message: music.trendingError!,
                          onRetry: () => music.loadTrending(),
                        )
                      else if (music.trending.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: Text(
                            'No trending tracks returned by the server yet.',
                            style: AppTextStyles.bodyMedium,
                          ),
                        )
                      else ...[
                        if (music.trendingWarning != null)
                          DiscoveryWarningBanner(
                            message: music.trendingWarning!,
                            onRetry: () => music.loadTrending(),
                          ),
                        ...music.trending.take(8).map(
                              (song) => SongTile(
                                song: song,
                                compact: true,
                                onPlay: () {
                                  player.playSong(song, queue: music.trending);
                                  context.push('/now-playing');
                                },
                              ),
                            ),
                      ],
                    ],
                  ),
                ),
              ),
              const MiniPlayerBar(),
              const MoodifyBottomNav(currentIndex: 0),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetectEmotionBanner extends StatelessWidget {
  const _DetectEmotionBanner({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          height: 156,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          decoration: BoxDecoration(
            gradient: AppColors.emotionBannerGradient,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.purpleGlow, width: 2),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      AppStrings.detectEmotionTitle,
                      style: AppTextStyles.headingLarge.copyWith(height: 1.2),
                    ),
                    Row(
                      children: [
                        Text(
                          AppStrings.openCamera,
                          style: AppTextStyles.titleMedium.copyWith(
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.arrow_forward_rounded,
                          color: AppColors.orangeLight,
                          size: 18,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // Stylized face scan graphic matching Figma
              SizedBox(
                width: 112,
                height: 112,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.backgroundMid,
                        border: Border.all(
                          color: AppColors.orangeLight,
                          width: 2,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 12,
                            height: 18,
                            decoration: BoxDecoration(
                              color: const Color(0xFF9BE7FF),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Container(
                            width: 12,
                            height: 18,
                            decoration: BoxDecoration(
                              color: const Color(0xFF9BE7FF),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned.fill(
                      child: CustomPaint(painter: _CornerBracketsPainter()),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CornerBracketsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const len = 18.0;
    const r = 8.0;

    // Top-left
    canvas.drawPath(
      Path()
        ..moveTo(0, len)
        ..lineTo(0, r)
        ..quadraticBezierTo(0, 0, r, 0)
        ..lineTo(len, 0),
      paint,
    );
    // Top-right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - len, 0)
        ..lineTo(size.width - r, 0)
        ..quadraticBezierTo(size.width, 0, size.width, r)
        ..lineTo(size.width, len),
      paint,
    );
    // Bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(0, size.height - len)
        ..lineTo(0, size.height - r)
        ..quadraticBezierTo(0, size.height, r, size.height)
        ..lineTo(len, size.height),
      paint,
    );
    // Bottom-right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - len, size.height)
        ..lineTo(size.width - r, size.height)
        ..quadraticBezierTo(
          size.width,
          size.height,
          size.width,
          size.height - r,
        )
        ..lineTo(size.width, size.height - len),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MoodTile extends StatelessWidget {
  const _MoodTile({required this.mood, required this.onTap});

  final MoodDescriptor mood;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: mood.gradientColors,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(mood.emoji, style: const TextStyle(fontSize: 30)),
              const SizedBox(height: 6),
              Text(
                mood.name,
                style: AppTextStyles.labelBold.copyWith(fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.wifi_off_rounded, color: AppColors.error),
          const SizedBox(width: 12),
          Expanded(child: Text(message, style: AppTextStyles.bodySmall)),
          TextButton(
            onPressed: onRetry,
            child: const Text(
              'Retry',
              style: TextStyle(color: AppColors.orangeLight),
            ),
          ),
        ],
      ),
    );
  }
}

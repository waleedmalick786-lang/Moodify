import 'dart:async';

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
import '../../emotion/models/emotion_result.dart';
import '../../emotion/providers/emotion_provider.dart';
import '../../music/providers/music_provider.dart';
import '../../music/providers/player_provider.dart';

/// Search Screen — searches Audius tracks via `/api/music/search?q=`.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) {
        context.read<MusicProvider>().search(value);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final music = context.watch<MusicProvider>();
    final player = context.read<PlayerProvider>();

    return Scaffold(
      body: MoodifyBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 16, 22, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Search Music', style: AppTextStyles.headingLarge),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _controller,
                      onChanged: (q) {
                        setState(() {});
                        _onQueryChanged(q);
                      },
                      onSubmitted: (q) => music.search(q),
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: AppColors.primaryText,
                      ),
                      cursorColor: AppColors.orangeLight,
                      decoration: InputDecoration(
                        hintText: AppStrings.searchHint,
                        hintStyle: AppTextStyles.bodyMedium.copyWith(
                          color: AppColors.subtitleText,
                        ),
                        filled: true,
                        fillColor: AppColors.inputFill,
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          color: AppColors.subtitleText,
                        ),
                        suffixIcon: _controller.text.isNotEmpty
                            ? IconButton(
                                onPressed: () {
                                  _controller.clear();
                                  music.search('');
                                  setState(() {});
                                },
                                icon: const Icon(
                                  Icons.close_rounded,
                                  color: AppColors.subtitleText,
                                ),
                              )
                            : null,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(26),
                          borderSide: const BorderSide(
                            color: AppColors.inputBorder,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(26),
                          borderSide: const BorderSide(
                            color: AppColors.inputBorder,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(26),
                          borderSide: const BorderSide(
                            color: AppColors.purpleGlow,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _buildBody(music, player),
              ),
              const MiniPlayerBar(),
              const MoodifyBottomNav(currentIndex: 1),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(MusicProvider music, PlayerProvider player) {
    if (music.isSearching) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.orangeLight),
      );
    }
    if (music.searchError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            music.searchError!,
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyMedium.copyWith(color: AppColors.error),
          ),
        ),
      );
    }
    if (_controller.text.trim().isEmpty) {
      return ListView(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
        children: [
          Text('Browse by Mood', style: AppTextStyles.sectionTitle),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: MoodCatalog.homeTiles.map((mood) {
              return ActionChip(
                backgroundColor: AppColors.inputFill,
                side: const BorderSide(color: AppColors.inputBorder),
                avatar: Text(mood.emoji),
                label: Text(
                  mood.name,
                  style: AppTextStyles.labelBold,
                ),
                onPressed: () {
                  context.read<EmotionProvider>().selectManualMood(mood.name);
                  context.push('/recommendations');
                },
              );
            }).toList(),
          ),
          if (music.trending.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text(
              music.trendingLabel,
              style: AppTextStyles.sectionTitle,
            ),
            const SizedBox(height: 12),
            ...music.trending.map(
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
      );
    }
    if (music.searchResults.isEmpty) {
      if (music.searchWarning != null) {
        return Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              DiscoveryWarningBanner(
                message: music.searchWarning!,
                onRetry: () => music.search(_controller.text),
              ),
              const SizedBox(height: 8),
              Text(
                'No matching tracks found for "${_controller.text.trim()}".',
                style: AppTextStyles.bodyMedium,
              ),
            ],
          ),
        );
      }
      return Center(
        child: Text(
          'No tracks found for "${_controller.text.trim()}".',
          style: AppTextStyles.bodyMedium,
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
      itemCount:
          music.searchResults.length + (music.searchWarning != null ? 1 : 0),
      itemBuilder: (_, index) {
        if (music.searchWarning != null && index == 0) {
          return DiscoveryWarningBanner(
            message: music.searchWarning!,
            onRetry: () => music.search(_controller.text),
          );
        }
        final songIdx = music.searchWarning != null ? index - 1 : index;
        final song = music.searchResults[songIdx];
        return SongTile(
          song: song,
          onPlay: () {
            player.playSong(song, queue: music.searchResults);
            context.push('/now-playing');
          },
        );
      },
    );
  }
}

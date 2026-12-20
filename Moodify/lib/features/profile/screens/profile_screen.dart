import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/utils/duration_formatter.dart';
import '../../../core/widgets/mini_player_bar.dart';
import '../../../core/widgets/moodify_background.dart';
import '../../../core/widgets/moodify_bottom_nav.dart';
import '../../../core/widgets/song_tile.dart';
import '../../auth/providers/auth_provider.dart';
import '../../library/providers/library_provider.dart';
import '../../music/providers/player_provider.dart';

/// 13 Profile Screen — authenticated user details, stats, history, settings, logout.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AuthProvider>().refreshProfile();
      context.read<LibraryProvider>().loadAll();
    });
  }

  Future<void> _editProfileName(String currentName) async {
    final updatedName = await showDialog<String>(
      context: context,
      builder: (_) => _EditProfileNameDialog(initialName: currentName),
    );
    if (updatedName == null || updatedName.length < 2 || !mounted) return;
    final auth = context.read<AuthProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final ok = await auth.updateProfile(updatedName);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          ok ? 'Profile updated' : (auth.errorMessage ?? 'Update failed'),
        ),
        backgroundColor: ok ? AppColors.success : AppColors.error,
      ),
    );
  }

  Future<void> _logout() async {
    final auth = context.read<AuthProvider>();
    final library = context.read<LibraryProvider>();
    await auth.logout();
    library.clear();
    if (!mounted) return;
    context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final library = context.watch<LibraryProvider>();
    final player = context.read<PlayerProvider>();
    final user = auth.user;
    final stats = library.stats;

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
                  onRefresh: () async {
                    await Future.wait([
                      auth.refreshProfile(),
                      library.loadAll(),
                    ]);
                  },
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(22, 16, 22, 20),
                    children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Profile', style: AppTextStyles.headingLarge),
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppColors.inputFill,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.inputBorder),
                          ),
                          child: IconButton(
                            tooltip: 'Settings',
                            onPressed: () => context.push('/settings'),
                            icon: const Icon(
                              Icons.settings_outlined,
                              color: AppColors.primaryText,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),

                    // User card
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: AppColors.cardBackground,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.inputBorder),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 32,
                            backgroundColor: AppColors.primaryPurple,
                            child: Text(
                              (user?.firstName.isNotEmpty ?? false)
                                  ? user!.firstName[0].toUpperCase()
                                  : 'M',
                              style: AppTextStyles.headingLarge,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  user?.name ?? 'Moodify User',
                                  style: AppTextStyles.headingMedium,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  user?.email ?? '',
                                  style: AppTextStyles.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Edit Profile Name',
                            onPressed: () => _editProfileName(user?.name ?? ''),
                            icon: const Icon(
                              Icons.edit_outlined,
                              color: AppColors.orangeLight,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Stats row (from real PostgreSQL aggregates)
                    Row(
                      children: [
                        Expanded(
                          child: _StatCard(
                            label: 'Playlists',
                            value:
                                '${stats?.playlistsCount ?? library.playlists.length}',
                            onTap: () => context.push('/playlists'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _StatCard(
                            label: 'Favourites',
                            value:
                                '${stats?.favoritesCount ?? library.favorites.length}',
                            onTap: () => context.go('/library?tab=1'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _StatCard(
                            label: 'Plays',
                            value:
                                '${stats?.totalPlays ?? library.history.length}',
                            onTap: () => context.go('/library?tab=3'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.inputFill.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.inputBorder),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Saved: ${stats?.libraryCount ?? library.savedSongs.length} • Scans: ${stats?.emotionScansCount ?? 0}',
                            style: AppTextStyles.bodySmall,
                          ),
                          Text(
                            stats?.topMood != null
                                ? 'Top Mood: ${stats!.topMood}'
                                : 'Listened: ${formatDuration(Duration(seconds: stats?.totalDurationPlayedSeconds ?? 0))}',
                            style: AppTextStyles.bodySmall.copyWith(
                              color: AppColors.orangeLight,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    Text('Listening History', style: AppTextStyles.sectionTitle),
                    const SizedBox(height: 12),
                    if (library.history.isEmpty)
                      Text(
                        'Songs you stream will appear here.',
                        style: AppTextStyles.bodyMedium,
                      )
                    else
                      ...library.history.take(5).map(
                            (song) => SongTile(
                              song: song,
                              compact: true,
                              showHistoryMeta: true,
                              onPlay: () {
                                player.playSong(song, queue: library.history);
                                context.push('/now-playing');
                              },
                            ),
                          ),
                    const SizedBox(height: 24),

                    OutlinedButton.icon(
                      onPressed: _logout,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(54),
                        side: BorderSide(
                          color: AppColors.error.withValues(alpha: 0.7),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      icon: const Icon(
                        Icons.logout_rounded,
                        color: AppColors.error,
                      ),
                      label: Text(
                        'Logout',
                        style: AppTextStyles.titleMedium.copyWith(
                          color: AppColors.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
              const MiniPlayerBar(),
              const MoodifyBottomNav(currentIndex: 3),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditProfileNameDialog extends StatefulWidget {
  const _EditProfileNameDialog({required this.initialName});

  final String initialName;

  @override
  State<_EditProfileNameDialog> createState() => _EditProfileNameDialogState();
}

class _EditProfileNameDialogState extends State<_EditProfileNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.cardBackground,
      title: Text('Edit Profile Name', style: AppTextStyles.titleMedium),
      content: TextField(
        controller: _controller,
        autofocus: true,
        style: AppTextStyles.bodyMedium.copyWith(color: AppColors.primaryText),
        decoration: const InputDecoration(hintText: 'Full name'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text(
            'Save',
            style: TextStyle(color: AppColors.orangeLight),
          ),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.inputFill,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.inputBorder),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Column(
            children: [
              Text(
                value,
                style: AppTextStyles.headingMedium.copyWith(
                  color: AppColors.orangeLight,
                ),
              ),
              const SizedBox(height: 4),
              Text(label, style: AppTextStyles.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}


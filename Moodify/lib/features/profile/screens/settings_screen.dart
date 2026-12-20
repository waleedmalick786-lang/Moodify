import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../app/app_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/notification_permission_service.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/widgets/moodify_back_button.dart';
import '../../../core/widgets/moodify_background.dart';
import '../../../core/widgets/moodify_button.dart';
import '../../library/providers/library_provider.dart';

/// 14 Settings Screen — configurable backend URL, connection check, synced preferences, and about pages.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _baseUrlController = TextEditingController();
  bool _loading = true;
  bool _testingConnection = false;
  bool _updatingPrefs = false;
  bool _notifGranted = true;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final apiClient = context.read<ApiClient>();
    final library = context.read<LibraryProvider>();
    final results = await Future.wait([
      apiClient.getBaseUrl(),
      NotificationPermissionService.isGranted(),
    ]);
    if (library.stats == null && !library.isLoading) {
      await library.loadAll();
    }
    if (!mounted) return;
    setState(() {
      _baseUrlController.text = results[0] as String;
      _notifGranted = results[1] as bool;
      _loading = false;
    });
  }

  Future<void> _enableMediaNotifications() async {
    final messenger = ScaffoldMessenger.of(context);
    final library = context.read<LibraryProvider>();
    final granted = await NotificationPermissionService.requestPermission();
    if (granted) {
      await library.updatePreferences(audioNotifications: true);
    }
    if (!mounted) return;
    setState(() => _notifGranted = granted);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          granted
              ? 'Lock-screen media notifications enabled'
              : 'Notifications skipped (audio playback still works inside Moodify)',
        ),
        backgroundColor: granted ? AppColors.success : AppColors.warning,
      ),
    );
  }

  Future<void> _toggleAutoPlayNext(bool value) async {
    final messenger = ScaffoldMessenger.of(context);
    final library = context.read<LibraryProvider>();
    setState(() => _updatingPrefs = true);
    final ok = await library.updatePreferences(autoPlayNext: value);
    if (!mounted) return;
    setState(() => _updatingPrefs = false);
    if (!ok) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(library.errorMessage ?? 'Could not save preference'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  Future<void> _clearImageCache() async {
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Cleared cached artwork images from memory.'),
        backgroundColor: AppColors.success,
      ),
    );
  }

  Future<void> _saveSettings() async {
    final messenger = ScaffoldMessenger.of(context);
    final apiClient = context.read<ApiClient>();
    final raw = _baseUrlController.text.trim();
    if (raw.isEmpty ||
        (!raw.startsWith('http://') && !raw.startsWith('https://'))) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Enter a valid http:// or https:// backend URL'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }
    await apiClient.setBaseUrl(raw);
    if (!mounted) return;
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Backend server URL saved'),
        backgroundColor: AppColors.success,
      ),
    );
  }

  Future<void> _resetDefaultUrl() async {
    final apiClient = context.read<ApiClient>();
    final messenger = ScaffoldMessenger.of(context);
    await apiClient.setBaseUrl('');
    final next = await apiClient.getBaseUrl();
    if (!mounted) return;
    setState(() => _baseUrlController.text = next);
    messenger.showSnackBar(
      SnackBar(
        content: Text('Reset to build default: $next'),
      ),
    );
  }

  Future<void> _testConnection() async {
    final messenger = ScaffoldMessenger.of(context);
    final apiClient = context.read<ApiClient>();
    setState(() => _testingConnection = true);
    try {
      await _saveSettings();
      if (!mounted) return;
      final res = await apiClient.get('/health', requiresAuth: false);
      final ok = res is Map<String, dynamic> && res['status'] == 'ok';
      final db = res is Map<String, dynamic> ? (res['database'] ?? 'ok') : '';
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'Backend healthy • PostgreSQL: $db'
                : 'Backend responded unexpectedly.',
          ),
          backgroundColor: ok ? AppColors.success : AppColors.warning,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Connection failed: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _testingConnection = false);
      }
    }
  }

  void _showInfoDialog(String title, String body) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardBackground,
        title: Text(title, style: AppTextStyles.titleMedium),
        content: Text(body, style: AppTextStyles.bodyMedium),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'Close',
              style: TextStyle(color: AppColors.orangeLight),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _baseUrlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final autoPlayNext = library.preferences.autoPlayNext;

    return Scaffold(
      body: MoodifyBackground(
        child: SafeArea(
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(
                    color: AppColors.orangeLight,
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 16,
                  ),
                  children: [
                    Row(
                      children: [
                        MoodifyBackButton(onPressed: () => context.pop()),
                        const SizedBox(width: 14),
                        Text('Settings', style: AppTextStyles.headingMedium),
                      ],
                    ),
                    const SizedBox(height: 24),

                    Text('Playback & Preferences',
                        style: AppTextStyles.sectionTitle),
                    const SizedBox(height: 12),
                    Material(
                      color: AppColors.inputFill,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: const BorderSide(color: AppColors.inputBorder),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          ListTile(
                            leading: const Icon(
                              Icons.dark_mode_rounded,
                              color: AppColors.orangeLight,
                            ),
                            title: Text(
                              'Theme',
                              style: AppTextStyles.titleMedium,
                            ),
                            subtitle: Text(
                              'Moodify Dark Mode (primary theme)',
                              style: AppTextStyles.bodySmall,
                            ),
                          ),
                          const Divider(
                            color: AppColors.inputBorder,
                            height: 1,
                          ),
                          SwitchListTile(
                            secondary: const Icon(
                              Icons.skip_next_rounded,
                              color: AppColors.orangeLight,
                            ),
                            activeThumbColor: AppColors.orangeLight,
                            title: Text(
                              'Auto-Play Next Track',
                              style: AppTextStyles.titleMedium,
                            ),
                            subtitle: Text(
                              'Automatically play next queue track when song ends',
                              style: AppTextStyles.bodySmall,
                            ),
                            value: autoPlayNext,
                            onChanged:
                                _updatingPrefs ? null : _toggleAutoPlayNext,
                          ),
                          const Divider(
                            color: AppColors.inputBorder,
                            height: 1,
                          ),
                          ListTile(
                            leading: Icon(
                              _notifGranted
                                  ? Icons.notifications_active_rounded
                                  : Icons.notifications_none_rounded,
                              color: AppColors.orangeLight,
                            ),
                            title: Text(
                              'Media Playback Notifications',
                              style: AppTextStyles.titleMedium,
                            ),
                            subtitle: Text(
                              _notifGranted
                                  ? 'Enabled for lock-screen audio controls'
                                  : 'Optional for lock-screen controls • Tap to allow',
                              style: AppTextStyles.bodySmall,
                            ),
                            trailing: _notifGranted
                                ? const Icon(
                                    Icons.check_circle_rounded,
                                    color: AppColors.success,
                                    size: 20,
                                  )
                                : const Icon(
                                    Icons.chevron_right_rounded,
                                    color: AppColors.mutedText,
                                  ),
                            onTap: _notifGranted
                                ? () => _showInfoDialog(
                                      'Media Notifications Active',
                                      'Android notification permission is granted. Play an Archive CC track to see lock-screen Play/Pause/Skip controls.',
                                    )
                                : _enableMediaNotifications,
                          ),
                          const Divider(
                            color: AppColors.inputBorder,
                            height: 1,
                          ),
                          ListTile(
                            leading: const Icon(
                              Icons.cleaning_services_outlined,
                              color: AppColors.orangeLight,
                            ),
                            title: Text(
                              'Clear Image Cache',
                              style: AppTextStyles.titleMedium,
                            ),
                            subtitle: Text(
                              'Free in-memory cover artwork cache',
                              style: AppTextStyles.bodySmall,
                            ),
                            trailing: const Icon(
                              Icons.chevron_right_rounded,
                              color: AppColors.mutedText,
                            ),
                            onTap: _clearImageCache,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    Text('Backend Server', style: AppTextStyles.sectionTitle),
                    const SizedBox(height: 8),
                    Text(
                      'Default build URL: ${AppConfig.defaultBaseUrl}',
                      style: AppTextStyles.bodySmall,
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _baseUrlController,
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: AppColors.primaryText,
                      ),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: AppColors.inputFill,
                        hintText: 'http://10.0.2.2:3000/api',
                        prefixIcon: const Icon(
                          Icons.dns_outlined,
                          color: AppColors.secondaryText,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: const BorderSide(
                            color: AppColors.inputBorder,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: const BorderSide(
                            color: AppColors.inputBorder,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    MoodifyButton(
                      label: 'Save Backend URL',
                      onPressed: _saveSettings,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed:
                                _testingConnection ? null : _testConnection,
                            icon: _testingConnection
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.orangeLight,
                                    ),
                                  )
                                : const Icon(
                                    Icons.wifi_tethering_rounded,
                                    color: AppColors.orangeLight,
                                  ),
                            label: const Text('Test Health'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _resetDefaultUrl,
                            icon: const Icon(
                              Icons.restore_rounded,
                              color: AppColors.secondaryText,
                            ),
                            label: const Text('Reset Default'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 28),

                    Text('About', style: AppTextStyles.sectionTitle),
                    const SizedBox(height: 10),
                    Material(
                      color: AppColors.inputFill,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: const BorderSide(color: AppColors.inputBorder),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          ListTile(
                            leading: const Icon(
                              Icons.privacy_tip_outlined,
                              color: AppColors.orangeLight,
                            ),
                            title: Text(
                              'Privacy & Emotion AI',
                              style: AppTextStyles.titleMedium,
                            ),
                            trailing: const Icon(
                              Icons.chevron_right_rounded,
                              color: AppColors.mutedText,
                            ),
                            onTap: () => _showInfoDialog(
                              'Privacy & Emotion AI',
                              'Facial emotion detection runs locally on the Moodify backend using Hugging Face trpakov/vit-face-expression in memory. Captured face crops are deleted immediately after prediction and are never stored in PostgreSQL.',
                            ),
                          ),
                          const Divider(
                            color: AppColors.inputBorder,
                            height: 1,
                          ),
                          ListTile(
                            leading: const Icon(
                              Icons.info_outline_rounded,
                              color: AppColors.orangeLight,
                            ),
                            title: Text(
                              'About Moodify',
                              style: AppTextStyles.titleMedium,
                            ),
                            subtitle: Text(
                              'v1.0.0 • Emotion-Based Music Player',
                              style: AppTextStyles.bodySmall,
                            ),
                            onTap: () => _showInfoDialog(
                              'About Moodify',
                              'MOODIFY is an Emotion-Based Music Player powered by Flutter, on-device face cropping + local Hugging Face ViT classification, Node.js/Express + PostgreSQL, YouTube Data API v3 discovery, and Creative Commons Internet Archive audio.',
                            ),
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

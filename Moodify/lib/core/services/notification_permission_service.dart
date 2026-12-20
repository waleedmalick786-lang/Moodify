import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants/app_colors.dart';
import '../theme/text_styles.dart';

/// Optional Android 13+ notification permission helper for lock-screen media controls.
///
/// Audio playback continues working inside Moodify even if the user declines
/// notification permission, and users are prompted at most once unless they
/// manually tap enable inside Settings.
class NotificationPermissionService {
  NotificationPermissionService._();

  static const MethodChannel _channel =
      MethodChannel('com.example.moodify/permissions');
  static const String _promptedKey = 'moodify_notif_permission_prompted';
  static bool _dialogOpen = false;

  static Future<bool> isGranted() async {
    if (!Platform.isAndroid) return true;
    try {
      final result =
          await _channel.invokeMethod<bool>('checkNotificationPermission');
      return result ?? true;
    } on MissingPluginException {
      return true;
    } catch (_) {
      return true;
    }
  }

  static Future<bool> requestPermission() async {
    if (!Platform.isAndroid) return true;
    try {
      final result =
          await _channel.invokeMethod<bool>('requestNotificationPermission');
      return result ?? false;
    } on MissingPluginException {
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Prompts at most once on Android 13+ when starting in-app audio playback,
  /// clearly explaining that notification access is optional for playback.
  static Future<void> promptOnceIfNeeded(BuildContext context) async {
    if (!Platform.isAndroid || _dialogOpen) return;
    if (await isGranted()) return;

    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_promptedKey) == true) return;
    await prefs.setBool(_promptedKey, true);

    if (!context.mounted) return;
    _dialogOpen = true;
    try {
      final shouldRequest = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.cardBackground,
          title: Text(
            'Media Controls Notification',
            style: AppTextStyles.titleMedium,
          ),
          content: Text(
            'Allow Moodify notifications to display Play/Pause controls on your lock screen during background audio playback.\n\nThis permission is optional — songs still play inside the app without it.',
            style: AppTextStyles.bodyMedium,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text(
                'Not Now',
                style: TextStyle(color: AppColors.secondaryText),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text(
                'Allow',
                style: TextStyle(color: AppColors.orangeLight),
              ),
            ),
          ],
        ),
      );
      if (shouldRequest == true) {
        await requestPermission();
      }
    } finally {
      _dialogOpen = false;
    }
  }
}

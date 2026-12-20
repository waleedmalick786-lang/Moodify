import 'package:flutter/material.dart';

/// Centralized color tokens combining Moodify's design system and Figma specs.
class AppColors {
  AppColors._();

  // Core backgrounds
  static const Color backgroundMain = Color(0xFF080817);
  static const Color backgroundTop = Color(0xFF0A0515);
  static const Color backgroundMid = Color(0xFF110826);
  static const Color backgroundBottom = Color(0xFF190B31);
  static const Color backgroundSecondary = Color(0xFF101024);

  // Surfaces & cards
  static const Color cardBackground = Color(0xFF17172B);
  static const Color inputFill = Color(0xFF1C1432);
  static const Color elevatedSurface = Color(0xFF202039);
  static const Color inputBorder = Color(0xFF34275A);
  static const Color navBackground = Color(0xF70D0720);
  static const Color navBorder = Color(0xFF2A1F4A);
  static const Color divider = Color(0xFF3A2C5E);

  // Brand accents
  static const Color primaryOrange = Color(0xFFFF681F);
  static const Color orangeLight = Color(0xFFFF7A12);
  static const Color orangeDark = Color(0xFFFF5A00);
  static const Color orangeGradient = Color(0xFFFF9A35);
  static const Color orangeShadow = Color(0x59FF6600);

  static const Color primaryPurple = Color(0xFF7138D8);
  static const Color purpleGlow = Color(0xFF8B4DFF);
  static const Color purpleBorder = Color(0xB36A3FD0);
  static const Color deepPurple = Color(0xFF30105E);
  static const Color bannerStart = Color(0xFF3A1478);
  static const Color bannerEnd = Color(0xFF7A2A6A);

  // Typography
  static const Color primaryText = Color(0xFFFFFFFF);
  static const Color secondaryText = Color(0xFFCFC4EA);
  static const Color subtitleText = Color(0xFFBDB0DA);
  static const Color mutedText = Color(0xFF8D7FB0);
  static const Color hintText = Color(0xFF77768B);

  // Semantic
  static const Color success = Color(0xFF35C98B);
  static const Color error = Color(0xFFFF5252);
  static const Color warning = Color(0xFFFFB74D);

  // Gradients
  static const LinearGradient screenGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: [0.0, 0.55, 1.0],
    colors: [backgroundTop, backgroundMid, backgroundBottom],
  );

  static const LinearGradient primaryButtonGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [orangeLight, orangeDark],
  );

  static const LinearGradient emotionBannerGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [bannerStart, bannerEnd],
  );
}

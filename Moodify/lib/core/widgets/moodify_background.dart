import 'package:flutter/material.dart';
import '../constants/app_colors.dart';

/// Signature dark purple gradient background with subtle ambient radial glow.
class MoodifyBackground extends StatelessWidget {
  const MoodifyBackground({
    super.key,
    required this.child,
    this.showTopGlow = true,
  });

  final Widget child;
  final bool showTopGlow;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: AppColors.screenGradient),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (showTopGlow)
            Positioned(
              top: -60,
              right: -70,
              child: IgnorePointer(
                child: Container(
                  width: 260,
                  height: 260,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        AppColors.primaryPurple.withValues(alpha: 0.28),
                        AppColors.primaryPurple.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          child,
        ],
      ),
    );
  }
}

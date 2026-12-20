import 'package:flutter/material.dart';
import '../constants/app_colors.dart';

/// Circular back button matching the Figma sub-screen header button.
class MoodifyBackButton extends StatelessWidget {
  const MoodifyBackButton({super.key, this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.inputFill.withValues(alpha: 0.8),
      shape: const CircleBorder(
        side: BorderSide(color: AppColors.inputBorder),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed ?? () => Navigator.of(context).maybePop(),
        child: const SizedBox(
          width: 44,
          height: 44,
          child: Icon(
            Icons.arrow_back_rounded,
            color: AppColors.primaryText,
            size: 22,
          ),
        ),
      ),
    );
  }
}

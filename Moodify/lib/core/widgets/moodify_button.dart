import 'package:flutter/material.dart';
import '../constants/app_colors.dart';
import '../theme/text_styles.dart';

/// Primary orange gradient CTA button matching the Figma design.
class MoodifyButton extends StatelessWidget {
  const MoodifyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.height = 58,
    this.borderRadius = 18,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final double height;
  final double borderRadius;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !isLoading;
    return Container(
      height: height,
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: enabled
            ? AppColors.primaryButtonGradient
            : LinearGradient(
                colors: [
                  AppColors.orangeLight.withValues(alpha: 0.45),
                  AppColors.orangeDark.withValues(alpha: 0.45),
                ],
              ),
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: enabled
            ? const [
                BoxShadow(
                  color: AppColors.orangeShadow,
                  blurRadius: 18,
                  offset: Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: BorderRadius.circular(borderRadius),
          child: Center(
            child: isLoading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: AppColors.primaryText,
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[
                        Icon(icon, color: AppColors.primaryText, size: 20),
                        const SizedBox(width: 8),
                      ],
                      Text(label, style: AppTextStyles.button),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

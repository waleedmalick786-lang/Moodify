import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../constants/app_colors.dart';

/// Displays remote track/playlist artwork with a Moodify gradient fallback.
class ArtworkImage extends StatelessWidget {
  const ArtworkImage({
    super.key,
    required this.url,
    this.size = 52,
    this.borderRadius = 12,
    this.fallbackIcon = Icons.music_note_rounded,
  });

  final String? url;
  final double size;
  final double borderRadius;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final trimmed = url?.trim() ?? '';
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: size,
        height: size,
        child: trimmed.isEmpty
            ? _FallbackArtwork(size: size, icon: fallbackIcon)
            : CachedNetworkImage(
                imageUrl: trimmed,
                fit: BoxFit.cover,
                placeholder: (_, _) =>
                    _FallbackArtwork(size: size, icon: fallbackIcon),
                errorWidget: (_, _, _) =>
                    _FallbackArtwork(size: size, icon: fallbackIcon),
              ),
      ),
    );
  }
}

class _FallbackArtwork extends StatelessWidget {
  const _FallbackArtwork({required this.size, required this.icon});

  final double size;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.orangeLight, AppColors.primaryPurple],
        ),
      ),
      child: Icon(
        icon,
        color: AppColors.primaryText,
        size: size * 0.45,
      ),
    );
  }
}

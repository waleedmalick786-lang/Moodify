import 'package:flutter/material.dart';

enum EmotionSource { aiDetected, manualSelection }

/// Metadata and genre mapping for a mood category or AI facial expression.
class MoodDescriptor {
  const MoodDescriptor({
    required this.name,
    required this.emoji,
    required this.genres,
    required this.tagline,
    required this.gradientColors,
    this.mappedMood,
  });

  final String name;
  final String emoji;
  final List<String> genres;
  final String tagline;
  final List<Color> gradientColors;

  /// Mapped Moodify music category (e.g. AI expression "Surprise" -> "Energetic").
  final String? mappedMood;
}

/// Result of either Hugging Face ViT inference or manual mood selection.
class EmotionResult {
  const EmotionResult({
    required this.emotion,
    required this.source,
    this.rawExpression,
    this.confidence,
    this.timestamp,
  });

  final String emotion;
  final EmotionSource source;
  final String? rawExpression;
  final double? confidence;
  final DateTime? timestamp;

  bool get isAiPredicted => source == EmotionSource.aiDetected;

  bool get isLowConfidence =>
      isAiPredicted && confidence != null && confidence! < 0.50;

  int get confidencePercent =>
      confidence != null ? (confidence! * 100).round().clamp(0, 100) : 0;

  MoodDescriptor get descriptor => MoodCatalog.forName(rawExpression ?? emotion);

  /// Normalized Moodify music category used by backend recommendation engine.
  String get effectiveMusicMood {
    if (!isAiPredicted) return emotion;
    return MoodCatalog.forName(rawExpression ?? emotion).mappedMood ?? emotion;
  }
}

/// Central mood catalog aligned with backend `MANUAL_MOODS` and
/// Hugging Face `trpakov/vit-face-expression` 7-expression mapping.
class MoodCatalog {
  MoodCatalog._();

  /// The 6 supported manual music categories (`GET /api/moods`).
  static const List<MoodDescriptor> manualMoods = [
    MoodDescriptor(
      name: 'Happy',
      emoji: '😄',
      genres: ['Pop', 'Dance', 'Upbeat'],
      tagline: 'Uplifting music to match the bright energy',
      gradientColors: [Color(0xFFB8620F), Color(0xFF5A2A0A)],
      mappedMood: 'Happy',
    ),
    MoodDescriptor(
      name: 'Sad',
      emoji: '😢',
      genres: ['Acoustic', 'Soft', 'Emotional'],
      tagline: 'Gentle melodies for reflective moments',
      gradientColors: [Color(0xFF2A4AA8), Color(0xFF14204F)],
      mappedMood: 'Sad',
    ),
    MoodDescriptor(
      name: 'Relaxed',
      emoji: '🍃',
      genres: ['Lo-fi', 'Ambient', 'Instrumental'],
      tagline: 'Unwind with calm, soothing sounds',
      gradientColors: [Color(0xFF1E6B3A), Color(0xFF0F2F22)],
      mappedMood: 'Relaxed',
    ),
    MoodDescriptor(
      name: 'Energetic',
      emoji: '⚡',
      genres: ['Rock', 'Energetic', 'Dance'],
      tagline: 'High-energy beats to keep you moving',
      gradientColors: [Color(0xFFA0460A), Color(0xFF4A2008)],
      mappedMood: 'Energetic',
    ),
    MoodDescriptor(
      name: 'Romantic',
      emoji: '💗',
      genres: ['Soft', 'Acoustic', 'R&B'],
      tagline: 'Warm, soulful tracks for the heart',
      gradientColors: [Color(0xFFA0206A), Color(0xFF4A1038)],
      mappedMood: 'Romantic',
    ),
    MoodDescriptor(
      name: 'Chill',
      emoji: '⭐',
      genres: ['Chill', 'Lo-fi', 'Ambient'],
      tagline: 'Laid-back grooves to ease your mind',
      gradientColors: [Color(0xFF5A2DB0), Color(0xFF26164F)],
      mappedMood: 'Chill',
    ),
  ];

  /// Alias used by Home / Search / Camera manual fallback tiles.
  static const List<MoodDescriptor> homeTiles = manualMoods;

  /// Mappings for the 7 expressions emitted by `trpakov/vit-face-expression`.
  static const List<MoodDescriptor> aiExpressions = [
    MoodDescriptor(
      name: 'Angry',
      emoji: '😠',
      genres: ['Rock', 'Energetic'],
      tagline: 'Channel intense energy into bold music',
      gradientColors: [Color(0xFFA0460A), Color(0xFF4A2008)],
      mappedMood: 'Energetic',
    ),
    MoodDescriptor(
      name: 'Disgust',
      emoji: '😣',
      genres: ['Ambient', 'Calm'],
      tagline: 'Reset with soothing ambient tracks',
      gradientColors: [Color(0xFF1E6B3A), Color(0xFF0F2F22)],
      mappedMood: 'Relaxed',
    ),
    MoodDescriptor(
      name: 'Fear',
      emoji: '😨',
      genres: ['Ambient', 'Lo-fi'],
      tagline: 'Steady your pace with gentle sounds',
      gradientColors: [Color(0xFF1E6B3A), Color(0xFF0F2F22)],
      mappedMood: 'Relaxed',
    ),
    MoodDescriptor(
      name: 'Neutral',
      emoji: '🎧',
      genres: ['Chill', 'Lo-fi'],
      tagline: 'Balanced tracks for a calm mind',
      gradientColors: [Color(0xFF5A2DB0), Color(0xFF26164F)],
      mappedMood: 'Chill',
    ),
    MoodDescriptor(
      name: 'Surprise',
      emoji: '✨',
      genres: ['Discovery', 'Energetic'],
      tagline: 'Fresh discoveries to match the spark',
      gradientColors: [Color(0xFFA0206A), Color(0xFF4A1038)],
      mappedMood: 'Energetic',
    ),
  ];

  static MoodDescriptor forName(String name) {
    final lower = name.trim().toLowerCase();
    for (final item in [...manualMoods, ...aiExpressions]) {
      if (item.name.toLowerCase() == lower) return item;
    }
    return manualMoods[5]; // Chill fallback
  }
}

/// Local asset paths.
class AppAssets {
  AppAssets._();

  static const String splashLogoSvg = 'assets/images/splash_logo.svg';
  static const String splashWavesSvg = 'assets/images/splash_waves.svg';

  /// Path where the trained FER-2013 / facial emotion TFLite model should be placed.
  static const String emotionModelPath = 'assets/models/emotion_model.tflite';
  static const String emotionLabelsPath = 'assets/models/emotion_labels.txt';
}

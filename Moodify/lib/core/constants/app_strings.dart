/// Centralized UI strings and labels.
class AppStrings {
  AppStrings._();

  static const String appName = 'Moodify';
  static const String tagline = 'Feel Your Mood\nPlay Your Music';

  // Auth
  static const String welcomeBack = 'Welcome Back 👋';
  static const String loginSubtitle = 'Login to continue';
  static const String createAccount = 'Create Account';
  static const String signupSubtitle = 'Join Moodify today!';
  static const String emailHint = 'Email Address';
  static const String passwordHint = 'Password';
  static const String fullNameHint = 'Full Name';
  static const String signIn = 'Sign In';
  static const String signUp = 'Sign Up';
  static const String forgotPassword = 'Forgot Password?';
  static const String noAccountPrompt = "Don't have an account? ";
  static const String hasAccountPrompt = 'Already have an account? ';

  // Home & Navigation
  static const String homeSubtitle = "Let's find your mood music!";
  static const String searchHint = 'Search songs, artists...';
  static const String detectEmotionTitle = 'Detect Your\nEmotion';
  static const String openCamera = 'Open Camera';
  static const String moodCategories = 'Mood Categories';
  static const String trendingForYou = 'Popular on YouTube Music';
  static const String seeAll = 'See all ›';

  // Emotion
  static const String modelMissingNotice =
      'TFLite facial emotion model (assets/models/emotion_model.tflite) is not bundled yet. '
      'You can still select your mood manually below or add the model file to enable on-device AI inference.';
}

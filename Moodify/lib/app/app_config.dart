import 'package:flutter/foundation.dart';

/// Application-wide runtime configuration.
class AppConfig {
  AppConfig._();

  static const String appName = 'Moodify';

  /// Override at build time with:
  /// `--dart-define=API_BASE_URL=https://your-backend.example.com/api`
  static const String _envBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// Default base URL uses `10.0.2.2` on Android emulators so it reaches
  /// the host machine's `localhost` NestJS server.
  static String get defaultBaseUrl {
    if (_envBaseUrl.isNotEmpty) return _envBaseUrl;
    if (kIsWeb) return 'http://localhost:3000/api';
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:3000/api';
    }
    return 'http://localhost:3000/api';
  }
}

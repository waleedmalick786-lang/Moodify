import 'package:go_router/go_router.dart';

import '../features/auth/providers/auth_provider.dart';
import '../features/auth/screens/login_screen.dart';
import '../features/auth/screens/signup_screen.dart';
import '../features/auth/screens/splash_screen.dart';
import '../features/emotion/screens/camera_screen.dart';
import '../features/emotion/screens/emotion_result_screen.dart';
import '../features/home/screens/home_screen.dart';
import '../features/library/screens/create_playlist_screen.dart';
import '../features/library/screens/library_screen.dart';
import '../features/library/screens/playlists_screen.dart';
import '../features/music/screens/now_playing_screen.dart';
import '../features/music/screens/queue_screen.dart';
import '../features/music/screens/recommendations_screen.dart';
import '../features/profile/screens/profile_screen.dart';
import '../features/profile/screens/settings_screen.dart';
import '../features/search/screens/search_screen.dart';

/// Centralized GoRouter configuration with auth route protection.
GoRouter createAppRouter(AuthProvider authProvider) {
  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: authProvider,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      final status = authProvider.status;

      if (loc == '/splash') return null;

      final isAuthRoute = loc == '/login' || loc == '/signup';
      if (status == AuthStatus.unauthenticated && !isAuthRoute) {
        return '/login';
      }
      if (status == AuthStatus.authenticated && isAuthRoute) {
        return '/home';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (_, _) => const SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (_, _) => const LoginScreen(),
      ),
      GoRoute(
        path: '/signup',
        builder: (_, _) => const SignupScreen(),
      ),
      GoRoute(
        path: '/home',
        builder: (_, _) => const HomeScreen(),
      ),
      GoRoute(
        path: '/search',
        builder: (_, _) => const SearchScreen(),
      ),
      GoRoute(
        path: '/camera',
        builder: (_, _) => const CameraScreen(),
      ),
      GoRoute(
        path: '/emotion-result',
        builder: (_, _) => const EmotionResultScreen(),
      ),
      GoRoute(
        path: '/recommendations',
        builder: (_, state) => RecommendationsScreen(
          moodOverride: state.uri.queryParameters['mood'],
        ),
      ),
      GoRoute(
        path: '/now-playing',
        builder: (_, _) => const NowPlayingScreen(),
      ),
      GoRoute(
        path: '/queue',
        builder: (_, _) => const QueueScreen(),
      ),
      GoRoute(
        path: '/library',
        builder: (_, state) => LibraryScreen(
          initialTab:
              int.tryParse(state.uri.queryParameters['tab'] ?? '') ?? 0,
        ),
      ),
      GoRoute(
        path: '/playlists',
        builder: (_, state) => PlaylistsScreen(
          initialPlaylistId: state.uri.queryParameters['id'],
        ),
      ),
      GoRoute(
        path: '/create-playlist',
        builder: (_, _) => const CreatePlaylistScreen(),
      ),
      GoRoute(
        path: '/profile',
        builder: (_, _) => const ProfileScreen(),
      ),
      GoRoute(
        path: '/settings',
        builder: (_, _) => const SettingsScreen(),
      ),
    ],
  );
}

# MOODIFY — Emotion-Based Music Player

A Flutter Android & Web application for **MOODIFY**, combining facial emotion detection (TensorFlow Lite), mood-based music recommendations, and Audius music streaming through a NestJS REST backend.

## Features & Screens (14 Primary Screens)

1. **Splash Screen** — Initializes services, checks JWT session, routes to Login or Home.
2. **Login Screen** — Email/password validation, `/api/auth/login`, secure JWT storage.
3. **Sign Up Screen** — User registration via `/api/auth/register`.
4. **Home Screen** — User greeting, search bar, "Detect Your Emotion" banner, 6 mood category tiles, trending tracks, synchronized mini-player, and bottom navigation.
5. **Camera Screen** — Front-camera preview, flash toggle, camera flip, capture, error/permission handling, and manual mood fallback.
6. **Emotion Result Screen** — Displays predicted emotion & confidence (clearly distinguishing AI-detected vs. manually selected moods), retry, and manual mood correction.
7. **Mood Recommendations Screen** — Fetches mood-matched songs from `/api/moods/:mood/songs` with artwork, playback, and favourites.
8. **Now Playing Screen** — Circular glowing artwork, seek bar, play/pause/next/previous, shuffle/repeat, favourite toggle, add-to-playlist, and Up Next preview.
9. **Queue Screen** — Reorderable queue (`ReorderableListView`), remove track, clear queue, synchronized with `just_audio`.
10. **Library Screen** — Liked songs, playlists, and listening history fetched from backend.
11. **Playlists Screen** — View playlists, open playlist details, play all, remove songs, delete playlists.
12. **Create Playlist Screen** — Create new playlists with name, description, and optional cover artwork URL.
13. **Profile Screen** — Authenticated user details, library stats, recent history, settings access, and logout.
14. **Settings Screen** — Persisted preferences (dark mode, notifications), configurable backend base URL, and privacy/about info.
*(Plus dedicated **Search Screen** for the Search navigation tab.)*

## Prerequisites

- **Flutter SDK**: 3.50.3+ (`D:\flutter\bin` added to `PATH`)
- **NestJS Backend**: Running and reachable from the device/emulator
- **Android Build Tools** (for APK generation): Android Studio + Android SDK (`flutter doctor --android-licenses`)

## Running the Project

```bash
cd "D:\P&D computing\Moodify"
flutter pub get
flutter run
```

### Configuring the Backend Base URL

- **Android Emulator default**: `http://10.0.2.2:3000/api`
- **Web / Desktop default**: `http://localhost:3000/api`
- **Build-time override**:
  ```bash
  flutter run --dart-define=API_BASE_URL=https://your-api.example.com/api
  ```
- **Runtime override**: Open **Profile → Settings → Backend Server** in the app and save your URL.

## Adding the TensorFlow Lite Emotion Model

On-device inference is implemented in `lib/features/emotion/services/emotion_classifier_service.dart`.

1. Place your trained `.tflite` facial emotion classification model at:
   ```
   assets/models/emotion_model.tflite
   ```
2. *(Optional)* Place a newline-separated labels file at:
   ```
   assets/models/emotion_labels.txt
   ```
   Default label order assumes FER-2013: `Angry, Disgust, Fear, Happy, Sad, Surprise, Neutral`.
3. If the model file is not present, the app explicitly notifies the user and offers manual mood selection without fabricating AI predictions.

## Building the Android APK

Once Android Studio / Android SDK is installed and `flutter doctor` shows `[√] Android toolchain`:

```bash
flutter build apk --release
```

The generated APK will be at `build/app/outputs/flutter-apk/app-release.apk`.

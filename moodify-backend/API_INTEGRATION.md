# MOODIFY — Frontend & Backend API Integration Contract

Base URL:
- Android Emulator: `http://10.0.2.2:3000/api`
- Local Web/Desktop: `http://localhost:3000/api`
- Physical Phone (same Wi-Fi): `http://<PC_IP>:3000/api`

All responses use a consistent JSON envelope:
- Success: `{ "success": true, "message": "...", "data": { ... } }`
- Error: `{ "success": false, "message": "...", "error": { ... } }`

## Endpoints

### 1. Health
- `GET /api/health` (Public)

### 2. Authentication
- `POST /api/auth/register` (Public) — Body: `{ name, email, password }` → `201` `{ accessToken, token, user }`
- `POST /api/auth/login` (Public) — Body: `{ email, password }` → `200` `{ accessToken, token, user }`
- `GET /api/auth/me` (JWT) → `200` `{ user }`

### 3. Moods & Emotions
- `GET /api/moods` (Public) → `200` `{ moods: [...] }`
- `POST /api/emotions/detect` (JWT, `multipart/form-data` field `file`) → runs local Hugging Face `trpakov/vit-face-expression` in memory, logs to `emotion_logs`, returns `{ logId, expression, moodCategory, confidence, allScores }`
- `POST /api/emotions` (JWT) — Body: `{ emotion, confidence?, source }`
- `GET /api/emotions/history` (JWT) → `200` `{ history, page, limit, total }`

### 4. Recommendations (Method A & Method B)
- `POST /api/recommendations` (JWT)
  - Manual: `{ "source": "manual", "mood": "Happy" }`
  - Face: `{ "source": "face", "emotion": "happy", "confidence": 0.96 }`
  - Response: `{ source, mood|emotion, confidence?, keywords, songs: [{ youtubeVideoId, title, artist, thumbnailUrl, duration, videoUrl, source: "youtube", downloadAllowed: false }] }`

### 5. Music Search
- `GET /api/music/search?q=<query>` (JWT) → `200` `{ songs: [...] }`

### 6. Personal Library & Streaming
- `GET /api/library` or `GET /api/library?mood=Happy` (JWT) → `200` `{ mood, items: [...] }`
- `POST /api/library/download` (JWT) — Body: `{ audioUrl, title, artist, moodCategory, licenseType }` (rejects YouTube URLs with `403`, downloads authorized audio to local storage, saves `songs` + `user_library` in transaction)
- `GET /api/library/:libraryId/stream` (JWT) → streams local audio with `200` / `206 Partial Content` Range support

### 7. Listening History
- `POST /api/history` (JWT) — Body: `{ songId, durationPlayed }`
- `GET /api/history?page=1&limit=20` (JWT)

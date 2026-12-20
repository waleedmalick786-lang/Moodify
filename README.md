# MOODIFY — Emotion-Based Music Player

Full-stack Emotion-Based Music Recommendation & Personal Library application.

## Repository Structure
- `Moodify/` — Flutter mobile client (Android)
- `moodify-backend/` — Node.js, Express 5, TypeScript & PostgreSQL API (`trpakov/vit-face-expression` + YouTube Data API v3 + Internet Archive Creative Commons fallback)

## Local Setup (Safe Defaults)
1. Copy `moodify-backend/.env.example` to `moodify-backend/.env` and fill in your own PostgreSQL connection string, `JWT_SECRET`, and `YOUTUBE_API_KEY`.
2. Start the backend (`npm install && npm run build && npm run start:prod` inside `moodify-backend/`).
3. Configure Android release signing in `Moodify/android/key.properties` if building signed APKs.
4. Run Flutter with `--dart-define=API_BASE_URL=http://<YOUR_BACKEND_HOST>:3000/api`.

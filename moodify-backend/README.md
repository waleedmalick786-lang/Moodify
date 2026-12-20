# MOODIFY — Node.js + Express.js + PostgreSQL Backend

Backend REST API for **MOODIFY — Emotion-Based Music Recommendation App**, built with **Node.js**, **Express.js**, **PostgreSQL (`pg`)**, **JWT**, **bcryptjs**, **YouTube Data API v3**, and local **Hugging Face `trpakov/vit-face-expression`** inference.

## Architecture & Stack

- **Runtime**: Node.js + TypeScript (`tsx`)
- **Framework**: Express.js (`helmet`, `cors`, `express-rate-limit`, `multer`)
- **Database**: PostgreSQL with parameterized SQL (`pg` connection pool + SQL migrations in `migrations/001_init.sql`)
- **Auth**: JWT (`jsonwebtoken`) + `bcryptjs`
- **AI Model**: Local Hugging Face `trpakov/vit-face-expression` (`@huggingface/transformers`)
- **Music Discovery**: YouTube Data API v3 (`YOUTUBE_API_KEY`)
- **Swagger Docs**: `http://localhost:3000/api/docs`

## Setup & Startup (Windows)

1. **Install dependencies**:
   ```powershell
   cd "D:\P&D computing\moodify-backend"
   npm install
   ```
2. **Configure `.env`**:
   Copy `.env.example` to `.env` and set `DATABASE_URL`, `JWT_SECRET`, and `YOUTUBE_API_KEY`.
3. **Run PostgreSQL Migration**:
   ```powershell
   psql -h 127.0.0.1 -U postgres -d moodify -f migrations/001_init.sql
   ```
4. **Start Backend**:
   ```powershell
   npm run start
   ```
5. **Build & Test**:
   ```powershell
   node node_modules/typescript/bin/tsc
   node node_modules/jest/bin/jest.js
   ```

See [API_INTEGRATION.md](API_INTEGRATION.md) for the complete request/response contract.

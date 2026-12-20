# Moodify Zero-Cost Deployment Guide

This guide explains the verified **$0-cost hosting options** for moving the Moodify Express + PostgreSQL + Hugging Face `trpakov/vit-face-expression` + YouTube Data API v3 backend off your laptop.

## Measured Resource Footprint (Observed)

- **Express + PostgreSQL client idle RSS:** `~49 MB`
- **Hugging Face `trpakov/vit-face-expression` (`onnx/model.onnx` = 327.6 MB) during inference RSS:** `~444 MB`
- **Database schema (`migrations/001_init.sql`):** 8 tables, auto-applied non-destructively at server startup.

---

## Option A — Strictly $0, No Credit Card Required (Neon PostgreSQL + Render Free Web Service)

### 1. Free PostgreSQL Database: Neon (`$0`, No Credit Card, Never Expires)
Unlike Render's free Postgres (which **expires after 30 days**), **Neon Free Tier** gives `1 GB` storage and `100 CU-hours/month` with **no credit card** and **no 30-day expiry** (idle compute suspends after 5 min and wakes automatically).

1. Create a free account at <https://neon.tech> and create project **moodify**.
2. Copy the PostgreSQL connection string (`postgresql://...sslmode=require`).
3. Put it in `DATABASE_URL` (the backend `src/db/pool.ts` automatically enables SSL for non-localhost URLs and runs `migrations/001_init.sql` on first boot).

### 2. Free Backend Host: Render (`$0`, No Credit Card)
1. Push `moodify-backend/` to a GitHub repository (`.gitignore` already excludes `.env`, `node_modules/`, `dist/`, and `storage/`).
2. On <https://render.com>, click **New + -> Blueprint** (uses `render.yaml`) or **Web Service** targeting the repo.
3. Set Environment Variables (`DATABASE_URL`, `JWT_SECRET`, `YOUTUBE_API_KEY`, `NODE_ENV=production`).
4. Deploy and copy your public HTTPS URL (e.g. `https://moodify-backend.onrender.com`), then append `/api` for the Flutter build:
   ```powershell
   flutter build apk --release --dart-define=API_BASE_URL=https://moodify-backend.onrender.com/api
   ```

### Honest Limitations of Render Free Tier (`$0`, No Card)
- **512 MB RAM ceiling vs 444 MB ViT footprint:** Authentication, YouTube recommendations, playlists, favorites, and history run comfortably in ~50 MB RAM, **but** running `trpakov/vit-face-expression` (`444 MB` RSS) inside a `512 MB` container leaves minimal headroom and risks out-of-memory restarts under concurrent uploads.
- **Cold starts & ephemeral disk:** Container sleeps after **15 minutes** idle (~50–60s first wake time), re-downloads the 327 MB ONNX weights after restarts, and wipes local `storage/audio` files on sleep/redeploy.

---

## Option B — $0/Month Full-Capacity Always-On Alternative (Oracle Cloud Always Free, Card for Verification Only)

If you have a debit/credit card strictly for **zero-charge identity verification**:
- **Oracle Cloud Always Free Ampere A1 VM** provides **up to 4 ARM OCPUs, 24 GB RAM, and 200 GB persistent block storage at $0/month** with no sleep.
- Deploy via Docker (`Dockerfile` in this directory) + local PostgreSQL or Neon PostgreSQL, giving full RAM for `trpakov/vit-face-expression` and persistent disk for `storage/audio`.

---

## Option C — Zero-Cost Temporary Public HTTPS Demo URL (Cloudflare Quick Tunnel, No Card)

When your laptop is switched on for a university demo without configuring a cloud server yet:
```powershell
cloudflared tunnel --url http://localhost:3000
```
Point the phone or `Settings -> Backend Server` to `https://<generated-subdomain>.trycloudflare.com/api`. (URL changes each restart unless using a free Cloudflare account + domain Named Tunnel, and still depends on your laptop running.)

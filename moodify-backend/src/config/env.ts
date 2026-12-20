import dotenv from 'dotenv';
import * as path from 'path';

export const resolvedEnvPath = path.resolve(__dirname, '../../.env');
dotenv.config({ path: resolvedEnvPath });

function requireEnv(key: string): string {
  const val = process.env[key]?.trim();
  if (!val) {
    throw new Error(`Missing required environment variable: ${key}`);
  }
  return val;
}

const isVercelRuntime = Boolean(process.env.VERCEL);

export const env = {
  port: parseInt(process.env.PORT ?? '3000', 10),
  nodeEnv: process.env.NODE_ENV ?? 'development',
  isVercel: isVercelRuntime,
  databaseUrl: requireEnv('DATABASE_URL'),
  jwtSecret: (() => {
    const secret = requireEnv('JWT_SECRET');
    if (secret.length < 16) {
      throw new Error('JWT_SECRET must be at least 16 characters long.');
    }
    return secret;
  })(),
  jwtExpiresIn: process.env.JWT_EXPIRES_IN ?? '7d',
  youtubeApiKey: process.env.YOUTUBE_API_KEY?.trim() ?? '',
  audioStoragePath: process.env.AUDIO_STORAGE_PATH?.trim()
    ? path.resolve(process.cwd(), process.env.AUDIO_STORAGE_PATH.trim())
    : isVercelRuntime
      ? path.posix.resolve('/tmp/moodify-audio')
      : path.resolve(process.cwd(), './storage/audio'),
  allowedAudioHosts: (process.env.ALLOWED_AUDIO_HOSTS ?? '')
    .split(',')
    .map((h) => h.trim().toLowerCase())
    .filter(Boolean),
  huggingfaceVitModel:
    process.env.HUGGINGFACE_VIT_MODEL?.trim() ?? 'trpakov/vit-face-expression',
  hfCacheDir:
    process.env.HF_CACHE_DIR?.trim() ||
    (isVercelRuntime ? '/tmp/hf-cache' : ''),
  localAiServiceUrl:
    process.env.LOCAL_AI_SERVICE_URL?.trim() ??
    'http://localhost:3000/api/emotions/detect',
  corsOrigins: (process.env.CORS_ORIGINS ?? '')
    .split(',')
    .map((o) => o.trim())
    .filter(Boolean),
};

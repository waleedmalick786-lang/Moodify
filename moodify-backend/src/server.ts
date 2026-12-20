import { createApp } from './app';
import { env } from './config/env';
import { runMigrations } from './db/migrate';
import { pool } from './db/pool';

async function start() {
  await runMigrations();
  const app = createApp();
  const server = app.listen(env.port, () => {
    console.log(
      `Moodify Express API listening on http://localhost:${env.port}/api`,
    );
  });

  let shuttingDown = false;
  const shutdown = async (signal: string) => {
    if (shuttingDown) return;
    shuttingDown = true;
    console.log(`[Moodify Server] Received ${signal}, shutting down cleanly...`);
    const forceTimer = setTimeout(() => process.exit(1), 8000);
    forceTimer.unref();

    await new Promise<void>((resolve) => {
      server.close(() => resolve());
    });
    await pool.end().catch(() => undefined);
    process.exit(0);
  };

  process.on('SIGINT', () => void shutdown('SIGINT'));
  process.on('SIGTERM', () => void shutdown('SIGTERM'));
  process.on('unhandledRejection', (reason) => {
    console.error('[UnhandledRejection]', reason instanceof Error ? reason.message : reason);
  });
  process.on('uncaughtException', (err) => {
    console.error('[UncaughtException]', err.message);
    void shutdown('uncaughtException');
  });
}

void start();

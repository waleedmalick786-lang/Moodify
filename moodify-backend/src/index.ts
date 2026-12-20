import { createApp } from './app';
import { env } from './config/env';

const app = createApp();

// Local direct execution only; Vercel manages HTTP routing and local `server.ts` runs migrations on startup.
if (
  !env.isVercel &&
  env.nodeEnv !== 'test' &&
  typeof require !== 'undefined' &&
  require.main === module
) {
  app.listen(env.port, () => {
    console.log(
      `Moodify Express API listening on http://localhost:${env.port}/api`,
    );
  });
}

export default app;

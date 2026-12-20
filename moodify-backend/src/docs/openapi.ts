export const openApiSpec = {
  openapi: '3.0.3',
  info: {
    title: 'MOODIFY — Express.js + PostgreSQL API',
    version: '1.1.0',
    description:
      'Emotion-Based Music Recommendation & Personal Library REST API (YouTube Data API v3 with Caching + Internet Archive CC Fallback + Local Hugging Face trpakov/vit-face-expression)',
  },
  servers: [{ url: '/api' }],
  components: {
    securitySchemes: {
      bearerAuth: {
        type: 'http',
        scheme: 'bearer',
        bearerFormat: 'JWT',
      },
    },
  },
  paths: {
    '/health': {
      get: { summary: 'Health & PostgreSQL connectivity check', responses: { 200: { description: 'OK' }, 503: { description: 'Degraded' } } },
    },
    '/auth/register': {
      post: {
        summary: 'Register user',
        responses: { 201: { description: 'Created' }, 409: { description: 'Conflict' } },
      },
    },
    '/auth/login': {
      post: {
        summary: 'Login user',
        responses: { 200: { description: 'JWT issued' }, 401: { description: 'Unauthorized' } },
      },
    },
    '/auth/me': {
      get: {
        summary: 'Get authenticated user profile',
        security: [{ bearerAuth: [] }],
        responses: { 200: { description: 'Profile' }, 401: { description: 'Unauthorized' } },
      },
    },
    '/users/profile': {
      patch: {
        summary: 'Update authenticated user profile name',
        security: [{ bearerAuth: [] }],
        responses: { 200: { description: 'Updated' } },
      },
    },
    '/users/stats': {
      get: {
        summary: 'Get real aggregated listening, mood, playlist & library statistics',
        security: [{ bearerAuth: [] }],
        responses: { 200: { description: 'Stats' } },
      },
    },
    '/users/preferences': {
      get: {
        summary: 'Get user preferences',
        security: [{ bearerAuth: [] }],
        responses: { 200: { description: 'Preferences' } },
      },
      patch: {
        summary: 'Update user preferences',
        security: [{ bearerAuth: [] }],
        responses: { 200: { description: 'Updated' } },
      },
    },
    '/moods': {
      get: { summary: 'List supported Moodify categories', responses: { 200: { description: 'OK' } } },
    },
    '/moods/{mood}/songs': {
      get: {
        summary: 'Get mood recommendations for a mood path parameter',
        security: [{ bearerAuth: [] }],
        responses: { 200: { description: 'Songs retrieved' } },
      },
    },
    '/emotions/detect': {
      post: {
        summary: 'Run local ViT (trpakov/vit-face-expression) on in-memory face image',
        security: [{ bearerAuth: [] }],
        responses: { 201: { description: 'Emotion detected & logged' } },
      },
    },
    '/emotions': {
      post: {
        summary: 'Log emotion result',
        security: [{ bearerAuth: [] }],
        responses: { 201: { description: 'Logged' } },
      },
    },
    '/emotions/history': {
      get: {
        summary: 'Get user emotion logs (paginated)',
        security: [{ bearerAuth: [] }],
        responses: { 200: { description: 'History' } },
      },
    },
    '/recommendations': {
      post: {
        summary: 'Get YouTube + Archive recommendations (Method A manual or Method B face)',
        security: [{ bearerAuth: [] }],
        responses: { 200: { description: 'Recommendations' } },
      },
    },
    '/music/trending': {
      get: {
        summary: 'Get official YouTube Music trending chart + Archive tracks',
        security: [{ bearerAuth: [] }],
        responses: { 200: { description: 'Trending tracks' } },
      },
    },
    '/music/search': {
      get: {
        summary: 'Search library, YouTube Data API v3, and Internet Archive',
        security: [{ bearerAuth: [] }],
        responses: { 200: { description: 'Search results' } },
      },
    },
    '/music/playable': {
      get: {
        summary: 'Fetch playable Internet Archive CC audio tracks',
        security: [{ bearerAuth: [] }],
        responses: { 200: { description: 'Playable CC tracks' } },
      },
    },
    '/music/{id}': {
      get: {
        summary: 'Fetch song metadata and YouTube embeddability eligibility',
        security: [{ bearerAuth: [] }],
        responses: { 200: { description: 'Track metadata' }, 404: { description: 'Not found' } },
      },
    },
    '/music/{id}/stream': {
      get: {
        summary: 'Resolve authorized audio stream URL (rejects YouTube extraction)',
        security: [{ bearerAuth: [] }],
        responses: { 200: { description: 'Stream URL' }, 400: { description: 'YouTube embed required' } },
      },
    },
    '/library': {
      get: {
        summary: 'Get user library (optional ?mood=Happy filter)',
        security: [{ bearerAuth: [] }],
        responses: { 200: { description: 'Library items' } },
      },
    },
    '/library/save-played': {
      post: {
        summary: 'Record genuine playback start into user_library and listening_history',
        security: [{ bearerAuth: [] }],
        responses: { 200: { description: 'Saved' } },
      },
    },
    '/library/download': {
      post: {
        summary: 'Download authorized royalty-free/licensed audio to personal library',
        security: [{ bearerAuth: [] }],
        responses: { 201: { description: 'Downloaded' }, 403: { description: 'Unauthorized source' } },
      },
    },
    '/library/{libraryId}/stream': {
      get: {
        summary: 'Stream saved local audio file with HTTP Range support',
        security: [{ bearerAuth: [] }],
        responses: { 200: { description: 'Audio stream' }, 206: { description: 'Partial content' } },
      },
    },
    '/library/{id}': {
      delete: {
        summary: 'Remove song from user library',
        security: [{ bearerAuth: [] }],
        responses: { 200: { description: 'Removed' } },
      },
    },
    '/favorites': {
      get: {
        summary: 'Get user favourites',
        security: [{ bearerAuth: [] }],
        responses: { 200: { description: 'Favourites' } },
      },
    },
    '/favorites/{songId}': {
      post: {
        summary: 'Add song to favourites',
        security: [{ bearerAuth: [] }],
        responses: { 201: { description: 'Added' }, 409: { description: 'Duplicate' } },
      },
      delete: {
        summary: 'Remove song from favourites',
        security: [{ bearerAuth: [] }],
        responses: { 200: { description: 'Removed' } },
      },
    },
    '/playlists': {
      get: {
        summary: 'Get user playlists with ordered tracks',
        security: [{ bearerAuth: [] }],
        responses: { 200: { description: 'Playlists' } },
      },
      post: {
        summary: 'Create playlist',
        security: [{ bearerAuth: [] }],
        responses: { 201: { description: 'Created' } },
      },
    },
    '/playlists/{id}': {
      get: { summary: 'Get playlist details', security: [{ bearerAuth: [] }], responses: { 200: { description: 'OK' } } },
      patch: { summary: 'Update playlist metadata', security: [{ bearerAuth: [] }], responses: { 200: { description: 'Updated' } } },
      delete: { summary: 'Delete playlist', security: [{ bearerAuth: [] }], responses: { 200: { description: 'Deleted' } } },
    },
    '/playlists/{id}/songs': {
      post: { summary: 'Add song to playlist', security: [{ bearerAuth: [] }], responses: { 201: { description: 'Added' } } },
    },
    '/playlists/{id}/songs/{songId}': {
      delete: { summary: 'Remove song from playlist', security: [{ bearerAuth: [] }], responses: { 200: { description: 'Removed' } } },
    },
    '/playlists/{id}/reorder': {
      patch: { summary: 'Reorder songs inside playlist', security: [{ bearerAuth: [] }], responses: { 200: { description: 'Reordered' } } },
    },
    '/history': {
      get: {
        summary: 'Get listening history (paginated)',
        security: [{ bearerAuth: [] }],
        responses: { 200: { description: 'OK' } },
      },
      post: {
        summary: 'Record listening history or playback duration progress',
        security: [{ bearerAuth: [] }],
        responses: { 201: { description: 'Recorded' } },
      },
    },
  },
};

import { AppError } from '../middleware/error.middleware';

export type YoutubeDiscoveryOrigin =
  | 'fresh'
  | 'cached'
  | 'stale_cache'
  | 'unavailable';

export interface MusicDiscoveryStatus {
  youtubeAvailable: boolean;
  youtubeStatus: YoutubeDiscoveryOrigin;
  youtubeErrorReason?: string;
  warning?: string;
}

/**
 * Formats a clear, user-facing notice when YouTube Data API fails or returns
 * stale cache while Internet Archive / local library results remain available.
 */
export function buildYoutubeUnavailableStatus(
  reason: unknown,
): MusicDiscoveryStatus {
  const detail =
    reason instanceof AppError && reason.message.trim().length > 0
      ? reason.message.trim().replace(/\.+$/, '')
      : 'YouTube Data API is currently unreachable';
  const googleReason =
    reason instanceof AppError && typeof reason.details?.googleReason === 'string'
      ? reason.details.googleReason
      : undefined;

  return {
    youtubeAvailable: false,
    youtubeStatus: 'unavailable',
    ...(googleReason ? { youtubeErrorReason: googleReason } : {}),
    warning: `YouTube discovery is temporarily unavailable (${detail}). Showing available in-app audio tracks.`,
  };
}

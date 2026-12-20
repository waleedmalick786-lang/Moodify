import { env } from '../config/env';
import { AppError } from '../middleware/error.middleware';
import type { YoutubeDiscoveryOrigin } from '../utils/musicFallback';

export interface YoutubeSongResult {
  id: string;
  youtubeVideoId: string;
  title: string;
  artist: string;
  thumbnailUrl: string | null;
  artworkUrl: string | null;
  duration: number;
  videoUrl: string;
  source: 'youtube';
  downloadAllowed: false;
  embeddable: boolean;
  embedRestrictionReason?: string;
  discoveryOrigin?: 'youtube_fresh' | 'youtube_cached' | 'youtube_stale_cache';
}

export interface YoutubeResultMeta {
  origin: YoutubeDiscoveryOrigin;
  cached: boolean;
  stale: boolean;
  cacheAgeSeconds?: number;
  googleReason?: string;
  warning?: string;
}

export const YOUTUBE_RESULT_META = Symbol('YOUTUBE_RESULT_META');

export function getYoutubeResultMeta(
  songs: YoutubeSongResult[],
): YoutubeResultMeta | undefined {
  return (songs as unknown as Record<symbol, YoutubeResultMeta | undefined>)[
    YOUTUBE_RESULT_META
  ];
}

function attachYoutubeResultMeta(
  songs: YoutubeSongResult[],
  meta: YoutubeResultMeta,
): YoutubeSongResult[] {
  const discoveryOrigin =
    meta.origin === 'stale_cache'
      ? 'youtube_stale_cache'
      : meta.origin === 'cached'
        ? 'youtube_cached'
        : 'youtube_fresh';

  const tagged = songs.map((s) => ({
    ...s,
    discoveryOrigin,
  })) as YoutubeSongResult[];

  Object.defineProperty(tagged, YOUTUBE_RESULT_META, {
    value: meta,
    enumerable: false,
    configurable: true,
  });
  return tagged;
}

interface YoutubeCacheEntry {
  items: YoutubeSongResult[];
  cachedAt: number;
  freshUntil: number;
  staleUntil: number;
}

interface YoutubeSearchItem {
  id?: { videoId?: string };
  snippet?: {
    title?: string;
    channelTitle?: string;
    thumbnails?: {
      high?: { url?: string };
      medium?: { url?: string };
      default?: { url?: string };
    };
  };
}

interface YoutubeVideoItem {
  id?: string;
  contentDetails?: {
    duration?: string;
    contentRating?: { ytRating?: string };
    regionRestriction?: {
      allowed?: string[];
      blocked?: string[];
    };
  };
  status?: {
    embeddable?: boolean;
    privacyStatus?: string;
    uploadStatus?: string;
  };
}

interface ParsedGoogleError {
  httpStatus: number;
  googleReason: string;
  code: string;
  userMessage: string;
  isQuotaOrRateLimit: boolean;
}

export class YoutubeService {
  private static readonly BASE_URL = 'https://www.googleapis.com/youtube/v3';
  private static readonly SEARCH_FRESH_TTL_MS = 45 * 60 * 1000; // 45 min
  private static readonly TRENDING_FRESH_TTL_MS = 30 * 60 * 1000; // 30 min
  private static readonly STALE_RETENTION_MS = 24 * 60 * 60 * 1000; // 24 hours
  private static readonly VIDEO_DETAIL_TTL_MS = 60 * 60 * 1000; // 60 min

  private readonly searchCache = new Map<string, YoutubeCacheEntry>();
  private readonly trendingCache = new Map<string, YoutubeCacheEntry>();
  private readonly videoDetailCache = new Map<
    string,
    {
      expiresAt: number;
      song: YoutubeSongResult | null;
      detail: { duration: number; embeddable: boolean; reason?: string };
    }
  >();
  private readonly inFlightSearches = new Map<
    string,
    Promise<YoutubeSongResult[]>
  >();
  private readonly inFlightTrending = new Map<
    string,
    Promise<YoutubeSongResult[]>
  >();

  get isConfigured(): boolean {
    return env.youtubeApiKey.length > 0;
  }

  clearCaches(): void {
    this.searchCache.clear();
    this.trendingCache.clear();
    this.videoDetailCache.clear();
    this.inFlightSearches.clear();
    this.inFlightTrending.clear();
  }

  /**
   * Searches real music videos using YouTube Data API v3 (`videoCategoryId=10`),
   * with 45-minute fresh in-memory cache, in-flight deduplication, and 24-hour
   * stale cache fallback when Search quota (`search_list`) is exhausted.
   */
  async searchSongs(
    keyword: string,
    maxResults = 12,
    regionCode = 'US',
  ): Promise<YoutubeSongResult[]> {
    const q = keyword.trim().replace(/\s+/g, ' ');
    if (!q) return attachYoutubeResultMeta([], { origin: 'fresh', cached: false, stale: false });

    if (!this.isConfigured) {
      throw new AppError(
        503,
        'YOUTUBE_API_KEY is not configured on the backend server.',
        { code: 'YOUTUBE_API_KEY_MISSING', googleReason: 'missingApiKey' },
      );
    }

    const region = (regionCode || 'US').trim().toUpperCase();
    const cacheKey = `search:${q.toLowerCase()}:${region}:${maxResults}`;
    const now = Date.now();
    const cached = this.searchCache.get(cacheKey);
    if (cached && cached.freshUntil > now && cached.items.length > 0) {
      return attachYoutubeResultMeta(cached.items, {
        origin: 'cached',
        cached: true,
        stale: false,
        cacheAgeSeconds: Math.round((now - cached.cachedAt) / 1000),
      });
    }

    const inFlight = this.inFlightSearches.get(cacheKey);
    if (inFlight) {
      return inFlight;
    }

    const promise = (async (): Promise<YoutubeSongResult[]> => {
      const url = new URL(`${YoutubeService.BASE_URL}/search`);
      url.searchParams.set('part', 'snippet');
      url.searchParams.set('type', 'video');
      url.searchParams.set('videoCategoryId', '10');
      url.searchParams.set('videoEmbeddable', 'true');
      url.searchParams.set('regionCode', region);
      url.searchParams.set('maxResults', String(maxResults));
      url.searchParams.set('q', q);
      url.searchParams.set('key', env.youtubeApiKey);

      try {
        const response = await fetch(url.toString(), {
          signal: AbortSignal.timeout(10000),
        });

        if (!response.ok) {
          const parsedErr = await this.parseYoutubeError(response);
          if (
            parsedErr.isQuotaOrRateLimit &&
            cached &&
            cached.staleUntil > Date.now() &&
            cached.items.length > 0
          ) {
            return attachYoutubeResultMeta(cached.items, {
              origin: 'stale_cache',
              cached: true,
              stale: true,
              cacheAgeSeconds: Math.round((Date.now() - cached.cachedAt) / 1000),
              googleReason: parsedErr.googleReason,
              warning: `YouTube Search limit reached (${parsedErr.googleReason}). Showing recently cached YouTube results alongside in-app audio.`,
            });
          }
          throw new AppError(parsedErr.httpStatus === 400 ? 400 : 503, parsedErr.userMessage, {
            code: parsedErr.code,
            googleReason: parsedErr.googleReason,
            status: parsedErr.httpStatus,
          });
        }

        const payload = (await response.json()) as { items?: YoutubeSearchItem[] };
        const items = Array.isArray(payload.items) ? payload.items : [];
        const videoIds = items
          .map((i) => i.id?.videoId)
          .filter((id): id is string => Boolean(id));

        const videoDetails = await this.fetchVideoDetails(videoIds, region);

        const mapped = items
          .filter((item) => Boolean(item.id?.videoId))
          .map((item) => {
            const videoId = item.id!.videoId!;
            const snippet = item.snippet;
            const details = videoDetails.get(videoId);
            const thumb =
              snippet?.thumbnails?.high?.url ??
              snippet?.thumbnails?.medium?.url ??
              snippet?.thumbnails?.default?.url ??
              null;

            return {
              id: videoId,
              youtubeVideoId: videoId,
              title: this.decodeHtmlEntities(
                snippet?.title?.trim() || 'Untitled Video',
              ),
              artist: this.decodeHtmlEntities(
                snippet?.channelTitle?.trim() || 'YouTube Channel',
              ),
              thumbnailUrl: thumb,
              artworkUrl: thumb,
              duration: details?.duration ?? 0,
              videoUrl: `https://www.youtube.com/watch?v=${videoId}`,
              source: 'youtube' as const,
              downloadAllowed: false as const,
              embeddable: details?.embeddable ?? true,
              ...(details?.reason ? { embedRestrictionReason: details.reason } : {}),
            };
          });

        // Keep embeddable tracks first so in-app embedded player works reliably.
        const sorted = mapped.sort(
          (a, b) => Number(b.embeddable) - Number(a.embeddable),
        );

        // Do NOT cache empty search responses.
        if (sorted.length > 0) {
          const ts = Date.now();
          this.searchCache.set(cacheKey, {
            items: sorted,
            cachedAt: ts,
            freshUntil: ts + YoutubeService.SEARCH_FRESH_TTL_MS,
            staleUntil: ts + YoutubeService.STALE_RETENTION_MS,
          });
        }

        return attachYoutubeResultMeta(sorted, {
          origin: 'fresh',
          cached: false,
          stale: false,
        });
      } catch (err) {
        if (err instanceof AppError) throw err;
        if (
          cached &&
          cached.staleUntil > Date.now() &&
          cached.items.length > 0
        ) {
          return attachYoutubeResultMeta(cached.items, {
            origin: 'stale_cache',
            cached: true,
            stale: true,
            cacheAgeSeconds: Math.round((Date.now() - cached.cachedAt) / 1000),
            googleReason: 'networkError',
            warning:
              'YouTube Data API could not be reached. Showing cached YouTube results.',
          });
        }
        throw new AppError(503, 'Unable to reach YouTube Data API v3 right now.', {
          code: 'YOUTUBE_NETWORK_ERROR',
          googleReason: 'networkError',
        });
      } finally {
        this.inFlightSearches.delete(cacheKey);
      }
    })();

    this.inFlightSearches.set(cacheKey, promise);
    return promise;
  }

  /**
   * Fetches official popular music videos via YouTube Data API v3 chart=mostPopular
   * (1 quota unit) with 30-minute fresh cache + 24-hour stale fallback.
   */
  async getPopularMusicSongs(
    maxResults = 12,
    regionCode = 'US',
  ): Promise<YoutubeSongResult[]> {
    if (!this.isConfigured) {
      throw new AppError(
        503,
        'YOUTUBE_API_KEY is not configured on the backend server.',
        { code: 'YOUTUBE_API_KEY_MISSING', googleReason: 'missingApiKey' },
      );
    }

    const region = (regionCode || 'US').trim().toUpperCase();
    const cacheKey = `trending:${region}:${maxResults}`;
    const now = Date.now();
    const cached = this.trendingCache.get(cacheKey);
    if (cached && cached.freshUntil > now && cached.items.length > 0) {
      return attachYoutubeResultMeta(cached.items, {
        origin: 'cached',
        cached: true,
        stale: false,
        cacheAgeSeconds: Math.round((now - cached.cachedAt) / 1000),
      });
    }

    const inFlight = this.inFlightTrending.get(cacheKey);
    if (inFlight) {
      return inFlight;
    }

    const promise = (async (): Promise<YoutubeSongResult[]> => {
      const url = new URL(`${YoutubeService.BASE_URL}/videos`);
      url.searchParams.set('part', 'snippet,contentDetails,status');
      url.searchParams.set('chart', 'mostPopular');
      url.searchParams.set('videoCategoryId', '10');
      url.searchParams.set('regionCode', region);
      url.searchParams.set('maxResults', String(maxResults));
      url.searchParams.set('key', env.youtubeApiKey);

      try {
        const response = await fetch(url.toString(), {
          signal: AbortSignal.timeout(10000),
        });

        if (!response.ok) {
          const parsedErr = await this.parseYoutubeError(response);
          if (
            parsedErr.isQuotaOrRateLimit &&
            cached &&
            cached.staleUntil > Date.now() &&
            cached.items.length > 0
          ) {
            return attachYoutubeResultMeta(cached.items, {
              origin: 'stale_cache',
              cached: true,
              stale: true,
              cacheAgeSeconds: Math.round((Date.now() - cached.cachedAt) / 1000),
              googleReason: parsedErr.googleReason,
              warning: `YouTube quota temporarily reached (${parsedErr.googleReason}). Showing recently cached YouTube Music charts.`,
            });
          }
          throw new AppError(503, parsedErr.userMessage, {
            code: parsedErr.code,
            googleReason: parsedErr.googleReason,
            status: parsedErr.httpStatus,
          });
        }

        const payload = (await response.json()) as {
          items?: Array<
            YoutubeVideoItem & {
              snippet?: YoutubeSearchItem['snippet'];
            }
          >;
        };
        const items = Array.isArray(payload.items) ? payload.items : [];

        const mapped = items
          .filter((item) => Boolean(item.id))
          .map((item) => {
            const videoId = item.id!;
            const snippet = item.snippet;
            const thumb =
              snippet?.thumbnails?.high?.url ??
              snippet?.thumbnails?.medium?.url ??
              snippet?.thumbnails?.default?.url ??
              null;
            const embedCheck = this.evaluateEmbeddability(item, region);

            return {
              id: videoId,
              youtubeVideoId: videoId,
              title: this.decodeHtmlEntities(
                snippet?.title?.trim() || 'Untitled Video',
              ),
              artist: this.decodeHtmlEntities(
                snippet?.channelTitle?.trim() || 'YouTube Channel',
              ),
              thumbnailUrl: thumb,
              artworkUrl: thumb,
              duration: item.contentDetails?.duration
                ? this.parseIsoDuration(item.contentDetails.duration)
                : 0,
              videoUrl: `https://www.youtube.com/watch?v=${videoId}`,
              source: 'youtube' as const,
              downloadAllowed: false as const,
              embeddable: embedCheck.embeddable,
              ...(embedCheck.reason
                ? { embedRestrictionReason: embedCheck.reason }
                : {}),
            };
          });

        const sorted = mapped.sort(
          (a, b) => Number(b.embeddable) - Number(a.embeddable),
        );

        if (sorted.length > 0) {
          const ts = Date.now();
          this.trendingCache.set(cacheKey, {
            items: sorted,
            cachedAt: ts,
            freshUntil: ts + YoutubeService.TRENDING_FRESH_TTL_MS,
            staleUntil: ts + YoutubeService.STALE_RETENTION_MS,
          });
        }

        return attachYoutubeResultMeta(sorted, {
          origin: 'fresh',
          cached: false,
          stale: false,
        });
      } catch (err) {
        if (err instanceof AppError) throw err;
        if (
          cached &&
          cached.staleUntil > Date.now() &&
          cached.items.length > 0
        ) {
          return attachYoutubeResultMeta(cached.items, {
            origin: 'stale_cache',
            cached: true,
            stale: true,
            cacheAgeSeconds: Math.round((Date.now() - cached.cachedAt) / 1000),
            googleReason: 'networkError',
            warning:
              'YouTube Data API could not be reached. Showing cached YouTube charts.',
          });
        }
        throw new AppError(503, 'Unable to reach YouTube Data API v3 right now.', {
          code: 'YOUTUBE_NETWORK_ERROR',
          googleReason: 'networkError',
        });
      } finally {
        this.inFlightTrending.delete(cacheKey);
      }
    })();

    this.inFlightTrending.set(cacheKey, promise);
    return promise;
  }

  /**
   * Fetches metadata & live embeddability eligibility for a single YouTube video ID
   * using `videos.list` (1 unit) with in-memory caching.
   */
  async getVideoById(
    videoId: string,
    regionCode = 'US',
  ): Promise<YoutubeSongResult | null> {
    const cleanId = videoId.trim();
    if (!cleanId || !this.isConfigured) return null;

    const cached = this.videoDetailCache.get(`${cleanId}:${regionCode}`);
    if (cached && cached.expiresAt > Date.now() && cached.song) {
      return cached.song;
    }

    try {
      const url = new URL(`${YoutubeService.BASE_URL}/videos`);
      url.searchParams.set('part', 'snippet,contentDetails,status');
      url.searchParams.set('id', cleanId);
      url.searchParams.set('key', env.youtubeApiKey);

      const res = await fetch(url.toString(), {
        signal: AbortSignal.timeout(8000),
      });
      if (!res.ok) return null;

      const data = (await res.json()) as {
        items?: Array<YoutubeVideoItem & { snippet?: YoutubeSearchItem['snippet'] }>;
      };
      const item = data.items?.[0];
      if (!item?.id) return null;

      const snippet = item.snippet;
      const thumb =
        snippet?.thumbnails?.high?.url ??
        snippet?.thumbnails?.medium?.url ??
        snippet?.thumbnails?.default?.url ??
        null;
      const embedCheck = this.evaluateEmbeddability(item, regionCode);

      const song: YoutubeSongResult = {
        id: item.id,
        youtubeVideoId: item.id,
        title: this.decodeHtmlEntities(snippet?.title?.trim() || 'Untitled Video'),
        artist: this.decodeHtmlEntities(
          snippet?.channelTitle?.trim() || 'YouTube Channel',
        ),
        thumbnailUrl: thumb,
        artworkUrl: thumb,
        duration: item.contentDetails?.duration
          ? this.parseIsoDuration(item.contentDetails.duration)
          : 0,
        videoUrl: `https://www.youtube.com/watch?v=${item.id}`,
        source: 'youtube',
        downloadAllowed: false,
        embeddable: embedCheck.embeddable,
        ...(embedCheck.reason ? { embedRestrictionReason: embedCheck.reason } : {}),
        discoveryOrigin: 'youtube_fresh',
      };

      this.videoDetailCache.set(`${cleanId}:${regionCode}`, {
        expiresAt: Date.now() + YoutubeService.VIDEO_DETAIL_TTL_MS,
        song,
        detail: {
          duration: song.duration,
          embeddable: song.embeddable,
          reason: song.embedRestrictionReason,
        },
      });
      return song;
    } catch {
      return null;
    }
  }

  private async fetchVideoDetails(
    videoIds: string[],
    regionCode = 'US',
  ): Promise<Map<string, { duration: number; embeddable: boolean; reason?: string }>> {
    const map = new Map<
      string,
      { duration: number; embeddable: boolean; reason?: string }
    >();
    if (videoIds.length === 0 || !this.isConfigured) return map;

    const now = Date.now();
    const missing: string[] = [];
    for (const id of videoIds) {
      const hit = this.videoDetailCache.get(`${id}:${regionCode}`);
      if (hit && hit.expiresAt > now) {
        map.set(id, hit.detail);
      } else {
        missing.push(id);
      }
    }
    if (missing.length === 0) return map;

    try {
      const url = new URL(`${YoutubeService.BASE_URL}/videos`);
      url.searchParams.set('part', 'contentDetails,status');
      url.searchParams.set('id', missing.join(','));
      url.searchParams.set('key', env.youtubeApiKey);

      const res = await fetch(url.toString(), {
        signal: AbortSignal.timeout(8000),
      });
      if (!res.ok) return map;

      const data = (await res.json()) as { items?: YoutubeVideoItem[] };
      for (const item of data.items ?? []) {
        if (item.id) {
          const embedCheck = this.evaluateEmbeddability(item, regionCode);
          const detail = {
            duration: item.contentDetails?.duration
              ? this.parseIsoDuration(item.contentDetails.duration)
              : 0,
            embeddable: embedCheck.embeddable,
            reason: embedCheck.reason,
          };
          map.set(item.id, detail);
          this.videoDetailCache.set(`${item.id}:${regionCode}`, {
            expiresAt: Date.now() + YoutubeService.VIDEO_DETAIL_TTL_MS,
            song: null,
            detail,
          });
        }
      }
    } catch {
      // Best-effort metadata lookup.
    }
    return map;
  }

  private evaluateEmbeddability(
    item: YoutubeVideoItem,
    regionCode: string,
  ): { embeddable: boolean; reason?: string } {
    if (item.status?.embeddable === false) {
      return { embeddable: false, reason: 'Embedding disabled by owner' };
    }
    if (
      item.status?.privacyStatus &&
      item.status.privacyStatus !== 'public'
    ) {
      return {
        embeddable: false,
        reason: `Video is ${item.status.privacyStatus}`,
      };
    }
    if (item.contentDetails?.contentRating?.ytRating === 'ytAgeRestricted') {
      return {
        embeddable: false,
        reason: 'Age-restricted on YouTube (open in YouTube app)',
      };
    }
    const rr = item.contentDetails?.regionRestriction;
    if (rr?.blocked?.includes(regionCode)) {
      return {
        embeddable: false,
        reason: `Blocked in region ${regionCode}`,
      };
    }
    if (Array.isArray(rr?.allowed) && !rr.allowed.includes(regionCode)) {
      return {
        embeddable: false,
        reason: `Restricted outside allowed regions`,
      };
    }
    return { embeddable: true };
  }

  private async parseYoutubeError(
    response: Response,
  ): Promise<ParsedGoogleError> {
    const httpStatus = response.status;
    let rawText = '';
    try {
      rawText = await response.text();
    } catch {
      rawText = '';
    }

    let googleReason = `http_${httpStatus}`;
    let errorInfoReason = '';
    let quotaMetric = '';
    let rawMessage = '';

    try {
      const parsed = JSON.parse(rawText) as {
        error?: {
          message?: string;
          status?: string;
          errors?: Array<{ reason?: string; message?: string; domain?: string }>;
          details?: Array<{
            reason?: string;
            metadata?: { quota_metric?: string; quota_limit_value?: string };
          }>;
        };
      };
      const errObj = parsed.error;
      if (errObj) {
        rawMessage = (errObj.message ?? '').trim();
        googleReason =
          errObj.errors?.[0]?.reason?.trim() ||
          errObj.status?.trim() ||
          googleReason;
        const infoDetail = errObj.details?.find((d) => d.reason);
        errorInfoReason = infoDetail?.reason?.trim() ?? '';
        quotaMetric = infoDetail?.metadata?.quota_metric ?? '';
      }
    } catch {
      // Non-JSON upstream error body.
    }

    // Never echo secrets back in error messages.
    const safeMsg = env.youtubeApiKey
      ? rawMessage.split(env.youtubeApiKey).join('[REDACTED]')
      : rawMessage;
    const combined = `${googleReason} ${errorInfoReason} ${safeMsg}`.toLowerCase();

    if (
      combined.includes('api_key_invalid') ||
      combined.includes('keyinvalid')
    ) {
      return {
        httpStatus,
        googleReason: 'API_KEY_INVALID',
        code: 'YOUTUBE_API_KEY_INVALID',
        userMessage: 'Configured YouTube API key was rejected as invalid.',
        isQuotaOrRateLimit: false,
      };
    }

    if (combined.includes('accessnotconfigured') || combined.includes('service_disabled')) {
      return {
        httpStatus,
        googleReason: 'accessNotConfigured',
        code: 'YOUTUBE_API_NOT_ENABLED',
        userMessage: 'YouTube Data API v3 is not enabled for this Google Cloud project.',
        isQuotaOrRateLimit: false,
      };
    }

    if (
      combined.includes('iprefererblocked') ||
      combined.includes('api_key_http_referrer_blocked') ||
      combined.includes('api_key_ip_address_blocked') ||
      combined.includes('api_key_android_app_blocked') ||
      combined.includes('api_key_ios_app_blocked')
    ) {
      return {
        httpStatus,
        googleReason: errorInfoReason || googleReason,
        code: 'YOUTUBE_API_KEY_RESTRICTED',
        userMessage: 'YouTube API key restrictions rejected the backend request.',
        isQuotaOrRateLimit: false,
      };
    }

    if (combined.includes('quotaexceeded')) {
      return {
        httpStatus,
        googleReason: 'quotaExceeded',
        code: 'YOUTUBE_QUOTA_EXCEEDED',
        userMessage: 'YouTube Data API daily quota exceeded.',
        isQuotaOrRateLimit: true,
      };
    }

    if (combined.includes('dailylimitexceeded')) {
      return {
        httpStatus,
        googleReason: 'dailyLimitExceeded',
        code: 'YOUTUBE_DAILY_LIMIT_EXCEEDED',
        userMessage: 'YouTube Data API daily limit exceeded.',
        isQuotaOrRateLimit: true,
      };
    }

    if (
      httpStatus === 429 ||
      combined.includes('ratelimitexceeded') ||
      combined.includes('rate_limit_exceeded')
    ) {
      const searchCapNote = quotaMetric.includes('search_list')
        ? 'YouTube Search daily query cap reached (search_list limit).'
        : 'YouTube Data API rate limit exceeded.';
      return {
        httpStatus,
        googleReason: 'rateLimitExceeded',
        code: 'YOUTUBE_RATE_LIMIT_EXCEEDED',
        userMessage: searchCapNote,
        isQuotaOrRateLimit: true,
      };
    }

    if (httpStatus === 403) {
      return {
        httpStatus,
        googleReason,
        code: 'YOUTUBE_FORBIDDEN',
        userMessage: `YouTube Data API denied access (${googleReason}).`,
        isQuotaOrRateLimit: false,
      };
    }

    return {
      httpStatus,
      googleReason,
      code: 'YOUTUBE_UPSTREAM_ERROR',
      userMessage: `YouTube Data API returned status ${httpStatus} (${googleReason}).`,
      isQuotaOrRateLimit: false,
    };
  }

  private decodeHtmlEntities(input: string): string {
    return input
      .replace(/&amp;/g, '&')
      .replace(/&quot;/g, '"')
      .replace(/&#39;|&apos;/g, "'")
      .replace(/&lt;/g, '<')
      .replace(/&gt;/g, '>')
      .replace(/&#(\d+);/g, (_m, code) =>
        String.fromCodePoint(parseInt(code, 10)),
      );
  }

  private parseIsoDuration(iso: string): number {
    const match = iso.match(/PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?/);
    if (!match) return 0;
    const h = parseInt(match[1] ?? '0', 10);
    const m = parseInt(match[2] ?? '0', 10);
    const s = parseInt(match[3] ?? '0', 10);
    return h * 3600 + m * 60 + s;
  }
}

export const youtubeService = new YoutubeService();

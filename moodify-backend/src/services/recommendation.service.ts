import {
  normalizeExpression,
  normalizeGenreFilter,
  normalizeManualMood,
} from '../config/moods';
import { AppError } from '../middleware/error.middleware';
import {
  buildYoutubeUnavailableStatus,
  YoutubeDiscoveryOrigin,
} from '../utils/musicFallback';
import { archiveAudioService, AuthorizedAudioResult } from './archiveAudio.service';
import { emotionService } from './emotion.service';
import {
  getYoutubeResultMeta,
  YoutubeSongResult,
  youtubeService,
} from './youtube.service';

export interface RecommendationInput {
  source?: string;
  mood?: string;
  genre?: string;
  emotion?: string;
  confidence?: number;
}

interface MoodCacheEntry {
  songs: Array<YoutubeSongResult | AuthorizedAudioResult>;
  youtubeAvailable: boolean;
  youtubeStatus: YoutubeDiscoveryOrigin;
  youtubeErrorReason?: string;
  warning?: string;
  freshUntil: number;
  staleUntil: number;
}

export class RecommendationService {
  private static readonly CACHE_TTL_MS = 45 * 60 * 1000;
  private static readonly STALE_TTL_MS = 24 * 60 * 60 * 1000;

  private readonly moodCache = new Map<string, MoodCacheEntry>();

  clearCache(): void {
    this.moodCache.clear();
  }

  async recommend(userId: string, input: RecommendationInput) {
    const source = input.source?.trim().toLowerCase();

    if (source !== 'manual' && source !== 'face') {
      throw new AppError(400, 'source must be either "manual" or "face".');
    }

    if (source === 'manual') {
      if (input.emotion !== undefined || input.confidence !== undefined) {
        throw new AppError(
          400,
          'Manual recommendations must not include face emotion or confidence fields.',
        );
      }
      if (!input.mood || typeof input.mood !== 'string') {
        throw new AppError(400, 'mood is required when source is "manual".');
      }

      const mapped = normalizeManualMood(input.mood);
      if (!mapped) {
        throw new AppError(
          400,
          'Unsupported mood. Supported moods: Happy, Sad, Relaxed, Energetic, Romantic, Chill.',
        );
      }

      const genreCfg = normalizeGenreFilter(input.genre);
      const effectiveKeywords = genreCfg
        ? [`${mapped.category.toLowerCase()} ${genreCfg.queryTerm} music`]
        : mapped.keywords;

      const rec = await this.fetchByMood(
        mapped.category,
        effectiveKeywords,
        genreCfg?.label,
        genreCfg?.archiveTags,
      );
      const songs = rec.songs.map((s) => ({
        ...s,
        mood: mapped.category,
        moodCategory: mapped.category,
        ...(genreCfg ? { genre: genreCfg.label } : {}),
      }));
      return {
        source: 'manual' as const,
        mood: mapped.category,
        moodCategory: mapped.category,
        ...(genreCfg ? { genre: genreCfg.label } : {}),
        keywords: effectiveKeywords,
        songs,
        youtubeAvailable: rec.youtubeAvailable,
        youtubeStatus: rec.youtubeStatus,
        discoveryOrigin: rec.discoveryOrigin,
        ...(rec.youtubeErrorReason
          ? { youtubeErrorReason: rec.youtubeErrorReason }
          : {}),
        ...(rec.warning ? { warning: rec.warning } : {}),
      };
    }

    // Method B: Face Detection
    if (input.mood !== undefined) {
      throw new AppError(
        400,
        'Face recommendations must provide emotion and confidence, not manual mood.',
      );
    }
    if (!input.emotion || typeof input.emotion !== 'string') {
      throw new AppError(400, 'emotion is required when source is "face".');
    }
    if (
      typeof input.confidence !== 'number' ||
      Number.isNaN(input.confidence) ||
      input.confidence < 0 ||
      input.confidence > 1
    ) {
      throw new AppError(
        400,
        'confidence must be a number between 0 and 1 when source is "face".',
      );
    }

    const mapped = normalizeExpression(input.emotion);
    if (!mapped) {
      throw new AppError(
        400,
        'Unsupported expression. Supported labels: angry, disgust, fear, happy, neutral, sad, surprise.',
      );
    }

    const alreadyLogged = await emotionService.hasRecentDuplicateFaceLog(
      userId,
      mapped.expression,
      input.confidence,
    );
    if (!alreadyLogged) {
      await emotionService.logEmotion(
        userId,
        mapped.expression,
        input.confidence,
        'face',
      );
    }

    const rec = await this.fetchByMood(mapped.moodCategory, mapped.keywords);
    const songs = rec.songs.map((s) => ({
      ...s,
      mood: mapped.moodCategory,
      moodCategory: mapped.moodCategory,
    }));
    return {
      source: 'face' as const,
      emotion: mapped.expression,
      moodCategory: mapped.moodCategory,
      confidence: input.confidence,
      keywords: mapped.keywords,
      songs,
      youtubeAvailable: rec.youtubeAvailable,
      youtubeStatus: rec.youtubeStatus,
      discoveryOrigin: rec.discoveryOrigin,
      ...(rec.youtubeErrorReason
        ? { youtubeErrorReason: rec.youtubeErrorReason }
        : {}),
      ...(rec.warning ? { warning: rec.warning } : {}),
    };
  }

  /**
   * Recommends songs by mood using a SINGLE consolidated YouTube Search query
   * (halving daily `search_list` quota usage) + 45m mood recommendation caching +
   * stale YouTube cache preservation + mood-specific Internet Archive fallback.
   */
  private async fetchByMood(
    moodCategory: string,
    keywords: string[],
    genreLabel?: string,
    genreTags?: string[],
  ): Promise<{
    songs: Array<YoutubeSongResult | AuthorizedAudioResult>;
    youtubeAvailable: boolean;
    youtubeStatus: YoutubeDiscoveryOrigin;
    discoveryOrigin: string;
    youtubeErrorReason?: string;
    warning?: string;
  }> {
    const primaryKeyword = (keywords[0] ?? moodCategory).trim();
    const genreKey = genreLabel ? `::genre:${genreLabel.toLowerCase()}` : '';
    const cacheKey = `mood:${moodCategory.toLowerCase()}${genreKey}::${primaryKeyword.toLowerCase()}`;
    const now = Date.now();
    const hit = this.moodCache.get(cacheKey);
    if (hit && hit.freshUntil > now && hit.songs.length > 0 && hit.youtubeAvailable) {
      return {
        songs: hit.songs.map((s) =>
          s.source === 'youtube' ? { ...s, discoveryOrigin: 'youtube_cached' } : s,
        ),
        youtubeAvailable: true,
        youtubeStatus: 'cached',
        discoveryOrigin: 'youtube_cached',
      };
    }

    const [ytSettled, ccSettled] = await Promise.allSettled([
      youtubeService.searchSongs(primaryKeyword, 12),
      archiveAudioService.searchPlayableTracks(
        primaryKeyword,
        6,
        moodCategory,
        genreTags,
      ),
    ]);

    const ccTracks = ccSettled.status === 'fulfilled' ? ccSettled.value : [];

    if (ytSettled.status === 'fulfilled') {
      const ytSongs = ytSettled.value;
      const ytMeta = getYoutubeResultMeta(ytSongs);

      if (ytSongs.length === 0 && hit && hit.staleUntil > Date.now() && hit.youtubeAvailable) {
        return {
          songs: this.mergeUnique(
            hit.songs.filter((s) => s.source === 'youtube') as YoutubeSongResult[],
            ccTracks,
          ),
          youtubeAvailable: true,
          youtubeStatus: 'stale_cache',
          discoveryOrigin: 'youtube_stale_cache',
          warning: 'Showing cached YouTube recommendations alongside in-app audio.',
        };
      }

      const combined = this.mergeUnique(ytSongs, ccTracks);
      const originStatus: YoutubeDiscoveryOrigin =
        ytMeta?.origin ?? 'fresh';
      const discoveryOrigin =
        originStatus === 'stale_cache'
          ? 'youtube_stale_cache'
          : originStatus === 'cached'
            ? 'youtube_cached'
            : 'youtube_fresh';

      // Cache only when we actually obtained non-empty YouTube results.
      if (ytSongs.length > 0 && originStatus === 'fresh') {
        const ts = Date.now();
        this.moodCache.set(cacheKey, {
          songs: combined,
          youtubeAvailable: true,
          youtubeStatus: 'cached',
          freshUntil: ts + RecommendationService.CACHE_TTL_MS,
          staleUntil: ts + RecommendationService.STALE_TTL_MS,
        });
      }

      return {
        songs: combined,
        youtubeAvailable: ytSongs.length > 0 || originStatus !== 'unavailable',
        youtubeStatus: originStatus,
        discoveryOrigin,
        ...(ytMeta?.googleReason ? { youtubeErrorReason: ytMeta.googleReason } : {}),
        ...(ytMeta?.warning ? { warning: ytMeta.warning } : {}),
      };
    }

    // YouTube rejected — check mood-level stale cache before pure Archive fallback
    const reason = ytSettled.reason;
    const staleYt = hit && hit.staleUntil > Date.now() && hit.youtubeAvailable
      ? (hit.songs.filter((s) => s.source === 'youtube') as YoutubeSongResult[])
      : [];

    if (staleYt.length > 0) {
      const status = buildYoutubeUnavailableStatus(reason);
      return {
        songs: this.mergeUnique(
          staleYt.map((s) => ({ ...s, discoveryOrigin: 'youtube_stale_cache' })),
          ccTracks,
        ),
        youtubeAvailable: true,
        youtubeStatus: 'stale_cache',
        discoveryOrigin: 'youtube_stale_cache',
        ...(status.youtubeErrorReason
          ? { youtubeErrorReason: status.youtubeErrorReason }
          : {}),
        warning: `YouTube quota temporarily reached (${status.youtubeErrorReason ?? 'limit'}). Showing cached YouTube songs and ${moodCategory} in-app audio.`,
      };
    }

    if (ccTracks.length === 0) {
      throw reason;
    }

    const status = buildYoutubeUnavailableStatus(reason);
    return {
      songs: ccTracks,
      youtubeAvailable: status.youtubeAvailable,
      youtubeStatus: 'unavailable',
      discoveryOrigin: 'archive_fallback',
      ...(status.youtubeErrorReason
        ? { youtubeErrorReason: status.youtubeErrorReason }
        : {}),
      warning: status.warning,
    };
  }

  private mergeUnique(
    ytSongs: YoutubeSongResult[],
    ccTracks: AuthorizedAudioResult[],
  ): Array<YoutubeSongResult | AuthorizedAudioResult> {
    const seen = new Set<string>();
    const combined: Array<YoutubeSongResult | AuthorizedAudioResult> = [];
    for (const song of ytSongs.slice(0, 12)) {
      const id = song.youtubeVideoId ?? song.id;
      if (!seen.has(id)) {
        seen.add(id);
        combined.push(song);
      }
    }
    for (const cc of ccTracks) {
      if (!seen.has(cc.streamUrl) && !seen.has(cc.id)) {
        seen.add(cc.streamUrl);
        combined.push(cc);
      }
    }
    return combined;
  }
}

export const recommendationService = new RecommendationService();

import { normalizeManualMood } from '../config/moods';

export interface AuthorizedAudioResult {
  id: string;
  providerTrackId: string;
  title: string;
  artist: string;
  artworkUrl: string | null;
  thumbnailUrl: string | null;
  duration: number;
  streamUrl: string;
  publicUrl: string;
  source: 'authorized';
  licenseType: 'creative-commons';
  downloadAllowed: true;
  embeddable: false;
}

interface ArchiveSearchDoc {
  identifier?: string;
  title?: string | string[];
  creator?: string | string[];
  subject?: string | string[];
}

interface ArchiveFileMeta {
  name?: string;
  format?: string;
  length?: string;
  title?: string;
  artist?: string;
  creator?: string;
}

const GENERIC_QUERY_STOP_WORDS = new Set([
  'music',
  'song',
  'songs',
  'track',
  'tracks',
  'audio',
  'sound',
  'sounds',
  'playlist',
  'playlists',
  'video',
  'videos',
  'official',
  'best',
  'good',
  'feel',
  'hits',
  'top',
  'mix',
  'mp3',
  'for',
  'and',
  'the',
  'with',
]);

const NON_MUSIC_BLOCKLIST_PATTERNS: RegExp[] = [
  /\bconet project\b/i,
  /\birdial\b/i,
  /\bnumbers? station\b/i,
  /\bpodcast\b/i,
  /\baudiobook\b/i,
  /\bsermon\b/i,
  /\blecture\b/i,
  /\binterview\b/i,
  /\bspeech\b/i,
  /\bspoken word\b/i,
  /\bepisode\s*\d+/i,
  /\bchapter\s*\d+/i,
  /^tcp[\s_-]*d\d/i,
];

const BLOCKED_ARCHIVE_ITEMS = new Set(['ird059']);

function hasReadableTitle(title: string): boolean {
  const trimmed = title.trim();
  if (trimmed.length < 3) return false;
  if (/^\d+$/.test(trimmed)) return false;
  if (/^afc\d+/i.test(trimmed)) return false;
  // Require at least 2 letter/ASCII word characters (avoid pure symbol titles like "✈ ∛ᴼᵒ-")
  const letters = trimmed.match(/[A-Za-z0-9\u00C0-\u024F\u3040-\u30FF\u4E00-\u9FFF]/g);
  return (letters?.length ?? 0) >= 2 && /[A-Za-z\u00C0-\u024F\u3040-\u30FF\u4E00-\u9FFF]/.test(trimmed);
}

export class ArchiveAudioService {
  private static readonly CACHE_TTL_MS = 20 * 60 * 1000;
  private readonly cache = new Map<
    string,
    { expiresAt: number; items: AuthorizedAudioResult[] }
  >();

  clearCache(): void {
    this.cache.clear();
  }

  /**
   * Discovers real Creative Commons / Public Domain MP3 music tracks via
   * Internet Archive's free, unauthenticated public search and metadata APIs.
   *
   * Mood queries use distinct music subject/genre tags and exclude spoken-word
   * recordings so different moods never return identical tracks.
   */
  async searchPlayableTracks(
    keyword: string,
    maxResults = 6,
    moodHint?: string,
    overrideTags?: string[],
  ): Promise<AuthorizedAudioResult[]> {
    const clean = keyword.trim();
    const resolvedMood = moodHint
      ? normalizeManualMood(moodHint)
      : normalizeManualMood(clean);
    const activeTags =
      overrideTags && overrideTags.length > 0
        ? overrideTags
        : resolvedMood?.archiveTags;
    if (!clean && (!activeTags || activeTags.length === 0)) return [];

    const tagKey = activeTags && activeTags.length > 0 ? activeTags.join(',') : '';
    const cacheKey = `${(resolvedMood?.category ?? clean).toLowerCase()}::${tagKey}::${clean.toLowerCase()}::${maxResults}`;
    const hit = this.cache.get(cacheKey);
    if (hit && hit.expiresAt > Date.now() && hit.items.length > 0) {
      return hit.items;
    }

    try {
      const queryExpr = this.buildArchiveQuery(clean, activeTags);
      const searchUrl = new URL('https://archive.org/advancedsearch.php');
      searchUrl.searchParams.set('q', queryExpr);
      searchUrl.searchParams.append('fl[]', 'identifier');
      searchUrl.searchParams.append('fl[]', 'title');
      searchUrl.searchParams.append('fl[]', 'creator');
      searchUrl.searchParams.append('fl[]', 'subject');
      // Use Lucene relevance score (NOT global download count) so each mood/query
      // ranks actually matching genre releases first instead of the same top items.
      searchUrl.searchParams.set('rows', String(Math.min(18, Math.max(10, maxResults * 3))));
      searchUrl.searchParams.set('page', '1');
      searchUrl.searchParams.set('output', 'json');

      const searchRes = await fetch(searchUrl.toString(), {
        signal: AbortSignal.timeout(4500),
      });
      if (!searchRes.ok) return [];

      const searchData = (await searchRes.json()) as {
        response?: { docs?: ArchiveSearchDoc[] };
      };
      const docs = (Array.isArray(searchData.response?.docs)
        ? searchData.response!.docs
        : []
      ).filter((doc) => !this.isNonMusicDoc(doc));

      const resolved = await Promise.all(
        docs.slice(0, 8).map((doc) => this.resolveItemTracks(doc)),
      );

      // Interleave 1 track per Archive item first (round-robin) so a single album
      // does not fill all slots, then top up with remaining unique tracks.
      const seenStreams = new Set<string>();
      const seenArtistTitles = new Set<string>();
      const tracks: AuthorizedAudioResult[] = [];
      let round = 0;
      let addedInRound = true;

      while (tracks.length < maxResults && addedInRound && round < 3) {
        addedInRound = false;
        for (const batch of resolved) {
          if (round >= batch.length) continue;
          const item = batch[round];
          const dedupKey = `${item.artist.toLowerCase()}::${item.title.toLowerCase()}`;
          if (!seenStreams.has(item.streamUrl) && !seenArtistTitles.has(dedupKey)) {
            seenStreams.add(item.streamUrl);
            seenArtistTitles.add(dedupKey);
            tracks.push(item);
            addedInRound = true;
            if (tracks.length >= maxResults) break;
          }
        }
        round += 1;
      }

      if (tracks.length > 0) {
        this.cache.set(cacheKey, {
          expiresAt: Date.now() + ArchiveAudioService.CACHE_TTL_MS,
          items: tracks,
        });
      }

      return tracks;
    } catch {
      // Never break primary recommendations if Archive.org times out.
      return [];
    }
  }

  private buildArchiveQuery(rawKeyword: string, moodTags?: string[]): string {
    const musicExclude =
      '-identifier:ird059 -identifier:afc* -subject:(speech OR spoken OR audiobook OR podcast OR lecture OR sermon OR talk OR "numbers station" OR field) -title:(conet OR sermon OR lecture OR podcast OR audiobook OR afc19*)';

    if (moodTags && moodTags.length > 0) {
      const subjectClause = moodTags
        .map((t) => (t.includes(' ') ? `"${t}"` : t))
        .join(' OR ');
      return `mediatype:(audio) AND collection:(netlabels OR audio_music) AND format:(VBR MP3) AND subject:(${subjectClause}) ${musicExclude}`;
    }

    const tokens = rawKeyword
      .replace(/[^\w\s-]/g, ' ')
      .trim()
      .toLowerCase()
      .split(/\s+/)
      .filter((t) => t.length >= 2 && !GENERIC_QUERY_STOP_WORDS.has(t))
      .slice(0, 4);

    if (tokens.length === 0) {
      return `mediatype:(audio) AND collection:(netlabels OR audio_music) AND format:(VBR MP3) AND subject:(electronic OR indie OR acoustic) ${musicExclude}`;
    }

    const termClause =
      tokens.length === 1
        ? `(title:${tokens[0]} OR creator:${tokens[0]} OR subject:${tokens[0]})`
        : `(${tokens.map((t) => `(title:${t} OR creator:${t} OR subject:${t})`).join(' AND ')})`;

    return `mediatype:(audio) AND collection:(netlabels OR audio_music) AND format:(VBR MP3) AND ${termClause} ${musicExclude}`;
  }

  private isNonMusicDoc(doc: ArchiveSearchDoc): boolean {
    const id = (doc.identifier ?? '').trim().toLowerCase();
    if (!id || BLOCKED_ARCHIVE_ITEMS.has(id)) return true;
    const titleStr = Array.isArray(doc.title) ? doc.title.join(' ') : (doc.title ?? '');
    const creatorStr = Array.isArray(doc.creator)
      ? doc.creator.join(' ')
      : (doc.creator ?? '');
    const subjectStr = Array.isArray(doc.subject)
      ? doc.subject.join(' ')
      : (doc.subject ?? '');
    const haystack = `${id} ${titleStr} ${creatorStr} ${subjectStr}`;
    return NON_MUSIC_BLOCKLIST_PATTERNS.some((rx) => rx.test(haystack));
  }

  private isNonMusicFile(title: string, artist: string): boolean {
    if (!hasReadableTitle(title)) return true;
    const text = `${title} ${artist}`;
    return NON_MUSIC_BLOCKLIST_PATTERNS.some((rx) => rx.test(text));
  }

  private async resolveItemTracks(
    doc: ArchiveSearchDoc,
  ): Promise<AuthorizedAudioResult[]> {
    const id = doc.identifier?.trim();
    if (!id) return [];

    try {
      const res = await fetch(
        `https://archive.org/metadata/${encodeURIComponent(id)}/files`,
        { signal: AbortSignal.timeout(3500) },
      );
      if (!res.ok) return [];

      const payload = (await res.json()) as { result?: ArchiveFileMeta[] };
      const files = Array.isArray(payload.result) ? payload.result : [];
      const docTitle = Array.isArray(doc.title)
        ? doc.title[0]
        : (doc.title ?? id);
      const docCreator = Array.isArray(doc.creator)
        ? doc.creator[0]
        : (doc.creator ?? 'Internet Archive CC');
      const artwork = `https://archive.org/services/img/${encodeURIComponent(id)}`;

      const tracks: AuthorizedAudioResult[] = [];
      for (const f of files) {
        const name = (f.name ?? '').toLowerCase();
        if (!name.endsWith('.mp3') || name.includes('_64kb') || name.includes('_vbr.zip')) {
          continue;
        }
        const duration = this.parseLength(f.length);
        // Skip tiny voice clips (< 20s) or multi-hour lecture dumps (> 25m) if duration is known.
        if (duration > 0 && (duration < 20 || duration > 1500)) {
          continue;
        }

        const fileName = f.name!;
        const trackTitle =
          (f.title ?? '').trim() ||
          fileName
            .replace(/\.mp3$/i, '')
            .replace(/[_-]+/g, ' ')
            .trim() ||
          docTitle;
        const artist =
          (f.artist ?? f.creator ?? docCreator ?? 'Creative Commons Artist')
            .toString()
            .trim();

        if (this.isNonMusicFile(trackTitle, artist)) {
          continue;
        }

        const encodedFile = fileName
          .split('/')
          .map((seg) => encodeURIComponent(seg))
          .join('/');
        const streamUrl = `https://archive.org/download/${encodeURIComponent(id)}/${encodedFile}`;

        tracks.push({
          id: `ia_${id}_${tracks.length}`,
          providerTrackId: streamUrl,
          title: trackTitle,
          artist,
          artworkUrl: artwork,
          thumbnailUrl: artwork,
          duration,
          streamUrl,
          publicUrl: `https://archive.org/details/${encodeURIComponent(id)}`,
          source: 'authorized',
          licenseType: 'creative-commons',
          downloadAllowed: true,
          embeddable: false,
        });
        if (tracks.length >= 2) break;
      }

      return tracks;
    } catch {
      return [];
    }
  }

  private parseLength(raw?: string): number {
    if (!raw) return 0;
    const trimmed = raw.trim();
    if (/^\d+(\.\d+)?$/.test(trimmed)) {
      return Math.round(parseFloat(trimmed));
    }
    const parts = trimmed.split(':').map((p) => parseInt(p, 10));
    if (parts.some((n) => Number.isNaN(n))) return 0;
    if (parts.length === 2) return parts[0] * 60 + parts[1];
    if (parts.length === 3) return parts[0] * 3600 + parts[1] * 60 + parts[2];
    return 0;
  }
}

export const archiveAudioService = new ArchiveAudioService();

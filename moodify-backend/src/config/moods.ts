export const MANUAL_MOODS = [
  'Happy',
  'Sad',
  'Relaxed',
  'Energetic',
  'Romantic',
  'Chill',
] as const;

export type ManualMood = (typeof MANUAL_MOODS)[number];

export const FACE_EXPRESSIONS = [
  'angry',
  'disgust',
  'fear',
  'happy',
  'neutral',
  'sad',
  'surprise',
] as const;

export type FaceExpression = (typeof FACE_EXPRESSIONS)[number];

export interface MoodKeywordConfig {
  category: ManualMood;
  description: string;
  keywords: string[];
  /** Targeted music-only descriptors for Creative Commons Archive fallback. */
  archiveTags: string[];
}

export const MANUAL_MOOD_MAP: Record<string, MoodKeywordConfig> = {
  happy: {
    category: 'Happy',
    description: 'Uplifting pop, dance, and upbeat songs',
    keywords: ['happy upbeat pop music', 'feel good dance hits'],
    archiveTags: ['upbeat', 'funk', 'swing', 'disco', 'synthpop', 'joy'],
  },
  sad: {
    category: 'Sad',
    description: 'Acoustic, soft, and emotional tracks',
    keywords: ['sad acoustic soft songs', 'emotional chill ballad music'],
    archiveTags: ['melancholy', 'ballad', 'blues', 'piano', 'acoustic', 'cello'],
  },
  relaxed: {
    category: 'Relaxed',
    description: 'Relaxing, ambient, and instrumental sounds',
    keywords: ['relaxing ambient instrumental music', 'calm peaceful music'],
    archiveTags: ['ambient', 'meditation', 'instrumental', 'peaceful', 'drone', 'soundscape'],
  },
  energetic: {
    category: 'Energetic',
    description: 'Energetic dance, rock, and workout hits',
    keywords: ['energetic workout dance music', 'upbeat rock energetic hits'],
    archiveTags: ['techno', 'electro', 'rock', 'punk', 'breakbeat', 'house'],
  },
  romantic: {
    category: 'Romantic',
    description: 'Romantic love songs and soulful melodies',
    keywords: ['romantic love songs playlist', 'soft romantic acoustic music'],
    archiveTags: ['jazz', 'bossa', 'soul', 'lounge', 'romance', 'waltz'],
  },
  chill: {
    category: 'Chill',
    description: 'Chill lo-fi and mellow grooves',
    keywords: ['chill lofi mellow beats', 'chill indie music'],
    archiveTags: ['chillout', 'downtempo', 'lofi', 'trip-hop', 'dub', 'idm'],
  },
};

export const EXPRESSION_TO_MOOD_MAP: Record<
  FaceExpression,
  { moodCategory: ManualMood; keywords: string[] }
> = {
  happy: {
    moodCategory: 'Happy',
    keywords: ['happy upbeat pop songs', 'feel good music'],
  },
  surprise: {
    moodCategory: 'Energetic',
    keywords: ['energetic discovery pop music', 'upbeat electronic hits'],
  },
  sad: {
    moodCategory: 'Sad',
    keywords: ['sad calm acoustic songs', 'soft emotional music'],
  },
  angry: {
    moodCategory: 'Energetic',
    keywords: ['energetic rock workout music', 'intense rock beats'],
  },
  neutral: {
    moodCategory: 'Relaxed',
    keywords: ['relaxed chill lofi music', 'ambient chill beats'],
  },
  fear: {
    moodCategory: 'Relaxed',
    keywords: ['calming ambient relaxing music', 'soothing instrumental'],
  },
  disgust: {
    moodCategory: 'Chill',
    keywords: ['chill neutral lofi music', 'calm background beats'],
  },
};

export const GENRE_TAG_MAP: Record<
  string,
  { label: string; queryTerm: string; archiveTags: string[] }
> = {
  pop: { label: 'Pop', queryTerm: 'pop', archiveTags: ['pop', 'synthpop', 'indie pop'] },
  dance: { label: 'Dance', queryTerm: 'dance', archiveTags: ['dance', 'house', 'disco'] },
  upbeat: { label: 'Upbeat', queryTerm: 'upbeat', archiveTags: ['upbeat', 'funk', 'swing'] },
  acoustic: { label: 'Acoustic', queryTerm: 'acoustic', archiveTags: ['acoustic', 'folk', 'guitar'] },
  soft: { label: 'Soft', queryTerm: 'soft ballad', archiveTags: ['ballad', 'soft', 'easy listening'] },
  emotional: { label: 'Emotional', queryTerm: 'emotional', archiveTags: ['melancholy', 'cello', 'blues'] },
  'lo-fi': { label: 'Lo-fi', queryTerm: 'lofi', archiveTags: ['lofi', 'downtempo', 'chillhop'] },
  lofi: { label: 'Lo-fi', queryTerm: 'lofi', archiveTags: ['lofi', 'downtempo', 'chillhop'] },
  ambient: { label: 'Ambient', queryTerm: 'ambient', archiveTags: ['ambient', 'drone', 'soundscape'] },
  instrumental: { label: 'Instrumental', queryTerm: 'instrumental', archiveTags: ['instrumental', 'piano', 'classical'] },
  rock: { label: 'Rock', queryTerm: 'rock', archiveTags: ['rock', 'alternative', 'punk'] },
  energetic: { label: 'Energetic', queryTerm: 'energetic', archiveTags: ['electro', 'techno', 'breakbeat'] },
  'r&b': { label: 'R&B', queryTerm: 'r&b soul', archiveTags: ['soul', 'jazz', 'groove'] },
  rnb: { label: 'R&B', queryTerm: 'r&b soul', archiveTags: ['soul', 'jazz', 'groove'] },
  chill: { label: 'Chill', queryTerm: 'chill', archiveTags: ['chillout', 'downtempo', 'dub'] },
  calm: { label: 'Calm', queryTerm: 'calm', archiveTags: ['meditation', 'peaceful', 'new age'] },
  discovery: { label: 'Discovery', queryTerm: 'indie electronic', archiveTags: ['indie', 'idm', 'experimental'] },
};

export function normalizeGenreFilter(
  input?: string,
): { label: string; queryTerm: string; archiveTags: string[] } | null {
  const clean = input?.trim();
  if (!clean) return null;
  const known = GENRE_TAG_MAP[clean.toLowerCase()];
  if (known) return known;
  const sanitized = clean.replace(/[^\w\s-]/g, ' ').replace(/\s+/g, ' ').trim();
  if (!sanitized) return null;
  return {
    label: clean,
    queryTerm: sanitized.toLowerCase(),
    archiveTags: sanitized.toLowerCase().split(/\s+/).filter((t) => t.length >= 2),
  };
}

export function normalizeManualMood(input: string): MoodKeywordConfig | null {
  const key = input.trim().toLowerCase();
  return MANUAL_MOOD_MAP[key] ?? null;
}

export function normalizeExpression(
  input: string,
): {
  expression: FaceExpression;
  moodCategory: ManualMood;
  keywords: string[];
  archiveTags: string[];
} | null {
  const key = input.trim().toLowerCase() as FaceExpression;
  const mapped = EXPRESSION_TO_MOOD_MAP[key];
  if (!mapped) return null;
  const moodCfg = MANUAL_MOOD_MAP[mapped.moodCategory.toLowerCase()];
  return {
    expression: key,
    ...mapped,
    archiveTags: moodCfg?.archiveTags ?? [],
  };
}

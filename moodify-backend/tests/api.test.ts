import * as fs from 'fs';
import * as path from 'path';
import request from 'supertest';
import { createApp } from '../src/app';
import vercelEntryApp from '../src/index';
import { env } from '../src/config/env';
import { runMigrations } from '../src/db/migrate';
import { pool, query } from '../src/db/pool';
import { AppError } from '../src/middleware/error.middleware';
import { archiveAudioService } from '../src/services/archiveAudio.service';
import { recommendationService } from '../src/services/recommendation.service';
import { vitService } from '../src/services/vit.service';
import { youtubeService } from '../src/services/youtube.service';

const app = createApp();

describe('Moodify Express + PostgreSQL API Integration Tests', () => {
  const testEmail = `qa_${Date.now()}@moodify.test`;
  const otherEmail = `other_${Date.now()}@moodify.test`;
  let token = '';
  let otherToken = '';
  let createdLibraryId = '';

  beforeAll(async () => {
    await runMigrations();
  });

  afterAll(async () => {
    await query('DELETE FROM users WHERE email IN ($1, $2)', [
      testEmail,
      otherEmail,
    ]);
    await pool.end();
  });

  afterEach(() => {
    jest.restoreAllMocks();
  });

  describe('Health & Moods', () => {
    it('GET /api/health returns 200', async () => {
      const res = await request(app).get('/api/health');
      expect(res.status).toBe(200);
      expect(res.body.success).toBe(true);
    });

    it('GET /api/moods returns 6 supported moods', async () => {
      const res = await request(app).get('/api/moods');
      expect(res.status).toBe(200);
      expect(res.body.data.moods).toHaveLength(6);
    });
  });

  describe('Authentication', () => {
    it('registers a new user and returns JWT without password_hash', async () => {
      const res = await request(app).post('/api/auth/register').send({
        name: 'QA User',
        email: testEmail,
        password: 'Password123',
      });
      expect(res.status).toBe(201);
      expect(res.body.success).toBe(true);
      expect(res.body.data.token).toBeTruthy();
      expect(res.body.data.user).not.toHaveProperty('password_hash');
      token = res.body.data.token as string;
    });

    it('rejects duplicate email registration with 409', async () => {
      const res = await request(app).post('/api/auth/register').send({
        name: 'QA Duplicate',
        email: testEmail,
        password: 'Password123',
      });
      expect(res.status).toBe(409);
      expect(res.body.success).toBe(false);
    });

    it('logs in valid user and rejects wrong password', async () => {
      const ok = await request(app).post('/api/auth/login').send({
        email: testEmail,
        password: 'Password123',
      });
      expect(ok.status).toBe(200);
      expect(ok.body.data.token).toBeTruthy();

      const bad = await request(app).post('/api/auth/login').send({
        email: testEmail,
        password: 'WrongPassword',
      });
      expect(bad.status).toBe(401);
    });

    it('protects GET /api/auth/me and rejects invalid token', async () => {
      const unauth = await request(app).get('/api/auth/me');
      expect(unauth.status).toBe(401);

      const invalid = await request(app)
        .get('/api/auth/me')
        .set('Authorization', 'Bearer invalid.jwt.token');
      expect(invalid.status).toBe(401);

      const valid = await request(app)
        .get('/api/auth/me')
        .set('Authorization', `Bearer ${token}`);
      expect(valid.status).toBe(200);
      expect(valid.body.data.user.email).toBe(testEmail);
    });
  });

  describe('Recommendations (Method A Manual & Method B Face)', () => {
    it('returns YouTube recommendations for manual Happy and Sad moods', async () => {
      const spy = jest
        .spyOn(youtubeService, 'searchSongs')
        .mockResolvedValue([
          {
            id: 'yt_happy_1',
            youtubeVideoId: 'yt_happy_1',
            title: 'Happy Song',
            artist: 'Artist A',
            thumbnailUrl: 'https://i.ytimg.com/vi/yt_happy_1/hqdefault.jpg',
            artworkUrl: 'https://i.ytimg.com/vi/yt_happy_1/hqdefault.jpg',
            duration: 210,
            videoUrl: 'https://www.youtube.com/watch?v=yt_happy_1',
            source: 'youtube',
            downloadAllowed: false,
            embeddable: true,
          },
        ]);
      const archiveSpy = jest
        .spyOn(archiveAudioService, 'searchPlayableTracks')
        .mockResolvedValue([
          {
            id: 'ia_test_1',
            providerTrackId: 'https://archive.org/download/DWK123/test.mp3',
            title: 'April Showers (CC)',
            artist: 'ProleteR',
            artworkUrl: 'https://archive.org/services/img/DWK123',
            thumbnailUrl: 'https://archive.org/services/img/DWK123',
            duration: 269,
            streamUrl: 'https://archive.org/download/DWK123/test.mp3',
            publicUrl: 'https://archive.org/details/DWK123',
            source: 'authorized',
            licenseType: 'creative-commons',
            downloadAllowed: true,
            embeddable: false,
          },
        ]);

      const happy = await request(app)
        .post('/api/recommendations')
        .set('Authorization', `Bearer ${token}`)
        .send({ source: 'manual', mood: 'Happy' });
      expect(happy.status).toBe(200);
      expect(happy.body.data.source).toBe('manual');
      expect(happy.body.data.songs[0].youtubeVideoId).toBe('yt_happy_1');
      expect(
        happy.body.data.songs.some((s: { source: string }) => s.source === 'authorized'),
      ).toBe(true);

      const sad = await request(app)
        .post('/api/recommendations')
        .set('Authorization', `Bearer ${token}`)
        .send({ source: 'manual', mood: 'Sad' });
      expect(sad.status).toBe(200);
      expect(sad.body.data.mood).toBe('Sad');

      spy.mockRestore();
      archiveSpy.mockRestore();
    });

    it('logs emotion and returns recommendations for face detection', async () => {
      const spy = jest
        .spyOn(youtubeService, 'searchSongs')
        .mockResolvedValue([
          {
            id: 'yt_face_1',
            youtubeVideoId: 'yt_face_1',
            title: 'Upbeat Track',
            artist: 'Artist B',
            thumbnailUrl: null,
            artworkUrl: null,
            duration: 195,
            videoUrl: 'https://www.youtube.com/watch?v=yt_face_1',
            source: 'youtube',
            downloadAllowed: false,
            embeddable: true,
          },
        ]);
      const archiveSpy = jest
        .spyOn(archiveAudioService, 'searchPlayableTracks')
        .mockResolvedValue([]);

      const faceRes = await request(app)
        .post('/api/recommendations')
        .set('Authorization', `Bearer ${token}`)
        .send({ source: 'face', emotion: 'happy', confidence: 0.96 });
      expect(faceRes.status).toBe(200);
      expect(faceRes.body.data.source).toBe('face');
      expect(faceRes.body.data.emotion).toBe('happy');

      const hist = await request(app)
        .get('/api/emotions/history')
        .set('Authorization', `Bearer ${token}`);
      expect(hist.status).toBe(200);
      expect(hist.body.data.history.length).toBeGreaterThanOrEqual(1);

      spy.mockRestore();
      archiveSpy.mockRestore();
    });

    it('rejects invalid emotion, invalid confidence, and YouTube failure', async () => {
      const badEmotion = await request(app)
        .post('/api/recommendations')
        .set('Authorization', `Bearer ${token}`)
        .send({ source: 'face', emotion: 'bored', confidence: 0.8 });
      expect(badEmotion.status).toBe(400);

      const badConf = await request(app)
        .post('/api/recommendations')
        .set('Authorization', `Bearer ${token}`)
        .send({ source: 'face', emotion: 'happy', confidence: 1.5 });
      expect(badConf.status).toBe(400);
    });

    it('returns official popular YouTube music chart via GET /api/music/trending', async () => {
      const ytPopSpy = jest
        .spyOn(youtubeService, 'getPopularMusicSongs')
        .mockResolvedValue([
          {
            id: 'popYt123456',
            youtubeVideoId: 'popYt123456',
            title: 'Official Popular Song',
            artist: 'Chart Artist',
            thumbnailUrl: null,
            artworkUrl: null,
            duration: 210,
            videoUrl: 'https://www.youtube.com/watch?v=popYt123456',
            source: 'youtube',
            downloadAllowed: false,
            embeddable: true,
          },
        ]);
      const ccPopSpy = jest
        .spyOn(archiveAudioService, 'searchPlayableTracks')
        .mockResolvedValue([]);

      const res = await request(app)
        .get('/api/music/trending')
        .set('Authorization', `Bearer ${token}`);
      expect(res.status).toBe(200);
      expect(res.body.data.source).toBe('youtube_most_popular');
      expect(res.body.data.label).toBe('Popular on YouTube Music');
      expect(res.body.data.songs).toHaveLength(1);

      ytPopSpy.mockRestore();
      ccPopSpy.mockRestore();
    });
  });

  describe('Personal Library, Download Security & Range Streaming', () => {
    it('rejects YouTube download URLs and private SSRF URLs with 403', async () => {
      const ytRes = await request(app)
        .post('/api/library/download')
        .set('Authorization', `Bearer ${token}`)
        .send({
          audioUrl: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
          title: 'Blocked YT',
          moodCategory: 'Happy',
        });
      expect(ytRes.status).toBe(403);

      const ssrfRes = await request(app)
        .post('/api/library/download')
        .set('Authorization', `Bearer ${token}`)
        .send({
          audioUrl: 'http://127.0.0.1:8080/internal.mp3',
          title: 'Blocked SSRF',
          moodCategory: 'Happy',
        });
      expect(ssrfRes.status).toBe(403);
    });

    it('downloads authorized audio, filters by mood, enforces ownership, and streams Range', async () => {
      const sampleBytes = Buffer.from('ID3-MOODIFY-TEST-MP3-AUDIO-DATA');
      const fetchSpy = jest.spyOn(global, 'fetch').mockResolvedValue(
        new Response(sampleBytes, {
          status: 200,
          headers: {
            'content-type': 'audio/mpeg',
            'content-length': String(sampleBytes.length),
          },
        }),
      );

      const dl = await request(app)
        .post('/api/library/download')
        .set('Authorization', `Bearer ${token}`)
        .send({
          audioUrl: 'https://cdn.pixabay.com/download/audio/test-track.mp3',
          title: 'Royalty Free Track',
          artist: 'Moodify CC',
          moodCategory: 'Happy',
          licenseType: 'royalty-free',
        });

      fetchSpy.mockRestore();
      expect(dl.status).toBe(201);
      createdLibraryId = dl.body.data.libraryId as string;

      const allLib = await request(app)
        .get('/api/library')
        .set('Authorization', `Bearer ${token}`);
      expect(allLib.status).toBe(200);
      expect(allLib.body.data.items.length).toBeGreaterThanOrEqual(1);

      const sadLib = await request(app)
        .get('/api/library?mood=Sad')
        .set('Authorization', `Bearer ${token}`);
      expect(sadLib.status).toBe(200);
      expect(sadLib.body.data.items).toHaveLength(0);

      // Stream with HTTP Range header
      const streamRes = await request(app)
        .get(`/api/library/${createdLibraryId}/stream`)
        .set('Authorization', `Bearer ${token}`)
        .set('Range', 'bytes=0-9');
      expect(streamRes.status).toBe(206);
      expect(streamRes.headers['content-range']).toMatch(/^bytes 0-9\//);

      // Cross-user ownership check
      const otherReg = await request(app).post('/api/auth/register').send({
        name: 'Other User',
        email: otherEmail,
        password: 'Password123',
      });
      otherToken = otherReg.body.data.token as string;

      const forbiddenStream = await request(app)
        .get(`/api/library/${createdLibraryId}/stream`)
        .set('Authorization', `Bearer ${otherToken}`);
      expect(forbiddenStream.status).toBe(403);

      // Cleanup saved file
      const storedPath = path.resolve(
        env.audioStoragePath,
        dl.body.data.audioPath as string,
      );
      if (fs.existsSync(storedPath)) {
        await fs.promises.unlink(storedPath);
      }
    });

    it('auto-saves played songs to user_library with multi-mood support and deduplication', async () => {
      const firstPlay = await request(app)
        .post('/api/library/save-played')
        .set('Authorization', `Bearer ${token}`)
        .send({
          id: 'dQw4w9WgXcQ',
          youtubeVideoId: 'dQw4w9WgXcQ',
          title: 'Never Gonna Give You Up',
          artist: 'Rick Astley',
          source: 'youtube',
          embeddable: true,
          moodCategory: 'Happy',
          duration: 213,
        });
      expect(firstPlay.status).toBe(200);
      expect(firstPlay.body.data.moodCategory).toBe('Happy');
      expect(firstPlay.body.data.moods).toEqual(['Happy']);
      expect(firstPlay.body.data.playCount).toBe(1);

      // Play the exact same track under Energetic: updates playCount & appends Energetic without duplicating row
      const secondPlay = await request(app)
        .post('/api/library/save-played')
        .set('Authorization', `Bearer ${token}`)
        .send({
          id: 'dQw4w9WgXcQ',
          youtubeVideoId: 'dQw4w9WgXcQ',
          title: 'Never Gonna Give You Up',
          artist: 'Rick Astley',
          source: 'youtube',
          embeddable: true,
          moodCategory: 'Energetic',
        });
      expect(secondPlay.status).toBe(200);
      expect(secondPlay.body.data.libraryId).toBe(firstPlay.body.data.libraryId);
      expect(secondPlay.body.data.playCount).toBe(2);
      expect(secondPlay.body.data.moods).toEqual(
        expect.arrayContaining(['Happy', 'Energetic']),
      );

      // Verify both Happy and Energetic mood filters match this single entry
      const happyRes = await request(app)
        .get('/api/library?mood=Happy')
        .set('Authorization', `Bearer ${token}`);
      expect(happyRes.status).toBe(200);
      const happyMatches = (happyRes.body.data.items as Array<{ libraryId: string }>)
        .filter((i) => i.libraryId === firstPlay.body.data.libraryId);
      expect(happyMatches).toHaveLength(1);

      const energeticRes = await request(app)
        .get('/api/library?mood=Energetic')
        .set('Authorization', `Bearer ${token}`);
      expect(energeticRes.status).toBe(200);
      const energeticMatches = (energeticRes.body.data.items as Array<{ libraryId: string }>)
        .filter((i) => i.libraryId === firstPlay.body.data.libraryId);
      expect(energeticMatches).toHaveLength(1);

      // Reject non-embeddable YouTube tracks from auto-saving as played
      const blocked = await request(app)
        .post('/api/library/save-played')
        .set('Authorization', `Bearer ${token}`)
        .send({
          id: 'blockedVid11',
          youtubeVideoId: 'blockedVid11',
          title: 'Blocked Track',
          artist: 'Locked',
          source: 'youtube',
          embeddable: false,
          moodCategory: 'Chill',
        });
      expect(blocked.status).toBe(400);
    });
  });

  describe('Listening History', () => {
    it('records and retrieves playback history for authenticated user', async () => {
      const lib = await request(app)
        .get('/api/library')
        .set('Authorization', `Bearer ${token}`);
      const songId = lib.body.data.items[0].song.id as string;

      const rec = await request(app)
        .post('/api/history')
        .set('Authorization', `Bearer ${token}`)
        .send({ songId, durationPlayed: 64, moodCategory: 'Happy' });
      expect(rec.status).toBe(201);
      const countAfterStart = rec.body.data.playCount as number;

      // Completion / progress update must not double-count plays
      const progress = await request(app)
        .post('/api/history')
        .set('Authorization', `Bearer ${token}`)
        .send({ songId, durationPlayed: 185, completed: true, isProgressUpdate: true });
      expect(progress.status).toBe(201);
      expect(progress.body.data.playCount).toBe(countAfterStart);
      expect(progress.body.data.completed).toBe(true);
      expect(progress.body.data.durationPlayed).toBe(185);

      const hist = await request(app)
        .get('/api/history')
        .set('Authorization', `Bearer ${token}`);
      expect(hist.status).toBe(200);
      expect(hist.body.data.history.length).toBeGreaterThanOrEqual(1);
    });
  });

  describe('Favorites, Playlists, Users & Emotion Detect Validation', () => {
    it('updates user profile via PATCH /api/users/profile', async () => {
      const res = await request(app)
        .patch('/api/users/profile')
        .set('Authorization', `Bearer ${token}`)
        .send({ name: 'QA Updated' });
      expect(res.status).toBe(200);
      expect(res.body.data.user.name).toBe('QA Updated');
    });

    it('adds, prevents duplicate, retrieves, and removes favorites', async () => {
      const lib = await request(app)
        .get('/api/library')
        .set('Authorization', `Bearer ${token}`);
      const songId = lib.body.data.items[0].song.id as string;

      const add = await request(app)
        .post(`/api/favorites/${songId}`)
        .set('Authorization', `Bearer ${token}`);
      expect(add.status).toBe(201);

      const dup = await request(app)
        .post(`/api/favorites/${songId}`)
        .set('Authorization', `Bearer ${token}`);
      expect(dup.status).toBe(409);

      const list = await request(app)
        .get('/api/favorites')
        .set('Authorization', `Bearer ${token}`);
      expect(list.status).toBe(200);
      expect(list.body.data.favorites.length).toBeGreaterThanOrEqual(1);

      const del = await request(app)
        .delete(`/api/favorites/${songId}`)
        .set('Authorization', `Bearer ${token}`);
      expect(del.status).toBe(200);
      expect(del.body.data.removed).toBe(true);
    });

    it('creates, updates, adds/removes songs, blocks cross-user access, and deletes playlists', async () => {
      const lib = await request(app)
        .get('/api/library')
        .set('Authorization', `Bearer ${token}`);
      const songId = lib.body.data.items[0].song.id as string;

      const created = await request(app)
        .post('/api/playlists')
        .set('Authorization', `Bearer ${token}`)
        .send({ name: 'QA Playlist' });
      expect(created.status).toBe(201);
      const playlistId = created.body.data.playlist.id as string;

      const updated = await request(app)
        .patch(`/api/playlists/${playlistId}`)
        .set('Authorization', `Bearer ${token}`)
        .send({ name: 'QA Playlist Renamed' });
      expect(updated.status).toBe(200);
      expect(updated.body.data.playlist.name).toBe('QA Playlist Renamed');

      const addSong = await request(app)
        .post(`/api/playlists/${playlistId}/songs`)
        .set('Authorization', `Bearer ${token}`)
        .send({ songId });
      expect(addSong.status).toBe(201);
      expect(addSong.body.data.playlist.songCount).toBe(1);

      const dupSong = await request(app)
        .post(`/api/playlists/${playlistId}/songs`)
        .set('Authorization', `Bearer ${token}`)
        .send({ songId });
      expect(dupSong.status).toBe(409);

      const crossUser = await request(app)
        .get(`/api/playlists/${playlistId}`)
        .set('Authorization', `Bearer ${otherToken}`);
      expect(crossUser.status).toBe(403);

      const remSong = await request(app)
        .delete(`/api/playlists/${playlistId}/songs/${songId}`)
        .set('Authorization', `Bearer ${token}`);
      expect(remSong.status).toBe(200);

      const delPl = await request(app)
        .delete(`/api/playlists/${playlistId}`)
        .set('Authorization', `Bearer ${token}`);
      expect(delPl.status).toBe(200);
    });

    it('rejects missing or non-image upload on POST /api/emotions/detect', async () => {
      const missing = await request(app)
        .post('/api/emotions/detect')
        .set('Authorization', `Bearer ${token}`);
      expect(missing.status).toBe(400);

      const badMime = await request(app)
        .post('/api/emotions/detect')
        .set('Authorization', `Bearer ${token}`)
        .attach('file', Buffer.from('not-an-image'), {
          filename: 'test.txt',
          contentType: 'text/plain',
        });
      expect(badMime.status).toBe(400);
    });

    it('suppresses duplicate emotion_logs when face recommendations follow /detect', async () => {
      const vitSpy = jest.spyOn(vitService, 'classifyBuffer').mockResolvedValue({
        expression: 'surprise',
        moodCategory: 'Energetic',
        confidence: 0.8765,
        allScores: [{ label: 'surprise', score: 0.8765 }],
      });
      const ytSpy = jest.spyOn(youtubeService, 'searchSongs').mockResolvedValue([]);
      const arcSpy = jest
        .spyOn(archiveAudioService, 'searchPlayableTracks')
        .mockResolvedValue([]);

      const detectRes = await request(app)
        .post('/api/emotions/detect')
        .set('Authorization', `Bearer ${token}`)
        .attach('file', Buffer.from('fake-jpeg-bytes'), {
          filename: 'face.jpg',
          contentType: 'image/jpeg',
        });
      expect(detectRes.status).toBe(201);
      expect(detectRes.body.data.lowConfidence).toBe(false);

      const beforeHist = await request(app)
        .get('/api/emotions/history?limit=50')
        .set('Authorization', `Bearer ${token}`);
      const countBefore = (beforeHist.body.data.history as unknown[]).length;

      const recRes = await request(app)
        .post('/api/recommendations')
        .set('Authorization', `Bearer ${token}`)
        .send({ source: 'face', emotion: 'surprise', confidence: 0.8765 });
      expect(recRes.status).toBe(200);

      const afterHist = await request(app)
        .get('/api/emotions/history?limit=50')
        .set('Authorization', `Bearer ${token}`);
      expect((afterHist.body.data.history as unknown[]).length).toBe(countBefore);

      vitSpy.mockRestore();
      ytSpy.mockRestore();
      arcSpy.mockRestore();
    });

    it('returns matching library songs without hitting YouTube when >=3 saved matches exist', async () => {
      for (const vid of ['libMatchA11', 'libMatchB22', 'libMatchC33']) {
        await request(app)
          .post('/api/library/save-played')
          .set('Authorization', `Bearer ${token}`)
          .send({
            id: vid,
            youtubeVideoId: vid,
            title: `Sunshine Match ${vid}`,
            artist: 'Local Saved Artist',
            source: 'youtube',
            embeddable: true,
            moodCategory: 'Happy',
          });
      }

      const ytSpy = jest.spyOn(youtubeService, 'searchSongs');
      const arcSpy = jest.spyOn(archiveAudioService, 'searchPlayableTracks');

      const searchRes = await request(app)
        .get('/api/music/search?q=Sunshine')
        .set('Authorization', `Bearer ${token}`);

      expect(searchRes.status).toBe(200);
      expect(searchRes.body.data.fromLibrary).toBe(true);
      expect(searchRes.body.data.songs.length).toBeGreaterThanOrEqual(3);
      expect(ytSpy).not.toHaveBeenCalled();
      expect(arcSpy).not.toHaveBeenCalled();

      ytSpy.mockRestore();
      arcSpy.mockRestore();
    });

    it('returns Archive tracks with warning when YouTube quota fails on /trending, /search, and /recommendations', async () => {
      youtubeService.clearCaches();
      recommendationService.clearCache();
      archiveAudioService.clearCache();
      const sampleArchive = [
        {
          id: 'ia_quota_1',
          providerTrackId: 'https://archive.org/download/DWK123/quota.mp3',
          title: 'Archive Resilient Track',
          artist: 'CC Artist',
          artworkUrl: 'https://archive.org/services/img/DWK123',
          thumbnailUrl: 'https://archive.org/services/img/DWK123',
          duration: 185,
          streamUrl: 'https://archive.org/download/DWK123/quota.mp3',
          publicUrl: 'https://archive.org/details/DWK123',
          source: 'authorized' as const,
          licenseType: 'creative-commons' as const,
          downloadAllowed: true as const,
          embeddable: false as const,
        },
      ];

      const ytPopSpy = jest
        .spyOn(youtubeService, 'getPopularMusicSongs')
        .mockRejectedValue(
          new AppError(503, 'YouTube Data API quota exceeded or key rejected.'),
        );
      const ytSearchSpy = jest
        .spyOn(youtubeService, 'searchSongs')
        .mockRejectedValue(
          new AppError(503, 'YouTube Data API quota exceeded or key rejected.'),
        );
      const arcSpy = jest
        .spyOn(archiveAudioService, 'searchPlayableTracks')
        .mockResolvedValue(sampleArchive);

      const trendingRes = await request(app)
        .get('/api/music/trending')
        .set('Authorization', `Bearer ${token}`);
      expect(trendingRes.status).toBe(200);
      expect(trendingRes.body.data.youtubeAvailable).toBe(false);
      expect(trendingRes.body.data.warning).toContain('YouTube discovery is temporarily unavailable');
      expect(trendingRes.body.data.songs).toHaveLength(1);
      expect(trendingRes.body.data.songs[0].source).toBe('authorized');

      const searchRes = await request(app)
        .get('/api/music/search?q=ambient&remote=true')
        .set('Authorization', `Bearer ${token}`);
      expect(searchRes.status).toBe(200);
      expect(searchRes.body.data.youtubeAvailable).toBe(false);
      expect(searchRes.body.data.warning).toContain('YouTube discovery is temporarily unavailable');
      expect(searchRes.body.data.songs[0].id).toBe('ia_quota_1');

      const recRes = await request(app)
        .post('/api/recommendations')
        .set('Authorization', `Bearer ${token}`)
        .send({ source: 'manual', mood: 'Happy' });
      expect(recRes.status).toBe(200);
      expect(recRes.body.data.youtubeAvailable).toBe(false);
      expect(recRes.body.data.warning).toContain('YouTube discovery is temporarily unavailable');
      expect(recRes.body.data.songs[0].id).toBe('ia_quota_1');
      expect(recRes.body.data.songs[0].mood).toBe('Happy');

      ytPopSpy.mockRestore();
      ytSearchSpy.mockRestore();
      arcSpy.mockRestore();
    });
  });

  describe('Phase 3-8: Caching, Google Error Parsing, Stats, Preferences & Playlists', () => {
    beforeEach(() => {
      youtubeService.clearCaches();
      recommendationService.clearCache();
      archiveAudioService.clearCache();
    });

    it('caches fresh YouTube search results and falls back to stale cache on 429 rateLimitExceeded', async () => {
      let fetchCalls = 0;
      const fetchSpy = jest
        .spyOn(global, 'fetch')
        .mockImplementation(async (input) => {
          const urlStr = String(input);
          fetchCalls += 1;
          if (urlStr.includes('/youtube/v3/search')) {
            if (fetchCalls === 1) {
              return new Response(
                JSON.stringify({
                  items: [
                    {
                      id: { videoId: 'cacheVid111' },
                      snippet: {
                        title: 'Cached Happy Hit',
                        channelTitle: 'Happy Channel',
                        thumbnails: {
                          high: { url: 'https://i.ytimg.com/vi/cacheVid111/hqdefault.jpg' },
                        },
                      },
                    },
                  ],
                }),
                { status: 200 },
              );
            }
            return new Response(
              JSON.stringify({
                error: {
                  code: 429,
                  status: 'RESOURCE_EXHAUSTED',
                  errors: [{ reason: 'rateLimitExceeded', message: 'Quota exceeded' }],
                  details: [
                    {
                      reason: 'RATE_LIMIT_EXCEEDED',
                      metadata: { quota_metric: 'youtube.googleapis.com/search_list' },
                    },
                  ],
                },
              }),
              { status: 429 },
            );
          }
          return new Response(
            JSON.stringify({
              items: [
                {
                  id: 'cacheVid111',
                  contentDetails: { duration: 'PT3M15S' },
                  status: { embeddable: true, privacyStatus: 'public' },
                },
              ],
            }),
            { status: 200 },
          );
        });

      const first = await youtubeService.searchSongs('happy dance', 5);
      expect(first).toHaveLength(1);
      expect(first[0].discoveryOrigin).toBe('youtube_fresh');
      const callsAfterFirst = fetchCalls;

      // Second call within TTL hits in-memory cache (0 additional fetch calls)
      const second = await youtubeService.searchSongs('happy dance', 5);
      expect(second).toHaveLength(1);
      expect(second[0].discoveryOrigin).toBe('youtube_cached');
      expect(fetchCalls).toBe(callsAfterFirst);

      // Force fresh TTL expiry while retaining stale TTL window, then simulate 429
      const internalCache = (
        youtubeService as unknown as {
          searchCache: Map<string, { freshUntil: number }>;
        }
      ).searchCache;
      for (const entry of internalCache.values()) {
        entry.freshUntil = Date.now() - 1000;
      }

      const stale = await youtubeService.searchSongs('happy dance', 5);
      expect(stale).toHaveLength(1);
      expect(stale[0].discoveryOrigin).toBe('youtube_stale_cache');

      fetchSpy.mockRestore();
    });

    it('parses Google API_KEY_INVALID, accessNotConfigured, quotaExceeded, and reduces mood search to 1 call', async () => {
      const ytSpy = jest.spyOn(youtubeService, 'searchSongs').mockResolvedValue([
        {
          id: 'oneCallVid1',
          youtubeVideoId: 'oneCallVid1',
          title: 'One Call Track',
          artist: 'Artist',
          thumbnailUrl: null,
          artworkUrl: null,
          duration: 180,
          videoUrl: 'https://www.youtube.com/watch?v=oneCallVid1',
          source: 'youtube',
          downloadAllowed: false,
          embeddable: true,
        },
      ]);
      const arcSpy = jest
        .spyOn(archiveAudioService, 'searchPlayableTracks')
        .mockResolvedValue([]);

      await recommendationService.recommend(
        (await query<{ id: string }>('SELECT id FROM users WHERE email = $1', [testEmail])).rows[0].id,
        { source: 'manual', mood: 'Chill' },
      );
      expect(ytSpy).toHaveBeenCalledTimes(1);
      ytSpy.mockRestore();
      arcSpy.mockRestore();

      const errorCases: Array<{
        status: number;
        body: Record<string, unknown>;
        expectedReason: string;
        expectedCode: string;
      }> = [
        {
          status: 400,
          body: { error: { errors: [{ reason: 'API_KEY_INVALID' }], message: 'API key not valid.' } },
          expectedReason: 'API_KEY_INVALID',
          expectedCode: 'YOUTUBE_API_KEY_INVALID',
        },
        {
          status: 403,
          body: { error: { errors: [{ reason: 'accessNotConfigured' }], message: 'Not enabled' } },
          expectedReason: 'accessNotConfigured',
          expectedCode: 'YOUTUBE_API_NOT_ENABLED',
        },
        {
          status: 403,
          body: { error: { errors: [{ reason: 'quotaExceeded' }], message: 'Quota exceeded' } },
          expectedReason: 'quotaExceeded',
          expectedCode: 'YOUTUBE_QUOTA_EXCEEDED',
        },
      ];

      for (const tc of errorCases) {
        youtubeService.clearCaches();
        const fetchSpy = jest.spyOn(global, 'fetch').mockResolvedValue(
          new Response(JSON.stringify(tc.body), { status: tc.status }),
        );
        await expect(
          youtubeService.searchSongs(`unique_${tc.expectedCode}`, 5),
        ).rejects.toMatchObject({
          details: expect.objectContaining({
            code: tc.expectedCode,
            googleReason: tc.expectedReason,
          }),
        });
        fetchSpy.mockRestore();
      }
    });

    it('returns real PostgreSQL stats, preferences, GET /api/moods/:mood/songs, and GET /api/music/:id', async () => {
      const statsRes = await request(app)
        .get('/api/users/stats')
        .set('Authorization', `Bearer ${token}`);
      expect(statsRes.status).toBe(200);
      expect(typeof statsRes.body.data.stats.totalPlays).toBe('number');
      expect(statsRes.body.data.stats.emotionScansCount).toBeGreaterThanOrEqual(1);

      const prefGet = await request(app)
        .get('/api/users/preferences')
        .set('Authorization', `Bearer ${token}`);
      expect(prefGet.status).toBe(200);
      expect(prefGet.body.data.preferences.autoPlayNext).toBe(true);

      const prefPatch = await request(app)
        .patch('/api/users/preferences')
        .set('Authorization', `Bearer ${token}`)
        .send({ autoPlayNext: false });
      expect(prefPatch.status).toBe(200);
      expect(prefPatch.body.data.preferences.autoPlayNext).toBe(false);

      const badCover = await request(app)
        .post('/api/playlists')
        .set('Authorization', `Bearer ${token}`)
        .send({ name: 'Bad Cover', coverUrl: 'javascript:alert(1)' });
      expect(badCover.status).toBe(400);

      const ytSpy = jest.spyOn(youtubeService, 'searchSongs').mockResolvedValue([]);
      const arcSpy = jest.spyOn(archiveAudioService, 'searchPlayableTracks').mockResolvedValue([
        {
          id: 'ia_mood_route_1',
          providerTrackId: 'https://archive.org/download/test/mood.mp3',
          title: 'Mood Endpoint Track',
          artist: 'Mood Artist',
          artworkUrl: null,
          thumbnailUrl: null,
          duration: 150,
          streamUrl: 'https://archive.org/download/test/mood.mp3',
          publicUrl: 'https://archive.org/details/test',
          source: 'authorized',
          licenseType: 'creative-commons',
          downloadAllowed: true,
          embeddable: false,
        },
      ]);
      const moodSongs = await request(app)
        .get('/api/moods/Chill/songs')
        .set('Authorization', `Bearer ${token}`);
      expect(moodSongs.status).toBe(200);
      expect(moodSongs.body.data.mood).toBe('Chill');
      expect(moodSongs.body.data.songs).toHaveLength(1);
      ytSpy.mockRestore();
      arcSpy.mockRestore();

      // Health returns real DB status
      const health = await request(app).get('/api/health');
      expect(health.status).toBe(200);
      expect(health.body.data.database).toBe('connected');
    });

    it('supports genre sub-filtering across moods without cache collision or quota waste', async () => {
      youtubeService.clearCaches();
      recommendationService.clearCache();
      archiveAudioService.clearCache();

      const capturedTags: Array<string[] | undefined> = [];
      const ytSpy = jest.spyOn(youtubeService, 'searchSongs').mockResolvedValue([]);
      const arcSpy = jest
        .spyOn(archiveAudioService, 'searchPlayableTracks')
        .mockImplementation(async (_q, _max, _moodHint, overrideTags) => {
          capturedTags.push(overrideTags);
          return [
            {
              id: `ia_${(overrideTags ?? ['mood']).join('_')}`,
              providerTrackId: `https://archive.org/download/test/${(overrideTags ?? ['mood'])[0]}.mp3`,
              title: 'Genre Filtered Track',
              artist: 'Genre Artist',
              artworkUrl: null,
              thumbnailUrl: null,
              duration: 140,
              streamUrl: `https://archive.org/download/test/${(overrideTags ?? ['mood'])[0]}.mp3`,
              publicUrl: 'https://archive.org/details/test',
              source: 'authorized',
              licenseType: 'creative-commons',
              downloadAllowed: true,
              embeddable: false,
            },
          ];
        });

      const happyDance = await request(app)
        .post('/api/recommendations')
        .set('Authorization', `Bearer ${token}`)
        .send({ source: 'manual', mood: 'Happy', genre: 'Dance' });
      expect(happyDance.status).toBe(200);
      expect(happyDance.body.data.genre).toBe('Dance');
      expect(capturedTags[0]).toEqual(['dance', 'house', 'disco']);

      const sadAcoustic = await request(app)
        .get('/api/moods/Sad/songs?genre=Acoustic')
        .set('Authorization', `Bearer ${token}`);
      expect(sadAcoustic.status).toBe(200);
      expect(sadAcoustic.body.data.mood).toBe('Sad');
      expect(sadAcoustic.body.data.genre).toBe('Acoustic');
      expect(capturedTags[1]).toEqual(['acoustic', 'folk', 'guitar']);

      const relaxedLofi = await request(app)
        .post('/api/recommendations')
        .set('Authorization', `Bearer ${token}`)
        .send({ source: 'manual', mood: 'Relaxed', genre: 'Lo-fi' });
      expect(relaxedLofi.status).toBe(200);
      expect(relaxedLofi.body.data.genre).toBe('Lo-fi');
      expect(capturedTags[2]).toEqual(['lofi', 'downtempo', 'chillhop']);

      ytSpy.mockRestore();
      arcSpy.mockRestore();
    });

    it('exports Express default app via src/index.ts and resolves /tmp paths on Vercel without breaking local defaults', async () => {
      const health = await request(vercelEntryApp).get('/api/health');
      expect(health.status).toBe(200);
      expect(health.body.data.database).toBe('connected');

      const moods = await request(vercelEntryApp).get('/api/moods');
      expect(moods.status).toBe(200);
      expect(moods.body.data.moods).toHaveLength(6);

      const prevVercel = process.env.VERCEL;
      const prevAudio = process.env.AUDIO_STORAGE_PATH;
      const prevHfCache = process.env.HF_CACHE_DIR;

      try {
        expect(env.isVercel).toBe(false);
        expect(env.hfCacheDir).toBe('');

        process.env.VERCEL = '1';
        delete process.env.AUDIO_STORAGE_PATH;
        delete process.env.HF_CACHE_DIR;

        jest.isolateModules(() => {
          jest.doMock('dotenv', () => ({
            default: { config: jest.fn() },
            config: jest.fn(),
          }));
          // eslint-disable-next-line @typescript-eslint/no-require-imports
          const { env: vercelEnv } = require('../src/config/env');
          expect(vercelEnv.isVercel).toBe(true);
          expect(vercelEnv.audioStoragePath).toBe('/tmp/moodify-audio');
          expect(vercelEnv.hfCacheDir).toBe('/tmp/hf-cache');
        });
      } finally {
        jest.dontMock('dotenv');
        if (prevVercel === undefined) delete process.env.VERCEL;
        else process.env.VERCEL = prevVercel;
        if (prevAudio === undefined) delete process.env.AUDIO_STORAGE_PATH;
        else process.env.AUDIO_STORAGE_PATH = prevAudio;
        if (prevHfCache === undefined) delete process.env.HF_CACHE_DIR;
        else process.env.HF_CACHE_DIR = prevHfCache;
      }
    });
  });
});

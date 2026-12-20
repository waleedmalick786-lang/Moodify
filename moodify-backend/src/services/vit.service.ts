import { env } from '../config/env';
import {
  FaceExpression,
  ManualMood,
  normalizeExpression,
} from '../config/moods';
import { AppError } from '../middleware/error.middleware';

export interface VitPredictionScore {
  label: string;
  score: number;
}

export interface VitDetectionResult {
  expression: FaceExpression;
  moodCategory: ManualMood;
  confidence: number;
  allScores: VitPredictionScore[];
}

type ClassificationPipeline = (
  input: unknown,
  options?: { top_k?: number },
) => Promise<Array<{ label: string; score: number }>>;

export class VitService {
  private classifierPromise: Promise<ClassificationPipeline> | null = null;

  /**
   * Runs local inference with Hugging Face `trpakov/vit-face-expression`
   * on an in-memory image buffer. The buffer is never written to disk.
   */
  async classifyBuffer(imageBuffer: Buffer): Promise<VitDetectionResult> {
    if (!imageBuffer || imageBuffer.length === 0) {
      throw new AppError(400, 'Image file is required for emotion detection.');
    }

    try {
      const { RawImage } = await import('@huggingface/transformers');
      const classifier = await this.getClassifier();

      const blob = new Blob([new Uint8Array(imageBuffer)]);
      const rawImage = (await RawImage.fromBlob(blob)).rgb();
      // trpakov/vit-face-expression expects a square 224x224 RGB input;
      // preprocessor_config.json sets `size: 224` (shortest-edge), which breaks
      // ViT positional embeddings on non-square camera photos unless resized here.
      const resizedImage = await rawImage.resize(224, 224);
      const outputs = await classifier(resizedImage, { top_k: 7 });

      if (!Array.isArray(outputs) || outputs.length === 0) {
        throw new AppError(
          503,
          'Local ViT emotion model returned no predictions.',
        );
      }

      const sorted = [...outputs].sort((a, b) => b.score - a.score);
      const top = sorted[0];
      const mapped = normalizeExpression(top.label);
      if (!mapped) {
        throw new AppError(
          503,
          `Unexpected label "${top.label}" from ViT model.`,
        );
      }

      return {
        expression: mapped.expression,
        moodCategory: mapped.moodCategory,
        confidence: Math.min(1, Math.max(0, Number(top.score))),
        allScores: sorted.map((s) => ({
          label: s.label,
          score: Number(s.score.toFixed(4)),
        })),
      };
    } catch (err) {
      if (err instanceof AppError) throw err;
      const reason = err instanceof Error ? err.message : String(err);
      console.error('[VitService] inference error:', reason);
      throw new AppError(
        503,
        'Local ViT emotion inference is unavailable right now.',
      );
    }
  }

  private async getClassifier(): Promise<ClassificationPipeline> {
    if (!this.classifierPromise) {
      this.classifierPromise = (async () => {
        if (env.hfCacheDir && !process.env.HF_HOME) {
          process.env.HF_HOME = env.hfCacheDir;
        }
        const { pipeline, env: hfEnv } =
          await import('@huggingface/transformers');
        if (env.hfCacheDir) {
          hfEnv.cacheDir = env.hfCacheDir;
        }
        const pipe = await pipeline(
          'image-classification',
          env.huggingfaceVitModel,
        );
        return pipe as unknown as ClassificationPipeline;
      })().catch((err) => {
        this.classifierPromise = null;
        throw err;
      });
    }
    return this.classifierPromise;
  }
}

export const vitService = new VitService();

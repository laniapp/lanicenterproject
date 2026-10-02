import { spawn } from 'child_process';
import fs from 'fs/promises';
import path from 'path';
import {
  UPLOADS_ROOT,
  resolveUploadAbsPath,
  sanitizeSellerId,
  sanitizeImageStem,
  toPublicPath
} from '../utils/imageStore.js';

export const PRODUCT_VIDEO_DURATION_SEC = 10;
export const PRODUCT_VIDEO_MIN_DURATION_SEC = 1;

export class ProductVideoError extends Error {
  readonly status: number;
  readonly errorKey: string;

  constructor(message: string, errorKey: string, status = 400) {
    super(message);
    this.name = 'ProductVideoError';
    this.status = status;
    this.errorKey = errorKey;
  }
}

function runCmd(
  bin: string,
  args: string[],
  timeoutMs = 10 * 60 * 1000
): Promise<{ stdout: string; stderr: string }> {
  return new Promise((resolve, reject) => {
    const child = spawn(bin, args, { stdio: ['ignore', 'pipe', 'pipe'] });
    let stdout = '';
    let stderr = '';
    const timer = setTimeout(() => {
      child.kill('SIGKILL');
      reject(
        new ProductVideoError(
          'Video processing timed out.',
          'err_product_video_ffmpeg',
          504
        )
      );
    }, timeoutMs);

    child.stdout.on('data', (chunk) => {
      stdout += String(chunk);
    });
    child.stderr.on('data', (chunk) => {
      stderr += String(chunk);
    });
    child.on('error', (err) => {
      clearTimeout(timer);
      reject(
        new ProductVideoError(
          err.message || 'Failed to start FFmpeg.',
          'err_product_video_ffmpeg',
          500
        )
      );
    });
    child.on('close', (code) => {
      clearTimeout(timer);
      if (code === 0) {
        resolve({ stdout, stderr });
        return;
      }
      reject(
        new ProductVideoError(
          `FFmpeg failed (exit ${code}). ${stderr.slice(-400)}`,
          'err_product_video_ffmpeg',
          500
        )
      );
    });
  });
}

export async function probeVideoDurationSec(inputPath: string): Promise<number> {
  const { stdout } = await runCmd(
    'ffprobe',
    [
      '-v',
      'error',
      '-show_entries',
      'format=duration',
      '-of',
      'default=noprint_wrappers=1:nokey=1',
      inputPath
    ],
    60_000
  );
  const duration = Number.parseFloat(String(stdout || '').trim());
  if (!Number.isFinite(duration) || duration <= 0) {
    throw new ProductVideoError(
      'Could not read video duration. Use a valid MP4/MOV/AVI file.',
      'err_product_video_invalid',
      400
    );
  }
  return duration;
}

function clampClipWindow(
  startTimeSec: number,
  clipDurationSec: number,
  sourceDurationSec: number
): { startTimeSec: number; clipDurationSec: number } {
  const maxClip = Math.min(PRODUCT_VIDEO_DURATION_SEC, Math.max(PRODUCT_VIDEO_MIN_DURATION_SEC, sourceDurationSec));
  const minClip = Math.min(PRODUCT_VIDEO_MIN_DURATION_SEC, maxClip);
  let clip = Number.isFinite(clipDurationSec) ? clipDurationSec : PRODUCT_VIDEO_DURATION_SEC;
  clip = Math.min(maxClip, Math.max(minClip, clip));
  let start = Number.isFinite(startTimeSec) ? startTimeSec : 0;
  if (start < 0) start = 0;
  if (start + clip > sourceDurationSec) {
    start = Math.max(0, sourceDurationSec - clip);
  }
  return { startTimeSec: start, clipDurationSec: clip };
}

export type ProcessProductVideoResult = {
  publicUrl: string;
  relativePath: string;
  bytes: number;
  startTimeSec: number;
  durationSec: number;
};

/**
 * Trim silent HEVC clip (1–10s), scale 1080:-2 @ 60fps, CRF 33 → ~0.5–1 MB / 10s.
 * Output: /uploads/organizations/{sellerId}/videos/{productId}-{ts}.mp4
 */
export async function processProductVideoClip(opts: {
  inputPath: string;
  sellerId: string;
  productId: string;
  startTimeSec?: number;
  durationSec?: number;
}): Promise<ProcessProductVideoResult> {
  const inputPath = String(opts.inputPath || '').trim();
  if (!inputPath) {
    throw new ProductVideoError('Missing uploaded video file.', 'err_product_video_invalid', 400);
  }

  try {
    await fs.access(inputPath);
  } catch {
    throw new ProductVideoError('Uploaded video file not found.', 'err_product_video_invalid', 400);
  }

  const sourceDurationSec = await probeVideoDurationSec(inputPath);
  if (sourceDurationSec < 0.5) {
    throw new ProductVideoError(
      'Video is too short to process.',
      'err_product_video_too_short',
      400
    );
  }

  const window = clampClipWindow(
    Number(opts.startTimeSec ?? 0),
    Number(opts.durationSec ?? PRODUCT_VIDEO_DURATION_SEC),
    sourceDurationSec
  );
  const startTimeSec = window.startTimeSec;
  const clipDurationSec = window.clipDurationSec;
  const org = sanitizeSellerId(opts.sellerId);
  const stem = sanitizeImageStem(`${opts.productId}-${Date.now()}`, 'product-video');
  const dir = path.join(UPLOADS_ROOT, 'organizations', org, 'videos');
  await fs.mkdir(dir, { recursive: true });
  const filename = `${stem}.mp4`;
  const outputAbs = path.join(dir, filename);
  const relativePath = path.posix.join('uploads', 'organizations', org, 'videos', filename);

  try {
    await runCmd(
      'ffmpeg',
      [
        '-y',
        '-ss',
        String(startTimeSec),
        '-t',
        String(clipDurationSec),
        '-i',
        inputPath,
        '-c:v',
        'libx265',
        '-crf',
        '33',
        '-preset',
        'medium',
        '-tag:v',
        'hvc1',
        '-vf',
        'scale=1080:-2,fps=60',
        '-an',
        '-movflags',
        '+faststart',
        outputAbs
      ],
      12 * 60 * 1000
    );
  } catch (err) {
    try {
      await fs.unlink(outputAbs);
    } catch {
      /* ignore */
    }
    throw err;
  }

  const stat = await fs.stat(outputAbs);
  if (!stat.size) {
    try {
      await fs.unlink(outputAbs);
    } catch {
      /* ignore */
    }
    throw new ProductVideoError(
      'FFmpeg produced an empty video file.',
      'err_product_video_ffmpeg',
      500
    );
  }

  return {
    publicUrl: toPublicPath(relativePath),
    relativePath,
    bytes: stat.size,
    startTimeSec,
    durationSec: clipDurationSec
  };
}

export async function safeUnlinkTemp(filePath: string | null | undefined): Promise<void> {
  const p = String(filePath || '').trim();
  if (!p) return;
  try {
    await fs.unlink(p);
  } catch {
    /* ignore */
  }
}

/** Resolve public /uploads path to absolute disk path under UPLOADS_ROOT. */
export function absoluteUploadPath(publicUrl: string): string | null {
  return resolveUploadAbsPath(publicUrl);
}

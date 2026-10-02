import fs from 'fs';
import os from 'os';
import path from 'path';
import multer from 'multer';

const storage = multer.diskStorage({
  destination: (_req, _file, cb) => {
    const dir = path.join(os.tmpdir(), 'lanicenter-product-videos');
    try {
      fs.mkdirSync(dir, { recursive: true });
    } catch {
      /* ignore */
    }
    cb(null, dir);
  },
  filename: (_req, file, cb) => {
    const safe = String(file.originalname || 'clip.mp4').replace(/[^\w.\-]+/g, '_').slice(0, 80);
    cb(null, `${Date.now()}-${safe}`);
  }
});

function videoFileFilter(
  _req: Express.Request,
  file: Express.Multer.File,
  cb: multer.FileFilterCallback
) {
  const okMime = String(file.mimetype || '').startsWith('video/');
  const okExt = /\.(mp4|mov|avi|m4v|webm)$/i.test(file.originalname || '');
  if (okMime || okExt) {
    cb(null, true);
    return;
  }
  cb(new Error('Invalid video file type'));
}

export const productVideoUpload = multer({
  storage,
  limits: { fileSize: 200 * 1024 * 1024 },
  fileFilter: videoFileFilter
}).single('video');

import {
  Controller,
  Post,
  UploadedFile,
  UseGuards,
  UseInterceptors,
  Get,
  Param,
  Res,
  BadRequestException,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { diskStorage } from 'multer';
import { Response } from 'express';
import * as path from 'path';
import * as fs from 'fs';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';

const uploadDir = path.join(process.cwd(), 'uploads');

@Controller('images')
export class ImagesController {
  @Post('upload')
  @UseGuards(JwtAuthGuard)
  @UseInterceptors(
    FileInterceptor('file', {
      storage: diskStorage({
        destination: (_req, _file, cb) => {
          fs.mkdirSync(uploadDir, { recursive: true });
          cb(null, uploadDir);
        },
        filename: (_req, file, cb) => {
          const safe = file.originalname.replace(/[^a-zA-Z0-9._-]/g, '_');
          cb(null, `${Date.now()}_${safe}`);
        },
      }),
      limits: { fileSize: 12 * 1024 * 1024 },
    }),
  )
  upload(@UploadedFile() file: Express.Multer.File) {
    if (!file) throw new BadRequestException('file required');
    return {
      path: file.filename,
      url: `/images/${file.filename}`,
      size: file.size,
    };
  }

  @Get(':name')
  get(@Param('name') name: string, @Res() res: Response) {
    const safe = path.basename(name);
    const full = path.join(uploadDir, safe);
    if (!fs.existsSync(full)) {
      return res.status(404).json({ message: 'Not found' });
    }
    return res.sendFile(full);
  }
}

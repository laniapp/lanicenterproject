import { Controller, Get, Post, Req, UseGuards, ForbiddenException } from '@nestjs/common';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { DatabaseService } from '../common/database.service';
import * as fs from 'fs';
import * as path from 'path';
import { exec } from 'child_process';
import { promisify } from 'util';

const execAsync = promisify(exec);

@Controller('admin')
@UseGuards(JwtAuthGuard)
export class AdminController {
  constructor(private readonly db: DatabaseService) {}

  private assertAdmin(req: { user?: { role?: string } }) {
    if (req.user?.role !== 'admin') {
      throw new ForbiddenException('Admin only');
    }
  }

  @Get('status')
  async status(@Req() req: { user?: { role?: string } }) {
    this.assertAdmin(req);
    const changes = await this.db.query(
      `SELECT COALESCE(MAX(seq),0) AS max, COUNT(*)::int AS count FROM sync_changes`,
    );
    const devices = await this.db.query(`SELECT COUNT(*)::int AS count FROM devices`);
    return {
      syncMaxSeq: Number(changes.rows[0].max),
      syncChangeCount: Number(changes.rows[0].count),
      deviceCount: Number(devices.rows[0].count),
      publicApiUrl: process.env.PUBLIC_API_URL || null,
      time: new Date().toISOString(),
    };
  }

  @Post('backup')
  async backup(@Req() req: { user?: { role?: string } }) {
    this.assertAdmin(req);
    const dir = path.join(process.cwd(), 'backups');
    fs.mkdirSync(dir, { recursive: true });
    const stamp = new Date().toISOString().replace(/[:.]/g, '-');
    const file = path.join(dir, `sana_pg_${stamp}.sql`);
    const url = process.env.DATABASE_URL || '';
    // Prefer pg_dump when available in the container/host
    try {
      await execAsync(`pg_dump "${url}" -f "${file}"`);
      return { ok: true, file: path.basename(file), method: 'pg_dump' };
    } catch {
      // Fallback: dump key table counts as JSON snapshot marker
      const marker = path.join(dir, `sana_meta_${stamp}.json`);
      const tables = await this.db.query(
        `SELECT relname AS table, n_live_tup::int AS approx_rows
         FROM pg_stat_user_tables ORDER BY relname`,
      );
      fs.writeFileSync(
        marker,
        JSON.stringify({ createdAt: new Date().toISOString(), tables: tables.rows }, null, 2),
      );
      return {
        ok: true,
        file: path.basename(marker),
        method: 'meta_fallback',
        note: 'Install postgresql-client in image for full SQL dumps',
      };
    }
  }
}

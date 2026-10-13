import {
  Body,
  Controller,
  ForbiddenException,
  Get,
  Param,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import {
  IsBoolean,
  IsObject,
  IsOptional,
  IsString,
  IsNumber,
} from 'class-validator';
import { randomUUID } from 'crypto';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { DatabaseService } from '../common/database.service';
import { PLATFORM_INTERNAL_SELLER_ID } from '../common/tenant.constants';

class RegisterDeviceDto {
  @IsString()
  id!: string;

  @IsOptional()
  @IsString()
  name?: string;

  @IsOptional()
  @IsString()
  platform?: string;

  @IsOptional()
  @IsString()
  appVersion?: string;

  @IsOptional()
  @IsString()
  label?: string;

  @IsOptional()
  @IsNumber()
  pendingOutbox?: number;

  @IsOptional()
  @IsString()
  lastError?: string;

  @IsOptional()
  @IsNumber()
  syncCursor?: number;

  @IsOptional()
  @IsBoolean()
  syncedOk?: boolean;
}

class CreateCommandDto {
  @IsString()
  command!: string;

  @IsOptional()
  @IsObject()
  payload?: Record<string, unknown>;
}

class AckCommandDto {
  @IsOptional()
  @IsString()
  result?: string;

  @IsOptional()
  @IsString()
  status?: string;
}

class CreateReleaseDto {
  @IsString()
  version!: string;

  @IsOptional()
  @IsString()
  platform?: string;

  @IsOptional()
  @IsString()
  title?: string;

  @IsOptional()
  @IsString()
  notes?: string;

  @IsOptional()
  @IsString()
  downloadUrl?: string;

  @IsOptional()
  @IsBoolean()
  forceUpdate?: boolean;

  @IsOptional()
  @IsBoolean()
  notifyAllDevices?: boolean;
}

class UpdateDeviceDto {
  @IsOptional()
  @IsString()
  label?: string;

  @IsOptional()
  @IsString()
  status?: string;
}

@Controller('devices')
@UseGuards(JwtAuthGuard)
export class DevicesController {
  constructor(private readonly db: DatabaseService) {}

  private assertAdmin(req: { user?: { role?: string } }) {
    if (req.user?.role !== 'admin') {
      throw new ForbiddenException('Admin only');
    }
  }

  private async enqueueCommand(
    deviceId: string,
    command: string,
    payload: Record<string, unknown>,
    createdBy?: string,
  ) {
    const id = randomUUID();
    await this.db.query(
      `INSERT INTO device_commands (id, device_id, command, payload, created_by)
       VALUES ($1,$2,$3,$4::jsonb,$5)`,
      [id, deviceId, command, JSON.stringify(payload || {}), createdBy || null],
    );
    return id;
  }

  private async latestRelease(platform: string) {
    const res = await this.db.query(
      `SELECT * FROM app_releases
       WHERE active = TRUE AND (platform = $1 OR platform = 'all')
       ORDER BY created_at DESC
       LIMIT 1`,
      [platform],
    );
    if (!res.rowCount) return null;
    const r = res.rows[0];
    return {
      id: r.id,
      version: r.version,
      platform: r.platform,
      title: r.title,
      notes: r.notes,
      downloadUrl: r.download_url,
      forceUpdate: r.force_update,
      createdAt: r.created_at,
    };
  }

  @Post('register')
  async register(
    @Body() dto: RegisterDeviceDto,
    @Req() req: { user?: { sellerId?: string } },
  ) {
    const sellerId = String(
      req.user?.sellerId || PLATFORM_INTERNAL_SELLER_ID,
    ).trim();
    const existing = await this.db.query(
      `SELECT status, seller_id FROM devices WHERE id = $1`,
      [dto.id],
    );
    if (existing.rowCount) {
      const st = existing.rows[0].status;
      if (st === 'blocked') {
        throw new ForbiddenException('Device is blocked by admin');
      }
      if (st === 'wiped') {
        throw new ForbiddenException(
          'Device was wiped — admin must Restore it in Device Security before sync can resume',
        );
      }
      const bound = String(existing.rows[0].seller_id || '').trim();
      if (bound && bound !== sellerId) {
        throw new ForbiddenException('Device is bound to another seller shop');
      }
    }

    await this.db.query(
      `INSERT INTO devices (
         id, name, platform, app_version, label, pending_outbox, last_error,
         sync_cursor, last_seen_at, last_sync_at, status, updated_at, seller_id
       ) VALUES (
         $1,$2,$3,$4,$5,COALESCE($6,0),$7,COALESCE($8,0),NOW(),
         CASE WHEN $9 = true THEN NOW() ELSE NULL END,
         'active', NOW(), $10
       )
       ON CONFLICT (id) DO UPDATE SET
         name = COALESCE(EXCLUDED.name, devices.name),
         platform = COALESCE(EXCLUDED.platform, devices.platform),
         app_version = COALESCE(EXCLUDED.app_version, devices.app_version),
         label = COALESCE(EXCLUDED.label, devices.label),
         pending_outbox = COALESCE(EXCLUDED.pending_outbox, devices.pending_outbox),
         last_error = EXCLUDED.last_error,
         sync_cursor = COALESCE(EXCLUDED.sync_cursor, devices.sync_cursor),
         last_seen_at = NOW(),
         last_sync_at = CASE
           WHEN $9 = true THEN NOW()
           ELSE devices.last_sync_at
         END,
         seller_id = COALESCE(devices.seller_id, EXCLUDED.seller_id),
         updated_at = NOW()`,
      [
        dto.id,
        dto.name || null,
        dto.platform || null,
        dto.appVersion || null,
        dto.label || null,
        dto.pendingOutbox ?? null,
        dto.lastError ?? null,
        dto.syncCursor ?? null,
        dto.syncedOk === true,
        sellerId,
      ],
    );

    const pending = await this.db.query(
      `SELECT id, command, payload, created_at
       FROM device_commands
       WHERE device_id = $1 AND status = 'pending'
       ORDER BY created_at ASC
       LIMIT 20`,
      [dto.id],
    );

    return {
      ok: true,
      deviceId: dto.id,
      commands: pending.rows.map((r) => ({
        id: r.id,
        command: r.command,
        payload: r.payload,
        createdAt: r.created_at,
      })),
      latestRelease: await this.latestRelease(dto.platform || 'all'),
    };
  }

  @Get()
  async list(@Req() req: { user?: { role?: string } }) {
    this.assertAdmin(req);
    const res = await this.db.query(
      `SELECT d.*,
         (SELECT COUNT(*)::int FROM device_commands c
           WHERE c.device_id = d.id AND c.status = 'pending') AS pending_commands
       FROM devices d
       ORDER BY d.last_seen_at DESC NULLS LAST, d.created_at DESC`,
    );
    const now = Date.now();
    return {
      devices: res.rows.map((r) => {
        const lastSeen = r.last_seen_at ? new Date(r.last_seen_at).getTime() : 0;
        const online = lastSeen > 0 && now - lastSeen < 2 * 60 * 1000;
        return {
          id: r.id,
          name: r.name,
          label: r.label,
          platform: r.platform,
          appVersion: r.app_version,
          status: r.status || 'active',
          pendingOutbox: Number(r.pending_outbox || 0),
          pendingCommands: Number(r.pending_commands || 0),
          lastError: r.last_error,
          syncCursor: r.sync_cursor ? Number(r.sync_cursor) : 0,
          lastSeenAt: r.last_seen_at,
          lastSyncAt: r.last_sync_at,
          createdAt: r.created_at,
          online,
        };
      }),
    };
  }

  @Get('me/commands')
  async myCommands(@Query('deviceId') deviceId: string) {
    if (!deviceId) return { commands: [] };
    const pending = await this.db.query(
      `SELECT id, command, payload, created_at
       FROM device_commands
       WHERE device_id = $1 AND status = 'pending'
       ORDER BY created_at ASC
       LIMIT 20`,
      [deviceId],
    );
    return {
      commands: pending.rows.map((r) => ({
        id: r.id,
        command: r.command,
        payload: r.payload,
        createdAt: r.created_at,
      })),
    };
  }

  @Get('releases/latest')
  async getLatestRelease(@Query('platform') platform?: string) {
    return { release: await this.latestRelease(platform || 'all') };
  }

  @Get('releases')
  async listReleases(@Req() req: { user?: { role?: string } }) {
    this.assertAdmin(req);
    const res = await this.db.query(
      `SELECT * FROM app_releases ORDER BY created_at DESC LIMIT 50`,
    );
    return {
      releases: res.rows.map((r) => ({
        id: r.id,
        version: r.version,
        platform: r.platform,
        title: r.title,
        notes: r.notes,
        downloadUrl: r.download_url,
        forceUpdate: r.force_update,
        active: r.active,
        createdAt: r.created_at,
      })),
    };
  }

  @Post('releases')
  async createRelease(
    @Body() dto: CreateReleaseDto,
    @Req() req: { user?: { role?: string; userId?: string } },
  ) {
    this.assertAdmin(req);
    const id = randomUUID();
    await this.db.query(
      `UPDATE app_releases SET active = FALSE
       WHERE active = TRUE AND (platform = $1 OR platform = 'all' OR $1 = 'all')`,
      [dto.platform || 'all'],
    );
    await this.db.query(
      `INSERT INTO app_releases
         (id, version, platform, title, notes, download_url, force_update, active)
       VALUES ($1,$2,$3,$4,$5,$6,$7,TRUE)`,
      [
        id,
        dto.version,
        dto.platform || 'all',
        dto.title || null,
        dto.notes || null,
        dto.downloadUrl || null,
        dto.forceUpdate === true,
      ],
    );

    let notified = 0;
    if (dto.notifyAllDevices !== false) {
      const devices = await this.db.query(
        `SELECT id FROM devices WHERE COALESCE(status,'active') = 'active'`,
      );
      for (const d of devices.rows) {
        await this.enqueueCommand(
          d.id,
          'show_update',
          {
            version: dto.version,
            title: dto.title,
            notes: dto.notes,
            downloadUrl: dto.downloadUrl,
            forceUpdate: dto.forceUpdate === true,
          },
          req.user?.userId,
        );
        notified += 1;
      }
    }

    return { ok: true, id, notified };
  }

  @Post('commands/:commandId/ack')
  async ackCommand(
    @Param('commandId') commandId: string,
    @Body() dto: AckCommandDto,
  ) {
    await this.db.query(
      `UPDATE device_commands
       SET status = $2, result = $3, acked_at = NOW()
       WHERE id = $1`,
      [commandId, dto.status === 'failed' ? 'failed' : 'acked', dto.result || null],
    );
    return { ok: true };
  }

  @Post(':id/update')
  async updateDevice(
    @Param('id') id: string,
    @Body() dto: UpdateDeviceDto,
    @Req() req: { user?: { role?: string; userId?: string } },
  ) {
    this.assertAdmin(req);
    if (dto.status === 'blocked' || dto.status === 'active') {
      const prev = await this.db.query(`SELECT status FROM devices WHERE id = $1`, [id]);
      const wasWiped = (prev.rowCount ?? 0) > 0 && prev.rows[0].status === 'wiped';

      await this.db.query(
        `UPDATE devices SET status = $2, updated_at = NOW() WHERE id = $1`,
        [id, dto.status],
      );
      if (dto.status === 'blocked') {
        await this.enqueueCommand(id, 'block', {}, req.user?.userId);
      } else {
        // Restore / unblock: allow sync again (also undoes wiped).
        await this.db.query(
          `UPDATE device_commands
           SET status = 'cancelled', result = 'cancelled_on_restore', acked_at = NOW()
           WHERE device_id = $1 AND status = 'pending' AND command = 'wipe_data'`,
          [id],
        );
        await this.enqueueCommand(id, 'unblock', {}, req.user?.userId);
        if (wasWiped) {
          await this.enqueueCommand(id, 'force_full_resync', {}, req.user?.userId);
        }
      }
    }
    if (dto.label !== undefined) {
      await this.db.query(
        `UPDATE devices SET label = $2, updated_at = NOW() WHERE id = $1`,
        [id, dto.label],
      );
    }
    return { ok: true };
  }

  /** Explicit restore after wipe (same as setting status=active). */
  @Post(':id/restore')
  async restoreDevice(
    @Param('id') id: string,
    @Req() req: { user?: { role?: string; userId?: string } },
  ) {
    this.assertAdmin(req);
    return this.updateDevice(id, { status: 'active' }, req);
  }

  @Post(':id/commands')
  async createCommand(
    @Param('id') id: string,
    @Body() dto: CreateCommandDto,
    @Req() req: { user?: { role?: string; userId?: string } },
  ) {
    this.assertAdmin(req);
    const allowed = new Set([
      'force_sync',
      'wipe_data',
      'block',
      'unblock',
      'show_update',
      'clear_session',
      'force_full_resync',
    ]);
    if (!allowed.has(dto.command)) {
      throw new ForbiddenException(`Unknown command: ${dto.command}`);
    }
    if (dto.command === 'block') {
      await this.db.query(
        `UPDATE devices SET status = 'blocked', updated_at = NOW() WHERE id = $1`,
        [id],
      );
    }
    if (dto.command === 'unblock') {
      await this.db.query(
        `UPDATE devices SET status = 'active', updated_at = NOW() WHERE id = $1`,
        [id],
      );
    }
    if (dto.command === 'wipe_data') {
      await this.db.query(
        `UPDATE devices SET status = 'wiped', updated_at = NOW() WHERE id = $1`,
        [id],
      );
    }
    const commandId = await this.enqueueCommand(
      id,
      dto.command,
      dto.payload || {},
      req.user?.userId,
    );
    return { ok: true, commandId };
  }

  @Post(':id/remove')
  async removeDevice(
    @Param('id') id: string,
    @Req() req: { user?: { role?: string; userId?: string } },
  ) {
    this.assertAdmin(req);
    await this.enqueueCommand(id, 'wipe_data', { removeAppHint: true }, req.user?.userId);
    await this.db.query(
      `UPDATE devices SET status = 'wiped', updated_at = NOW() WHERE id = $1`,
      [id],
    );
    return { ok: true };
  }
}

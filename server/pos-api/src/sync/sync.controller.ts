import {
  Body,
  Controller,
  Get,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import {
  Allow,
  IsArray,
  IsNumber,
  IsObject,
  IsOptional,
  IsString,
  ValidateNested,
} from 'class-validator';
import { Type } from 'class-transformer';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { SyncService } from './sync.service';

class SyncChangeDto {
  @IsString()
  entityType!: string;

  @IsString()
  entityId!: string;

  @IsString()
  operation!: string; // upsert | delete

  /** Required — without a decorator, ValidationPipe whitelist strips this and pushes write empty rows. */
  @Allow()
  @IsObject()
  payload!: Record<string, unknown>;

  @IsOptional()
  @IsString()
  deviceId?: string;

  @IsOptional()
  @IsNumber()
  rowVersion?: number;

  @IsOptional()
  @IsString()
  updatedAt?: string;
}

class PushDto {
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => SyncChangeDto)
  changes!: SyncChangeDto[];
}

@Controller('sync')
@UseGuards(JwtAuthGuard)
export class SyncController {
  constructor(private readonly sync: SyncService) {}

  @Post('push')
  push(@Body() dto: PushDto, @Req() req: { user: { userId: string } }) {
    return this.sync.push(dto.changes, req.user.userId);
  }

  @Get('pull')
  pull(
    @Query('since') since?: string,
    @Query('limit') limit?: string,
  ) {
    return this.sync.pull(Number(since || 0), Number(limit || 500));
  }

  @Get('snapshot')
  snapshot(@Query('entities') entities?: string) {
    const list = entities
      ? entities.split(',').map((e) => e.trim()).filter(Boolean)
      : undefined;
    return this.sync.snapshot(list);
  }

  @Post('force-resync-token')
  forceResync() {
    return this.sync.createForceResyncMarker();
  }
}

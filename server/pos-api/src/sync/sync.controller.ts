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
import { PLATFORM_INTERNAL_SELLER_ID } from '../common/tenant.constants';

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

type AuthedReq = {
  user: { userId: string; sellerId?: string };
};

@Controller('sync')
@UseGuards(JwtAuthGuard)
export class SyncController {
  constructor(private readonly sync: SyncService) {}

  private sellerId(req: AuthedReq) {
    return String(req.user?.sellerId || PLATFORM_INTERNAL_SELLER_ID);
  }

  @Post('push')
  push(@Body() dto: PushDto, @Req() req: AuthedReq) {
    return this.sync.push(dto.changes, req.user.userId, this.sellerId(req));
  }

  @Get('pull')
  pull(
    @Req() req: AuthedReq,
    @Query('since') since?: string,
    @Query('limit') limit?: string,
  ) {
    return this.sync.pull(
      Number(since || 0),
      Number(limit || 500),
      this.sellerId(req),
    );
  }

  @Get('snapshot')
  snapshot(@Req() req: AuthedReq, @Query('entities') entities?: string) {
    const list = entities
      ? entities.split(',').map((e) => e.trim()).filter(Boolean)
      : undefined;
    return this.sync.snapshot(list, this.sellerId(req));
  }

  @Post('force-resync-token')
  forceResync(@Req() req: AuthedReq) {
    return this.sync.createForceResyncMarker(this.sellerId(req));
  }
}

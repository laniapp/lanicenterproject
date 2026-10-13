import {
  Body,
  Controller,
  Headers,
  Post,
  UnauthorizedException,
} from '@nestjs/common';
import { IsOptional, IsString, MinLength } from 'class-validator';
import { AuthService } from './auth.service';

class LoginDto {
  @IsString()
  username!: string;

  @IsString()
  @MinLength(1)
  password!: string;

  @IsOptional()
  @IsString()
  sellerId?: string;
}

class RefreshDto {
  @IsString()
  refreshToken!: string;
}

class BootstrapDto {
  @IsString()
  sellerId!: string;

  @IsString()
  staffId!: string;

  @IsString()
  username!: string;

  @IsOptional()
  @IsString()
  name?: string;

  @IsOptional()
  @IsString()
  phoneNumber?: string;
}

@Controller('auth')
export class AuthController {
  constructor(private readonly auth: AuthService) {}

  @Post('login')
  login(@Body() dto: LoginDto) {
    return this.auth.login(dto.username, dto.password, dto.sellerId);
  }

  @Post('refresh')
  refresh(@Body() dto: RefreshDto) {
    return this.auth.refresh(dto.refreshToken);
  }

  /** Main API only — shared secret header. Provisions seller shop admin + Nest JWT. */
  @Post('seller-bootstrap')
  sellerBootstrap(
    @Body() dto: BootstrapDto,
    @Headers('x-pos-bootstrap-secret') secret?: string,
  ) {
    const expected = String(
      process.env.POS_BOOTSTRAP_SECRET || process.env.JWT_SECRET || '',
    ).trim();
    if (!expected || String(secret || '').trim() !== expected) {
      throw new UnauthorizedException('Invalid bootstrap secret');
    }
    return this.auth.bootstrapFromSeller(dto);
  }
}

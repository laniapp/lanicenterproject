import { Injectable } from '@nestjs/common';
import { PassportStrategy } from '@nestjs/passport';
import { ExtractJwt, Strategy } from 'passport-jwt';
import { PLATFORM_INTERNAL_SELLER_ID } from '../common/tenant.constants';

@Injectable()
export class JwtStrategy extends PassportStrategy(Strategy) {
  constructor() {
    super({
      jwtFromRequest: ExtractJwt.fromAuthHeaderAsBearerToken(),
      ignoreExpiration: false,
      secretOrKey: process.env.JWT_SECRET || 'change-me-lani-center-jwt',
    });
  }

  validate(payload: {
    sub: string;
    username: string;
    role: string;
    sellerId?: string;
  }) {
    return {
      userId: payload.sub,
      username: payload.username,
      role: payload.role,
      sellerId: String(payload.sellerId || PLATFORM_INTERNAL_SELLER_ID),
    };
  }
}

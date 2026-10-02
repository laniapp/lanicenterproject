import { Injectable, UnauthorizedException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import * as bcrypt from 'bcryptjs';
import { DatabaseService } from '../common/database.service';

@Injectable()
export class AuthService {
  constructor(
    private readonly db: DatabaseService,
    private readonly jwt: JwtService,
  ) {}

  async login(username: string, password: string) {
    const res = await this.db.query(
      `SELECT id, username, password_hash, role, name, phone_number, id_number, is_hidden
       FROM users WHERE username = $1 AND deleted_at IS NULL`,
      [username],
    );
    if (!res.rowCount) throw new UnauthorizedException('Invalid credentials');
    const user = res.rows[0];
    const ok = await bcrypt.compare(password, user.password_hash);
    if (!ok) throw new UnauthorizedException('Invalid credentials');

    const payload = {
      sub: user.id,
      username: user.username,
      role: user.role,
    };
    const accessToken = await this.jwt.signAsync(payload, { expiresIn: '15m' });
    const refreshToken = await this.jwt.signAsync(
      { ...payload, typ: 'refresh' },
      { expiresIn: '30d' },
    );

    await this.db.query(
      `UPDATE users SET last_login = $1, updated_at = NOW() WHERE id = $2`,
      [new Date().toISOString(), user.id],
    );

    return {
      accessToken,
      refreshToken,
      user: {
        id: user.id,
        username: user.username,
        role: user.role,
        name: user.name,
        phoneNumber: user.phone_number,
        idNumber: user.id_number,
        isHidden: user.is_hidden,
      },
    };
  }

  async refresh(refreshToken: string) {
    try {
      const decoded = await this.jwt.verifyAsync(refreshToken);
      if (decoded.typ !== 'refresh') throw new Error('not refresh');
      const accessToken = await this.jwt.signAsync(
        { sub: decoded.sub, username: decoded.username, role: decoded.role },
        { expiresIn: '15m' },
      );
      return { accessToken };
    } catch {
      throw new UnauthorizedException('Invalid refresh token');
    }
  }
}

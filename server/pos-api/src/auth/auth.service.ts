import {
  Injectable,
  UnauthorizedException,
  ForbiddenException,
} from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import * as bcrypt from 'bcryptjs';
import { randomUUID } from 'crypto';
import { DatabaseService } from '../common/database.service';
import { PLATFORM_INTERNAL_SELLER_ID } from '../common/tenant.constants';

type PosUserRow = {
  id: string;
  username: string;
  password_hash?: string;
  role: string;
  name?: string | null;
  phone_number?: string | null;
  id_number?: string | null;
  is_hidden?: boolean;
  seller_id: string;
};

@Injectable()
export class AuthService {
  constructor(
    private readonly db: DatabaseService,
    private readonly jwt: JwtService,
  ) {}

  private tokensFor(user: PosUserRow) {
    const payload = {
      sub: user.id,
      username: user.username,
      role: user.role,
      sellerId: user.seller_id,
    };
    return {
      payload,
      signAccess: () => this.jwt.signAsync(payload, { expiresIn: '15m' }),
      signRefresh: () =>
        this.jwt.signAsync(
          { ...payload, typ: 'refresh' },
          { expiresIn: '30d' },
        ),
    };
  }

  async login(username: string, password: string, sellerId?: string) {
    const sid = String(sellerId || PLATFORM_INTERNAL_SELLER_ID).trim();
    const res = await this.db.query(
      `SELECT id, username, password_hash, role, name, phone_number, id_number, is_hidden, seller_id
       FROM users WHERE username = $1 AND seller_id = $2 AND deleted_at IS NULL`,
      [username, sid],
    );
    if (!res.rowCount) throw new UnauthorizedException('Invalid credentials');
    const user = res.rows[0] as PosUserRow;
    const ok = await bcrypt.compare(password, String(user.password_hash || ''));
    if (!ok) throw new UnauthorizedException('Invalid credentials');

    const { signAccess, signRefresh } = this.tokensFor(user);
    const accessToken = await signAccess();
    const refreshToken = await signRefresh();

    await this.db.query(
      `UPDATE users SET last_login = $1, updated_at = NOW() WHERE id = $2 AND seller_id = $3`,
      [new Date().toISOString(), user.id, user.seller_id],
    );

    return {
      accessToken,
      refreshToken,
      sellerId: user.seller_id,
      user: {
        id: user.id,
        username: user.username,
        role: user.role,
        name: user.name,
        phoneNumber: user.phone_number,
        idNumber: user.id_number,
        isHidden: user.is_hidden,
        sellerId: user.seller_id,
      },
    };
  }

  async refresh(refreshToken: string) {
    try {
      const decoded = await this.jwt.verifyAsync(refreshToken);
      if (decoded.typ !== 'refresh') throw new Error('not refresh');
      const sellerId = String(decoded.sellerId || PLATFORM_INTERNAL_SELLER_ID);

      // Marketplace revoke must kill refresh immediately (not only login).
      if (sellerId && sellerId !== PLATFORM_INTERNAL_SELLER_ID) {
        const mainOrigin = String(
          process.env.MAIN_API_ORIGIN || 'http://127.0.0.1:3010',
        ).replace(/\/$/, '');
        const secret = String(
          process.env.POS_BOOTSTRAP_SECRET || process.env.JWT_SECRET || '',
        ).trim();
        const r = await fetch(`${mainOrigin}/api/internal/pos-entitlement`, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'X-Pos-Bootstrap-Secret': secret,
          },
          body: JSON.stringify({ sellerId }),
        });
        if (!r.ok) {
          const body = (await r.json().catch(() => ({}))) as {
            error?: string;
            errorKey?: string;
          };
          throw new ForbiddenException(
            body.error || 'POS access is not enabled for this supplier',
          );
        }
        const gate = (await r.json().catch(() => ({}))) as {
          entitlementExpiresAt?: string;
        };
        const accessToken = await this.jwt.signAsync(
          {
            sub: decoded.sub,
            username: decoded.username,
            role: decoded.role,
            sellerId,
          },
          { expiresIn: '15m' },
        );
        return {
          accessToken,
          sellerId,
          entitlementExpiresAt: gate.entitlementExpiresAt || null,
        };
      }

      const accessToken = await this.jwt.signAsync(
        {
          sub: decoded.sub,
          username: decoded.username,
          role: decoded.role,
          sellerId,
        },
        { expiresIn: '15m' },
      );
      return { accessToken, sellerId };
    } catch (err) {
      if (err instanceof ForbiddenException) throw err;
      throw new UnauthorizedException('Invalid refresh token');
    }
  }

  /**
   * Trusted bootstrap from main API after SUPER_ADMIN + posEnabled gate.
   * Ensures a local admin user exists for that seller shop and returns Nest JWTs.
   */
  async bootstrapFromSeller(opts: {
    sellerId: string;
    staffId: string;
    username: string;
    name?: string;
    phoneNumber?: string;
  }) {
    const sellerId = String(opts.sellerId || '').trim();
    if (!sellerId || sellerId === PLATFORM_INTERNAL_SELLER_ID) {
      throw new ForbiddenException('Invalid sellerId for POS bootstrap');
    }
    const username = String(opts.username || '')
      .trim()
      .toLowerCase();
    if (!username) throw new ForbiddenException('username required');

    const existing = await this.db.query(
      `SELECT id, username, role, name, phone_number, id_number, is_hidden, seller_id
       FROM users WHERE seller_id = $1 AND (
         id = $2 OR lower(username) = $3
       ) AND deleted_at IS NULL
       LIMIT 1`,
      [sellerId, `seller-staff:${opts.staffId}`, username],
    );

    let user = existing.rows[0] as PosUserRow | undefined;
    if (!user) {
      const id = `seller-staff:${opts.staffId}`;
      // Random unusable local password — owner signs in via supplier credentials.
      const hash = await bcrypt.hash(randomUUID(), 10);
      await this.db.query(
        `INSERT INTO users (
           id, username, password_hash, role, name, phone_number, is_hidden, seller_id
         ) VALUES ($1,$2,$3,'admin',$4,$5,FALSE,$6)
         ON CONFLICT DO NOTHING`,
        [
          id,
          username,
          hash,
          opts.name || username,
          opts.phoneNumber || null,
          sellerId,
        ],
      );
      const again = await this.db.query(
        `SELECT id, username, role, name, phone_number, id_number, is_hidden, seller_id
         FROM users WHERE id = $1 AND seller_id = $2`,
        [id, sellerId],
      );
      user = again.rows[0] as PosUserRow | undefined;
      if (!user) {
        // Conflict on (seller_id, username) — load by username
        const byName = await this.db.query(
          `SELECT id, username, role, name, phone_number, id_number, is_hidden, seller_id
           FROM users WHERE seller_id = $1 AND lower(username) = $2 AND deleted_at IS NULL`,
          [sellerId, username],
        );
        user = byName.rows[0] as PosUserRow | undefined;
      }
    }

    if (!user) throw new UnauthorizedException('Failed to provision POS admin');

    // Ensure admin role for linked SUPER_ADMIN
    if (String(user.role) !== 'admin') {
      await this.db.query(
        `UPDATE users SET role = 'admin', updated_at = NOW() WHERE id = $1 AND seller_id = $2`,
        [user.id, sellerId],
      );
      user.role = 'admin';
    }

    // Seed default locations for new seller shops if none
    const locCount = await this.db.query(
      `SELECT 1 FROM locations WHERE seller_id = $1 AND deleted_at IS NULL LIMIT 1`,
      [sellerId],
    );
    if (!locCount.rowCount) {
      await this.db.query(
        `INSERT INTO locations (id, name, code, type, is_sellable, is_active, is_default_sale, sort_order, seller_id)
         VALUES
           ($1, 'Main Store', 'MAIN', 'store', TRUE, TRUE, TRUE, 0, $4),
           ($2, 'Warehouse', 'WH', 'warehouse', TRUE, TRUE, FALSE, 1, $4),
           ($3, 'Damaged / Quarantine', 'QUAR', 'quarantine', FALSE, TRUE, FALSE, 2, $4)
         ON CONFLICT (id) DO NOTHING`,
        [
          `loc_main_store_${sellerId}`,
          `loc_warehouse_${sellerId}`,
          `loc_quarantine_${sellerId}`,
          sellerId,
        ],
      );
    }

    const { signAccess, signRefresh } = this.tokensFor(user);
    return {
      accessToken: await signAccess(),
      refreshToken: await signRefresh(),
      sellerId,
      user: {
        id: user.id,
        username: user.username,
        role: user.role,
        name: user.name,
        phoneNumber: user.phone_number,
        idNumber: user.id_number,
        isHidden: user.is_hidden,
        sellerId: user.seller_id,
        sellerStaffId: opts.staffId,
      },
    };
  }
}

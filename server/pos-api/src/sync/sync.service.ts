import { Injectable, BadRequestException } from '@nestjs/common';
import * as bcrypt from 'bcryptjs';
import { DatabaseService } from '../common/database.service';
import {
  ENTITY_TABLE,
  PLATFORM_INTERNAL_SELLER_ID,
} from '../common/tenant.constants';
import { redactSyncPayload, redactUserSecrets } from './userSecrets';

export type SyncChange = {
  entityType: string;
  entityId: string;
  operation: string;
  payload: Record<string, unknown>;
  deviceId?: string;
  rowVersion?: number;
  updatedAt?: string;
};

/** Append-only entities: never overwrite if row exists from another write — insert if missing. */
const APPEND_ONLY = new Set([
  'sale_invoices',
  'sale_invoice_items',
  'return_invoices',
  'return_invoice_items',
  'purchase_invoices',
  'purchase_invoice_items',
  'stock_movements',
  'debt_transactions',
  'bank_transactions',
]);

/** Sync entities must map to a tenant table with seller_id filtering. */
export const SYNC_ENTITY_TYPES = Object.keys(ENTITY_TABLE);

@Injectable()
export class SyncService {
  constructor(private readonly db: DatabaseService) {}

  async push(changes: SyncChange[], userId: string, sellerId: string) {
    const sid = String(sellerId || PLATFORM_INTERNAL_SELLER_ID);
    const acked: string[] = [];
    const rejected: { entityId: string; reason: string }[] = [];

    for (const change of changes) {
      try {
        await this.applyChange(change, sid);
        const storedPayload = await this.payloadForSyncLog(change, sid);
        await this.db.query(
          `INSERT INTO sync_changes (entity_type, entity_id, operation, payload, device_id, row_version, seller_id)
           VALUES ($1, $2, $3, $4::jsonb, $5, $6, $7)`,
          [
            change.entityType,
            change.entityId,
            change.operation,
            JSON.stringify(storedPayload),
            change.deviceId || null,
            change.rowVersion || 1,
            sid,
          ],
        );
        acked.push(`${change.entityType}:${change.entityId}`);
      } catch (e) {
        rejected.push({
          entityId: change.entityId,
          reason: e instanceof Error ? e.message : 'apply failed',
        });
      }
    }

    // Recompute product stock from movements when movements pushed
    if (changes.some((c) => c.entityType === 'stock_movements')) {
      await this.recomputeStockFromMovements(sid);
    }

    return { acked, rejected, appliedBy: userId, sellerId: sid };
  }

  async pull(since: number, limit: number, sellerId: string) {
    const sid = String(sellerId || PLATFORM_INTERNAL_SELLER_ID);
    const res = await this.db.query(
      `SELECT seq, entity_type, entity_id, operation, payload, device_id, row_version, created_at
       FROM sync_changes WHERE seller_id = $1 AND seq > $2 ORDER BY seq ASC LIMIT $3`,
      [sid, since, Math.min(limit, 2000)],
    );
    const nextCursor =
      res.rows.length > 0 ? Number(res.rows[res.rows.length - 1].seq) : since;
    return {
      changes: res.rows.map((r) => ({
        seq: Number(r.seq),
        entityType: r.entity_type,
        entityId: r.entity_id,
        operation: r.operation,
        payload: redactSyncPayload(String(r.entity_type || ''), r.payload),
        deviceId: r.device_id,
        rowVersion: r.row_version ? Number(r.row_version) : 1,
        createdAt: r.created_at,
      })),
      nextCursor,
      hasMore: res.rows.length === Math.min(limit, 2000),
      sellerId: sid,
    };
  }

  async snapshot(entities: string[] | undefined, sellerId: string) {
    const sid = String(sellerId || PLATFORM_INTERNAL_SELLER_ID);
    const types = entities?.length ? entities : SYNC_ENTITY_TYPES;

    const data: Record<string, unknown[]> = {};
    for (const t of types) {
      const table = ENTITY_TABLE[t];
      if (!table) continue;
      const res = await this.db.query(
        `SELECT * FROM ${table} WHERE seller_id = $1 AND deleted_at IS NULL`,
        [sid],
      );
      if (t === 'users') {
        data[t] = [];
        for (const row of res.rows) {
          const enriched = redactUserSecrets(row as Record<string, unknown>);
          // Never send the API seed account into POS user lists.
          if (String(enriched.id) === 'admin-seed-0001') continue;
          data[t].push(enriched);
        }
      } else {
        data[t] = res.rows;
      }
    }

    const cursorRes = await this.db.query(
      `SELECT COALESCE(MAX(seq), 0) AS max FROM sync_changes WHERE seller_id = $1`,
      [sid],
    );
    return {
      data,
      cursor: Number(cursorRes.rows[0].max),
      generatedAt: new Date().toISOString(),
      sellerId: sid,
    };
  }

  async createForceResyncMarker(sellerId: string) {
    const sid = String(sellerId || PLATFORM_INTERNAL_SELLER_ID);
    const res = await this.db.query(
      `INSERT INTO sync_changes (entity_type, entity_id, operation, payload, seller_id)
       VALUES ('system', 'force_resync', 'upsert', '{"force":true}'::jsonb, $1)
       RETURNING seq`,
      [sid],
    );
    return {
      markerSeq: Number(res.rows[0].seq),
      message: 'Clients should reset cursor and pull snapshot',
      sellerId: sid,
    };
  }

  /** Persist hashes only. Other tills verify bcrypt; plaintext never goes on the wire. */
  private async payloadForSyncLog(change: SyncChange, sellerId: string) {
    if (change.entityType !== 'users') return change.payload || {};
    const redacted = redactUserSecrets(change.payload || {});
    try {
      const row = await this.db.query(
        `SELECT password_hash FROM users
         WHERE seller_id = $1 AND deleted_at IS NULL
           AND (id::text = $2 OR lower(username) = lower($3))
         ORDER BY CASE WHEN id::text = $2 THEN 0 ELSE 1 END
         LIMIT 1`,
        [
          sellerId,
          change.entityId,
          String((change.payload || {}).username || ''),
        ],
      );
      const hash = row.rowCount ? String(row.rows[0].password_hash || '') : '';
      if (hash.startsWith('$2')) redacted.password_hash = hash;
    } catch {
      // Keep the redacted payload even if the hash lookup fails.
    }
    return redacted;
  }

  private async applyChange(change: SyncChange, sellerId: string) {
    const table = ENTITY_TABLE[change.entityType];
    if (!table) {
      throw new BadRequestException(`Unknown entityType: ${change.entityType}`);
    }

    if (change.operation === 'delete') {
      if (change.entityType === 'stock_balances') {
        const [productId, locationId] = change.entityId.split('|');
        await this.db.query(
          `UPDATE stock_balances SET deleted_at = NOW(), updated_at = NOW()
           WHERE seller_id = $1 AND product_id = $2 AND location_id = $3`,
          [sellerId, productId, locationId],
        );
        return;
      }
      await this.db.query(
        `UPDATE ${table} SET deleted_at = NOW(), updated_at = NOW(), row_version = COALESCE(row_version,1) + 1
         WHERE seller_id = $1 AND id::text = $2`,
        [sellerId, change.entityId],
      );
      return;
    }

    const payload = { ...change.payload, id: change.entityId };
    // Normalize Flutter camelCase keys to snake_case columns where needed
    const row = this.toDbRow(change.entityType, payload);
    row.seller_id = sellerId;

    if (change.entityType === 'users') {
      // Username unique per seller — merge when ids differ.
      const username = String(row.username || '').trim();
      if (username) {
        const byName = await this.db.query(
          `SELECT id FROM users WHERE seller_id = $1 AND username = $2 AND deleted_at IS NULL`,
          [sellerId, username],
        );
        if (byName.rowCount && String(byName.rows[0].id) !== String(change.entityId)) {
          row.id = byName.rows[0].id;
        }
      }
      if (String(change.entityId) === 'admin-seed-0001') {
        return;
      }
      await this.upsertRow(table, row);
      return;
    }

    if (change.entityType === 'stock_balances') {
      await this.upsertRow(table, row);
      return;
    }

    if (change.entityType === 'counters') {
      row.key = row.key || change.entityId;
      await this.upsertRow(table, row);
      return;
    }

    if (APPEND_ONLY.has(change.entityType)) {
      const exists = await this.db.query(
        `SELECT id FROM ${table} WHERE seller_id = $1 AND id::text = $2`,
        [sellerId, change.entityId],
      );
      if (exists.rowCount) {
        if (
          change.entityType === 'sale_invoices' ||
          change.entityType === 'return_invoices' ||
          change.entityType === 'purchase_invoices'
        ) {
          await this.db.query(
            `UPDATE ${table} SET status = COALESCE($3, status), accountant_notes = COALESCE($4, accountant_notes),
             updated_at = NOW(), row_version = COALESCE(row_version,1) + 1
             WHERE seller_id = $1 AND id::text = $2 AND deleted_at IS NULL`,
            [
              sellerId,
              change.entityId,
              row.status ?? null,
              row.accountant_notes ?? null,
            ],
          );
        }
        return;
      }
      await this.insertRow(table, row);
      return;
    }

    const existing = await this.db.query(
      `SELECT row_version, updated_at FROM ${table} WHERE seller_id = $1 AND id::text = $2`,
      [sellerId, change.entityId],
    );
    if (existing.rowCount) {
      const cur = existing.rows[0];
      const incomingVersion = Number(change.rowVersion || row.row_version || 1);
      const currentVersion = Number(cur.row_version || 1);
      const incomingUpdated = change.updatedAt
        ? new Date(change.updatedAt).getTime()
        : Date.now();
      const currentUpdated = cur.updated_at
        ? new Date(cur.updated_at).getTime()
        : 0;
      if (
        incomingVersion < currentVersion ||
        (incomingVersion === currentVersion && incomingUpdated < currentUpdated)
      ) {
        return;
      }
      await this.upsertRow(table, row);
    } else {
      await this.insertRow(table, row);
    }
  }

  private toDbRow(
    entityType: string,
    payload: Record<string, unknown>,
  ): Record<string, unknown> {
    const mapKey = (k: string) =>
      k
        .replace(/([A-Z])/g, '_$1')
        .replace(/__/g, '_')
        .toLowerCase();

    const out: Record<string, unknown> = {};
    for (const [k, v] of Object.entries(payload)) {
      if (v === undefined) continue;
      out[mapKey(k)] = v;
    }
    out.updated_at = out.updated_at || new Date().toISOString();
    out.row_version = Number(out.row_version || payload.rowVersion || 1);
    if (entityType === 'users') {
      // password (plain from app) → hash; already-bcrypt → store as password_hash
      if (out.password && !out.password_hash) {
        const pw = String(out.password);
        if (/^\$2[aby]\$\d{2}\$/.test(pw)) {
          out.password_hash = pw;
        } else {
          out._plain_password = pw;
        }
        delete out.password;
      }
    } else if (out.password && !out.password_hash) {
      delete out.password;
    }
    // stock_balances composite key
    if (entityType === 'stock_balances') {
      out.product_id = out.product_id || payload.productId;
      out.location_id = out.location_id || payload.locationId;
    }

    // Coerce Flutter 0/1 ints → Postgres booleans
    const boolFields = [
      'track_lots',
      'is_hidden',
      'is_deleted',
      'blind',
      'freeze_sales',
      'is_sellable',
      'is_active',
      'is_default_sale',
    ];
    for (const f of boolFields) {
      if (out[f] === undefined || out[f] === null) continue;
      if (typeof out[f] === 'boolean') continue;
      out[f] = out[f] === 1 || out[f] === '1' || out[f] === true || out[f] === 'true';
    }

    // Drop non-column helper keys and nested objects
    for (const k of Object.keys(out)) {
      if (k.startsWith('_') && k !== '_plain_password') delete out[k];
      if (out[k] !== null && typeof out[k] === 'object' && !(out[k] instanceof Date)) {
        // Keep JSON strings only; stringify plain objects for *_json columns
        if (k.endsWith('_json') || k === 'lines_json' || k === 'items_json') {
          out[k] = typeof out[k] === 'string' ? out[k] : JSON.stringify(out[k]);
        } else {
          delete out[k];
        }
      }
    }

    // Alias Flutter invoice number fields
    if (entityType === 'purchase_invoices' && out.supplier_name && !out.company_name) {
      out.company_name = out.supplier_name;
    }

    return out;
  }

  private async insertRow(table: string, row: Record<string, unknown>) {
    if (row._plain_password) {
      row.password_hash = await bcrypt.hash(String(row._plain_password), 10);
      delete row._plain_password;
    }
    // Keep only columns that exist on the table (avoids push failures from extra Flutter keys)
    const colsInfo = await this.db.query(
      `SELECT column_name FROM information_schema.columns
       WHERE table_schema = 'public' AND table_name = $1`,
      [table],
    );
    const allowed = new Set(colsInfo.rows.map((r) => String(r.column_name)));
    const cols = Object.keys(row).filter(
      (c) => allowed.has(c) && row[c] !== undefined,
    );
    if (!cols.length) return;
    const placeholders = cols.map((_, i) => `$${i + 1}`);
    const values = cols.map((c) => row[c]);
    const updates = cols
      .filter((c) => c !== 'id' && c !== 'updated_at')
      .map((c) => `${c} = EXCLUDED.${c}`)
      .join(', ');
    if (allowed.has('id') && cols.includes('id') && updates) {
      await this.db.query(
        `INSERT INTO ${table} (${cols.join(',')}) VALUES (${placeholders.join(',')})
         ON CONFLICT (id) DO UPDATE SET ${updates}, deleted_at = NULL, updated_at = NOW()`,
        values,
      );
    } else if (allowed.has('id') && cols.includes('id')) {
      await this.db.query(
        `INSERT INTO ${table} (${cols.join(',')}) VALUES (${placeholders.join(',')})
         ON CONFLICT (id) DO UPDATE SET deleted_at = NULL, updated_at = NOW()`,
        values,
      );
    } else {
      await this.db.query(
        `INSERT INTO ${table} (${cols.join(',')}) VALUES (${placeholders.join(',')})
         ON CONFLICT DO NOTHING`,
        values,
      );
    }
  }

  private async upsertRow(table: string, row: Record<string, unknown>) {
    if (row._plain_password) {
      row.password_hash = await bcrypt.hash(String(row._plain_password), 10);
      delete row._plain_password;
    }
    if (table === 'stock_balances') {
      await this.db.query(
        `INSERT INTO stock_balances (seller_id, product_id, location_id, qty, updated_at, row_version, device_id)
         VALUES ($1,$2,$3,$4,NOW(),$5,$6)
         ON CONFLICT (seller_id, product_id, location_id) DO UPDATE SET
           qty = EXCLUDED.qty,
           updated_at = NOW(),
           row_version = EXCLUDED.row_version,
           device_id = EXCLUDED.device_id,
           deleted_at = NULL`,
        [
          row.seller_id,
          row.product_id,
          row.location_id,
          row.qty ?? 0,
          row.row_version ?? 1,
          row.device_id ?? null,
        ],
      );
      return;
    }
    if (table === 'counters') {
      await this.db.query(
        `INSERT INTO counters (seller_id, key, value, updated_at, row_version)
         VALUES ($1,$2,$3,NOW(),$4)
         ON CONFLICT (seller_id, key) DO UPDATE SET
           value = GREATEST(counters.value, EXCLUDED.value),
           updated_at = NOW(),
           row_version = counters.row_version + 1`,
        [row.seller_id, row.key, row.value ?? 0, row.row_version ?? 1],
      );
      return;
    }
    await this.insertRow(table, row);
  }

  private async recomputeStockFromMovements(sellerId: string) {
    await this.db.query(
      `
      INSERT INTO stock_balances (seller_id, product_id, location_id, qty, updated_at, row_version)
      SELECT seller_id, product_id, location_id, COALESCE(SUM(qty),0), NOW(), 1
      FROM stock_movements
      WHERE seller_id = $1 AND deleted_at IS NULL
      GROUP BY seller_id, product_id, location_id
      ON CONFLICT (seller_id, product_id, location_id) DO UPDATE SET
        qty = EXCLUDED.qty,
        updated_at = NOW(),
        row_version = stock_balances.row_version + 1
    `,
      [sellerId],
    );
    await this.db.query(
      `
      UPDATE products p SET stock = COALESCE((
        SELECT SUM(sb.qty) FROM stock_balances sb
        WHERE sb.seller_id = p.seller_id AND sb.product_id = p.id::text AND sb.deleted_at IS NULL
      ), 0), updated_at = NOW()
      WHERE p.seller_id = $1 AND p.deleted_at IS NULL
    `,
      [sellerId],
    );
  }
}

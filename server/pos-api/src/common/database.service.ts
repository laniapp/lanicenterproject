import { Injectable, OnModuleDestroy } from '@nestjs/common';
import { Pool, QueryResult, QueryResultRow } from 'pg';
import * as fs from 'fs';
import * as path from 'path';
import * as bcrypt from 'bcryptjs';

function _buildDatabaseUrlFromParts(): string | null {
  const user = process.env.POSTGRES_USER;
  const password = process.env.POSTGRES_PASSWORD;
  const db = process.env.POSTGRES_DB;
  if (!user || !password || !db) return null;
  const host = process.env.POSTGRES_HOST || '127.0.0.1';
  const port = process.env.POSTGRES_PORT || '5432';
  const enc = encodeURIComponent(password);
  return `postgresql://${encodeURIComponent(user)}:${enc}@${host}:${port}/${db}`;
}

@Injectable()
export class DatabaseService implements OnModuleDestroy {
  private pool!: Pool;

  async init() {
    const connectionString =
      process.env.DATABASE_URL ||
      _buildDatabaseUrlFromParts() ||
      'postgresql://lani_pos:lani_secret@127.0.0.1:5432/lani_center_pos';
    this.pool = new Pool({ connectionString });
    await this.pool.query('SELECT 1');
  }

  async onModuleDestroy() {
    await this.pool?.end();
  }

  async query<T extends QueryResultRow = QueryResultRow>(
    text: string,
    params?: unknown[],
  ): Promise<QueryResult<T>> {
    return this.pool.query<T>(text, params);
  }

  async runMigrations() {
    const migrationsDir = path.join(process.cwd(), 'db', 'migrations');
    if (!fs.existsSync(migrationsDir)) {
      // eslint-disable-next-line no-console
      console.warn(
        `No migrations directory at ${migrationsDir} — schema will not be created`,
      );
      return;
    }
    // Ensure tracking table exists even before the first SQL file runs.
    await this.pool.query(`
      CREATE TABLE IF NOT EXISTS schema_migrations (
        id TEXT PRIMARY KEY,
        applied_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      )
    `);
    const files = fs
      .readdirSync(migrationsDir)
      .filter((f) => f.endsWith('.sql'))
      .sort();
    if (!files.length) {
      // eslint-disable-next-line no-console
      console.warn(`Migrations directory is empty: ${migrationsDir}`);
      return;
    }
    for (const file of files) {
      const id = file.replace(/\.sql$/, '');
      const applied = await this.pool.query(
        'SELECT 1 FROM schema_migrations WHERE id = $1',
        [id],
      );
      if (applied.rowCount) continue;
      const sql = fs.readFileSync(path.join(migrationsDir, file), 'utf8');
      const client = await this.pool.connect();
      try {
        await client.query('BEGIN');
        await client.query(sql);
        await client.query(
          'INSERT INTO schema_migrations (id) VALUES ($1) ON CONFLICT (id) DO NOTHING',
          [id],
        );
        await client.query('COMMIT');
        // eslint-disable-next-line no-console
        console.log(`Applied migration ${file}`);
      } catch (err) {
        await client.query('ROLLBACK');
        throw err;
      } finally {
        client.release();
      }
    }
  }

  async ensureDefaultAdmin() {
    const res = await this.pool.query(
      `SELECT id FROM users WHERE seller_id = 'platform_internal' LIMIT 1`,
    );
    if (res.rowCount && res.rowCount > 0) return;
    const hash = await bcrypt.hash('admin1', 10);
    await this.pool.query(
      `INSERT INTO users (id, username, password_hash, role, name, is_hidden, seller_id)
       VALUES ($1, 'admin1', $2, 'admin', 'Administrator', TRUE, 'platform_internal')
       ON CONFLICT DO NOTHING`,
      ['admin-seed-0001', hash],
    );
    // eslint-disable-next-line no-console
    console.log('Seeded default admin user (admin1 / admin1) for platform_internal');
  }
}

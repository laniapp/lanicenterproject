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
      'postgresql://sana_pos:sana_secret@127.0.0.1:5432/sana_center_pos';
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
    if (!fs.existsSync(migrationsDir)) return;
    const files = fs
      .readdirSync(migrationsDir)
      .filter((f) => f.endsWith('.sql'))
      .sort();
    for (const file of files) {
      const id = file.replace(/\.sql$/, '');
      const check = await this.pool.query(
        `SELECT 1 FROM information_schema.tables WHERE table_name = 'schema_migrations'`,
      );
      if (check.rowCount) {
        const applied = await this.pool.query(
          'SELECT 1 FROM schema_migrations WHERE id = $1',
          [id],
        );
        if (applied.rowCount) continue;
      }
      const sql = fs.readFileSync(path.join(migrationsDir, file), 'utf8');
      await this.pool.query(sql);
      // eslint-disable-next-line no-console
      console.log(`Applied migration ${file}`);
    }
  }

  async ensureDefaultAdmin() {
    const res = await this.pool.query('SELECT id FROM users LIMIT 1');
    if (res.rowCount && res.rowCount > 0) return;
    const hash = await bcrypt.hash('admin1', 10);
    await this.pool.query(
      `INSERT INTO users (id, username, password_hash, role, name, is_hidden)
       VALUES ($1, 'admin1', $2, 'admin', 'Administrator', TRUE)
       ON CONFLICT (username) DO NOTHING`,
      ['admin-seed-0001', hash],
    );
    // eslint-disable-next-line no-console
    console.log('Seeded default admin user (admin1 / admin1)');
  }
}

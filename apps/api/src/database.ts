import { readFile, readdir } from 'node:fs/promises';
import { resolve } from 'node:path';
import { Pool, PoolClient } from 'pg';

export function database(url: string) {
  const connection = new URL(url);
  if (!['postgres:', 'postgresql:'].includes(connection.protocol)) throw new Error('Expected PostgreSQL');
  if (!['127.0.0.1', 'localhost', '[::1]', 'postgres'].includes(connection.hostname)) {
    // Enforce CA and hostname verification even on provider URLs with sslmode=require.
    for (const key of ['ssl', 'sslmode', 'sslrootcert', 'sslcert', 'sslkey', 'uselibpqcompat', 'host', 'hostaddr']) {
      connection.searchParams.delete(key);
    }
    connection.searchParams.set('sslmode', 'verify-full');
    if (connection.hostname.endsWith('.neon.tech')) connection.searchParams.set('channel_binding', 'require');
  }
  return new Pool({ connectionString: connection.href, enableChannelBinding: true, max: 8, connectionTimeoutMillis: 10_000, idleTimeoutMillis: 15_000 });
}

export async function transaction<T>(pool: Pool, work: (db: PoolClient) => Promise<T>): Promise<T> {
  const db = await pool.connect();
  try {
    await db.query('BEGIN');
    const value = await work(db);
    await db.query('COMMIT');
    return value;
  } catch (error) {
    await db.query('ROLLBACK');
    throw error;
  } finally {
    db.release();
  }
}

export async function migrate(pool: Pool, verifyOnly = false) {
  const directory = resolve(__dirname, '../migrations');
  const names = (await readdir(directory)).filter((name) => name.endsWith('.sql')).sort();
  if (verifyOnly) {
    const applied = new Set((await pool.query('SELECT name FROM schema_migrations')).rows.map(row => row.name));
    if (names.some(name => !applied.has(name))) throw new Error('Apply required migrations before deployment');
    return;
  }
  await transaction(pool, async (db) => {
    await db.query('SELECT pg_advisory_xact_lock(48162912)');
    await db.query('CREATE TABLE IF NOT EXISTS schema_migrations (name text PRIMARY KEY, ran_at timestamptz DEFAULT now())');
    const { rows } = await db.query('SELECT name FROM schema_migrations');
    const applied = new Set(rows.map(({ name }) => name));
    for (const name of names) {
      if (applied.has(name)) continue;
      await db.query(await readFile(resolve(directory, name), 'utf8'));
      await db.query('INSERT INTO schema_migrations (name) VALUES ($1)', [name]);
    }
  });
}

import * as fs from 'fs';
import * as path from 'path';
import { pool } from './pool';

export async function runMigrations(): Promise<void> {
  await pool.query(`
    CREATE TABLE IF NOT EXISTS schema_migrations (
      filename TEXT PRIMARY KEY,
      applied_at TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
    );
  `);

  const appliedRes = await pool.query<{ filename: string }>(
    'SELECT filename FROM schema_migrations',
  );
  const applied = new Set(appliedRes.rows.map((r) => r.filename));

  const migrationsDir = path.resolve(__dirname, '../../migrations');
  const files = (await fs.promises.readdir(migrationsDir))
    .filter((f) => f.endsWith('.sql'))
    .sort();

  for (const file of files) {
    if (applied.has(file)) {
      continue;
    }
    const sqlPath = path.join(migrationsDir, file);
    const sql = await fs.promises.readFile(sqlPath, 'utf-8');
    await pool.query(sql);
    await pool.query(
      'INSERT INTO schema_migrations (filename) VALUES ($1) ON CONFLICT (filename) DO NOTHING',
      [file],
    );
  }
}

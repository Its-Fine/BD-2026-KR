import { getDatabasePool } from '../config/database.js';

export async function readDatabaseHealth() {
  const pool = await getDatabasePool();
  const result = await pool.request().execute('api.СОСТОЯНИЕ');

  return result.recordset[0];
}

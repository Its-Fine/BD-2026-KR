import { getDatabasePool } from '../config/database.js';

export async function readDatabaseHealth() {
  const pool = await getDatabasePool();
  const result = await pool.request().query(`
    select
      db_name() as [databaseName],
      cast(serverproperty('ProductVersion') as nvarchar(128)) as [serverVersion],
      cast(serverproperty('Edition') as nvarchar(128)) as [serverEdition]
  `);

  return result.recordset[0];
}

import sql from 'mssql';
import { env } from './env.js';

const databaseConfig = {
  server: env.database.host,
  port: env.database.port,
  database: env.database.name,
  user: env.database.user,
  password: env.database.password,
  options: {
    encrypt: true,
    trustServerCertificate: true,
  },
  pool: {
    max: 10,
    min: 0,
    idleTimeoutMillis: 30_000,
  },
};

let poolPromise;

export function getDatabasePool(database = databaseConfig.database) {
  if (!poolPromise) {
    const pool = new sql.ConnectionPool({ ...databaseConfig, database });

    pool.on('error', (error) => {
      console.error('SQL Server connection pool error:', error.message);
    });

    poolPromise = pool.connect().catch((error) => {
      poolPromise = undefined;
      throw error;
    });
  }

  return poolPromise;
}

export async function closeDatabasePool() {
  if (!poolPromise) {
    return;
  }

  const pool = await poolPromise;
  poolPromise = undefined;
  await pool.close();
}

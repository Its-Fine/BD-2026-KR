import { readDatabaseHealth } from '../repositories/health.repository.js';

export function readApplicationHealth() {
  return {
    status: 'ok',
    service: 'sto-backend',
    timestamp: new Date().toISOString(),
  };
}

export async function readFullHealth() {
  const database = await readDatabaseHealth();

  return {
    status: 'ok',
    service: 'sto-backend',
    database: {
      status: 'connected',
      ...database,
    },
    timestamp: new Date().toISOString(),
  };
}

import path from 'node:path';
import { fileURLToPath } from 'node:url';
import dotenv from 'dotenv';

const currentDirectory = path.dirname(fileURLToPath(import.meta.url));
const backendDirectory = path.resolve(currentDirectory, '../..');
// Повышенные права требуются только локальным инструментам и тестовой базе.
const maintenance = Boolean(process.env.NODE_TEST_CONTEXT) ||
  ['setup.js', 'provision.js'].some(file => path.resolve(process.argv[1] ?? '') === path.join(backendDirectory, file));
if (maintenance) {
  dotenv.config({ path: path.resolve(backendDirectory, '../.env'), quiet: true });
  dotenv.config({ path: path.join(backendDirectory, '.env'), override: true, quiet: true });
} else {
  dotenv.config({ path: path.join(backendDirectory, '.env.api'), quiet: true });
}

function parsePort(value, fallback, variableName) {
  const parsedValue = Number(value ?? fallback);

  if (!Number.isInteger(parsedValue) || parsedValue < 1 || parsedValue > 65535) {
    throw new Error(`${variableName} must be an integer from 1 to 65535.`);
  }

  return parsedValue;
}

const databasePassword = maintenance ? process.env.DB_PASSWORD : process.env.STO_API_PASSWORD;

if (!databasePassword) {
  throw new Error(
    maintenance ? 'Не задан DB_PASSWORD.' : 'Сначала выполните npm run provision в папке back.',
  );
}

export const env = Object.freeze({
  nodeEnv: process.env.NODE_ENV ?? 'development',
  apiHost: process.env.API_HOST ?? '127.0.0.1',
  port: parsePort(process.env.PORT, 3000, 'PORT'),
  clientOrigin: process.env.CLIENT_ORIGIN ?? 'http://localhost:5173',
  database: Object.freeze({
    host: process.env.DB_HOST ?? '127.0.0.1',
    port: parsePort(process.env.DB_PORT, 1434, 'DB_PORT'),
    name: process.env.DB_NAME ?? 'BD-2026-KR',
    user: maintenance ? (process.env.DB_USER ?? 'sa') : 'sto_bridge',
    password: databasePassword,
  }),
});

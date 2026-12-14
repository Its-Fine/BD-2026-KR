import path from 'node:path';
import { fileURLToPath } from 'node:url';
import dotenv from 'dotenv';

const currentDirectory = path.dirname(fileURLToPath(import.meta.url));
const backendDirectory = path.resolve(currentDirectory, '../..');
const projectDirectory = path.resolve(backendDirectory, '..');

dotenv.config({ path: path.join(projectDirectory, '.env') });
dotenv.config({ path: path.join(backendDirectory, '.env'), override: true });

function parsePort(value, fallback, variableName) {
  const parsedValue = Number(value ?? fallback);

  if (!Number.isInteger(parsedValue) || parsedValue < 1 || parsedValue > 65535) {
    throw new Error(`${variableName} must be an integer from 1 to 65535.`);
  }

  return parsedValue;
}

const databasePassword = process.env.DB_PASSWORD;

if (!databasePassword) {
  throw new Error(
    'DB_PASSWORD is not configured. Add it to the project .env file or to back/.env.',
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
    user: process.env.DB_USER ?? 'sa',
    password: databasePassword,
  }),
});

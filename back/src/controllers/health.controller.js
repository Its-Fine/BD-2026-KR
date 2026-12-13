import {
  readApplicationHealth,
  readFullHealth,
} from '../services/health.service.js';

export function getApplicationHealth(_request, response) {
  response.json(readApplicationHealth());
}

export async function getDatabaseHealth(_request, response, next) {
  try {
    response.json(await readFullHealth());
  } catch (error) {
    error.statusCode = 503;
    next(error);
  }
}

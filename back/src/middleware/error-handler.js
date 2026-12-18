import { env } from '../config/env.js';

export function errorHandler(error, _request, response, _next) {
  if (error.type === 'entity.parse.failed') {
    return response.status(400).json({ error: 'Некорректный JSON.' });
  }
  if (error.number === 53300) return response.status(403).json({ error: 'Доступ запрещён.' });
  const statusCode = error.statusCode ?? 500;

  if (statusCode >= 500) console.error(error);

  response.status(statusCode).json({
    error: statusCode === 500 ? 'Internal server error.' : error.message,
    ...(env.nodeEnv === 'development' && { details: error.message }),
  });
}

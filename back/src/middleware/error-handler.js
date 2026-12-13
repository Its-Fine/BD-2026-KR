import { env } from '../config/env.js';

export function errorHandler(error, _request, response, _next) {
  const statusCode = error.statusCode ?? 500;

  if (statusCode >= 500) console.error(error);

  response.status(statusCode).json({
    error: statusCode === 500 ? 'Internal server error.' : error.message,
    ...(env.nodeEnv === 'development' && { details: error.message }),
  });
}

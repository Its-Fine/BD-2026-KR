import sql from 'mssql';
import { getDatabasePool } from '../config/database.js';

export async function executeReport(procedure, params, actor) {
  const pool = await getDatabasePool();
  const request = pool.request();
  if (params.year) request.input('Год', sql.Int, params.year);
  if (params.from) {
    request.input('Дата_начала', sql.Date, params.from);
    request.input('Дата_окончания', sql.Date, params.to);
  }
  if (params.sort) request.input('Сортировка', sql.NVarChar(20), params.sort);

  if (params.threshold) request.input(params.threshold, sql.Int, params.minimum);
  const result = await request.input('actor', actor).execute('api.' + procedure);
  return result.recordset;
}

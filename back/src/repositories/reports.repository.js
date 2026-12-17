import sql from 'mssql';
import { getDatabasePool } from '../config/database.js';

export async function executeReport(procedure, params, role) {
  const pool = await getDatabasePool();
  const request = pool.request();
  if (params.year) request.input('Год', sql.Int, params.year);
  if (params.from) {
    request.input('Дата_начала', sql.Date, params.from);
    request.input('Дата_окончания', sql.Date, params.to);
  }
  if (params.sort) request.input('Сортировка', sql.NVarChar(20), params.sort);

  if (params.threshold) request.input(params.threshold, sql.Int, params.minimum);
  // Имена процедур и параметров берутся только из локального списка отчётов.
  const args = Object.keys(request.parameters).map(key => '@' + key).join(', ');
  request.input('principal', sql.NVarChar(128), 'sto_' + role);
  const result = await request.query(`
    execute as user = @principal;
    exec dbo.[${procedure}] ${args};
    revert;`);
  return result.recordset;
}

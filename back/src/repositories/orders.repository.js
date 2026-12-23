import sql from 'mssql';
import { getDatabasePool } from '../config/database.js';

export async function findOrders(limit, offset, user) {
  const pool = await getDatabasePool();
  const result = await pool.request()
    .input('actor', sql.Int, user.id)
    .input('limit', sql.Int, limit)
    .input('offset', sql.Int, offset)
    .execute('api.ЖУРНАЛ');

  return result.recordset;
}

export async function findOrderById(id, user) {
  const pool = await getDatabasePool();
  // Отдельные выборки не дублируют строки работ при наличии нескольких запчастей.
  const result = await pool.request().input('actor', sql.Int, user.id).input('id', sql.Int, id).execute('api.НАРЯД');

  const [orders, works, parts, payments] = result.recordsets;
  if (!orders?.length) return null;

  const order = { ...orders[0], works, parts };
  if (payments) order.payment = payments[0] ?? null;
  return order;
}

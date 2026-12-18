import sql from 'mssql';
import { getDatabasePool } from '../config/database.js';

export async function options(actor) {
  const pool = await getDatabasePool();
  const { recordsets } = await pool.request().input('actor', actor).execute('api.СПРАВОЧНИКИ');
  const [clients, models, classes, bodies, vehicles, advisors, shops, repairs, reasons, payments] = recordsets;
  return { clients, models, classes, bodies, vehicles, advisors, shops, repairs, reasons, payments };
}

export async function registerClient(client, actor) {
  const pool = await getDatabasePool();
  const request = pool.request();
  for (const [name, value] of Object.entries(client)) request.input(name, sql.NVarChar, value);
  const result = await request.input('actor', actor).execute('api.НОВЫЙ_КЛИЕНТ');
  return result.recordset[0];
}

export async function addVehicle(car, actor) {
  const pool = await getDatabasePool();
  const request = pool.request();
  for (const [name, value] of Object.entries(car)) {
    request.input(name, typeof value === 'number' ? sql.Int : sql.NVarChar, value);
  }
  await request.input('actor', actor).execute('api.НОВОЕ_ТС');
  return { id: car.plate };
}

export async function openOrder(order) {
  const pool = await getDatabasePool();
  const result = await pool.request()
    .input('Клиент', sql.Int, order.client)
    .input('Гос_номер', sql.NVarChar(9), order.plate)
    .input('actor', sql.Int, order.advisor)
    .input('Организация', sql.Int, order.shop)
    .input('Вид_ремонта', sql.Int, order.repair)
    .input('Причина', sql.Int, order.reason)
    .input('Способ_оплаты', sql.Int, order.payment)
    .input('Пробег', sql.Int, order.mileage)
    .input('Срок_оплаты', sql.Date, order.due)
    .input('Плановая_дата_закрытия', sql.Date, order.planned)
    .output('ID_заказа', sql.Int)
    .execute('api.СОЗДАТЬ_ЗАКАЗ');
  return { id: result.output.ID_заказа };
}

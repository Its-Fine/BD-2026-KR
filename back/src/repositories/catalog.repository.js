import { getDatabasePool } from '../config/database.js';

// Только нужные интерфейсу колонки. Русские заголовки используются в таблицах и при печати.
const procedures = {
  clients: 'api.КЛИЕНТЫ',
  vehicles: 'api.ТРАНСПОРТНЫЕ_СРЕДСТВА',
  stock: 'api.СКЛАД',
  movements: 'api.ДВИЖЕНИЕ_СКЛАДА',
  works: 'api.АКТУАЛЬНЫЕ_ЦЕНЫ_РАБОТ',
  payments: 'api.ОПЛАТЫ',
  debts: 'api.ЗАДОЛЖЕННОСТЬ',
};

export const catalogs = Object.keys(procedures);

export async function findCatalog(name, actor) {
  const pool = await getDatabasePool();
  const result = await pool.request().input('actor', actor).execute(procedures[name]);
  return result.recordset;
}

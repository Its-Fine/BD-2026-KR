import { staffFetch } from '../support/session.js';
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { after, before, test } from 'node:test';
import { app } from '../src/app.js';
import { closeDatabasePool, getDatabasePool } from '../src/config/database.js';

let fetch;
let server;
let url;

before(async () => {
  fetch = await staffFetch();
  server = app.listen(0, '127.0.0.1');
  await once(server, 'listening');
  url = 'http://127.0.0.1:' + server.address().port + '/api/';
});

after(async () => {
  server.close();
  await closeDatabasePool();
});

async function getItems(path) {
  const response = await fetch(url + path);
  assert.equal(response.status, 200, path);
  const { items } = await response.json();
  assert.ok(Array.isArray(items), path);
  return items;
}

test('Количество записей в каждом разделе совпадает с представлением SQL Server', async () => {
  const pool = await getDatabasePool();
  const result = await pool.request().query(`
    select
      (select count(*) from dbo.[V_КЛИЕНТЫ]) as [clients],
      (select count(*) from dbo.[V_ТРАНСПОРТНЫЕ_СРЕДСТВА]) as [vehicles],
      (select count(*) from dbo.[V_АКТУАЛЬНЫЕ_ЦЕНЫ_РАБОТ]) as [works],
      (select count(*) from dbo.[V_СКЛАД]) as [stock],
      (select count(*) from dbo.[V_ДВИЖЕНИЕ_СКЛАДА]) as [movements],
      (select count(*) from dbo.[V_ОПЛАТЫ]) as [payments],
      (select count(*) from dbo.[V_ЗАДОЛЖЕННОСТЬ]) as [debts];
  `);
  for (const [path, count] of Object.entries(result.recordset[0])) {
    const role = ['stock', 'movements'].includes(path) ? 'Кладовщик'
      : ['payments', 'debts'].includes(path) ? 'Бухгалтер' : 'Приёмщик заказов';
    const read = await staffFetch(role);
    const response = await read(url + path);
    assert.equal(response.status, 200);
    assert.equal((await response.json()).items.length, count, path);
  }
});

test('Выручка за год совпадает с прямым вызовом процедуры', async () => {
  const pool = await getDatabasePool();
  const result = await pool.request().query('exec dbo.[P_ОТЧЁТ_ВЫРУЧКА] @Год = 2026;');
  const items = await getItems('reports/revenue?year=2026');
  assert.deepEqual(items, result.recordset.map(row => ({ ...row })));
});

test('Отчёты за период, по году, с сортировкой и порогами возвращают массив', async () => {
  const period = '?from=2026-01-01&to=2026-12-31';
  for (const path of ['mechanics' + period, 'brands' + period, 'repeat' + period, 'reasons' + period,
    'overdue', 'shortage', 'inactive', 'overdue?minimum=5', 'shortage?minimum=2',
    'inactive?minimum=24', 'deadlines?year=2026', 'popular', 'popular?sort=Частота']) {
    await getItems('reports/' + path);
  }
});

test('Проверка названия отчёта, календарных дат, года и сортировки', async () => {
  for (const path of ['overdue?minimum=-1', 'inactive?minimum=0', 'shortage?minimum=abc', 'revenue', 'revenue?year=9999', 'revenue?year=2025&year=2026',
    'deadlines?year=abc', 'popular?sort=Цена', 'mechanics?from=2026-01-01',
    'brands?from=2026-02-29&to=2026-03-01', 'repeat?from=2026-02-02&to=2026-02-01']) {
    const response = await fetch(url + 'reports/' + path);
    assert.equal(response.status, 400, path);
    assert.ok((await response.json()).error, path);
  }
  for (const name of ['unknown', 'constructor', 'P_ОТЧЁТ_ВЫРУЧКА']) {
    const response = await fetch(url + 'reports/' + name);
    assert.equal(response.status, 404, name);
  }
});

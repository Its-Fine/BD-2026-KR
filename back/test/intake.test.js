import { test } from 'node:test';
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { randomBytes } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { app } from '../src/app.js';
import { getDatabasePool, closeDatabasePool } from '../src/config/database.js';

test('Формы получают справочники и отклоняют пустые запросы', async t => {
  const { url } = await start(t);
  const response = await fetch(url + 'intake/options');
  assert.equal(response.status, 200);
  const options = await response.json();
  for (const key of ['clients', 'vehicles', 'models', 'advisors', 'payments']) {
    assert.ok(Array.isArray(options[key]));
  }
  for (const path of ['clients', 'vehicles', 'orders']) {
    await post(url, path, {}, 400);
  }
});

async function start(t) {
  const server = app.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(async () => {
    server.close();
    await closeDatabasePool();
  });
  return { url: 'http://127.0.0.1:' + server.address().port + '/api/' };
}

async function post(url, path, data, status) {
  const response = await fetch(url + path, {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data),
  });
  const result = await response.json();
  assert.equal(response.status, status, path + ' ' + (result.error ?? ''));
  return result.id;
}

// Запись проверяется только в отдельной базе, созданной этим тестом.
if (process.env.TEST_INTAKE === '1') test('Регистрация → автомобиль → заказ', async t => {
  const name = 'sto_test_' + randomBytes(10).toString('hex');
  const admin = await getDatabasePool();
  await admin.request().batch('create database [' + name + ']');
  try {
    await closeDatabasePool();
    const db = await getDatabasePool(name);
    const check = await db.request().query('select db_name() as db');
    assert.equal(check.recordset[0].db, name);
    for (const script of ['01_create_tables', '02_insert_dictionaries', '04_views',
      '05_procedures', '06_triggers', '03_insert_test_data']) {
      const file = new URL('../../database/' + script + '.sql', import.meta.url);
      const source = (await readFile(file, 'utf8')).replaceAll('[BD-2026-KR]', '[' + name + ']');
      for (const batch of source.split(/^\s*go\s*$/im)) {
        if (batch.trim()) await db.request().batch(batch);
      }
    }
    const { url } = await start(t);
    const client = {
      kind: 'Физическое лицо', surname: 'Тест', firstName: 'Пример', phone: '70000000001',
      login: 'test_client', password: randomBytes(20).toString('hex'), role: 'Администратор',
    };
    const id = await post(url, 'clients', client, 201);
    await post(url, 'clients', { ...client, phone: '70000000002' }, 409);
    const legal = { ...client, phone: '70000000003', login: 'company', kind: 'Юридическое лицо', company: 'Тест' };
    await post(url, 'clients', { ...legal, taxId: '123' }, 400);
    await post(url, 'clients', { ...legal, taxId: '12345678' }, 201);
    const user = await db.request().query(`
      select k.[Наименование] as category, len(p.[Пароль_хэш]) as size
      from dbo.[ПОЛЬЗОВАТЕЛЬ] p join dbo.[КАТЕГОРИЯ_ПОЛЬЗОВАТЕЛЯ] k
        on p.[FK_ID_категории] = k.[ID_категории] where p.[Логин] = N'test_client'
    `);
    assert.equal(user.recordset[0].category, 'Клиент');
    assert.ok(user.recordset[0].size > 128);
    const opts = await (await fetch(url + 'intake/options')).json();
    const car = { client: id, model: opts.models[0].id, body: opts.bodies[0].id,
      classId: opts.classes[0].id, plate: 'Х991ХХ99', vin: 'TEST1234567891234', year: 2020, mileage: 100 };
    await post(url, 'vehicles', { ...car, vin: 'invalid' }, 400);
    await post(url, 'vehicles', car, 201);
    const order = { client: id, plate: car.plate, advisor: opts.advisors[0].id, shop: opts.shops[0].id,
      repair: opts.repairs[0].id, reason: opts.reasons[0].id, payment: opts.payments[0].id, mileage: 123 };
    await post(url, 'orders', { ...order, mileage: 50 }, 400);
    const orderId = await post(url, 'orders', order, 201);
    const detail = await (await fetch(url + 'orders/' + orderId)).json();
    assert.equal(detail.status, 'Открыт');
    assert.equal(detail.mileage, 123);
    assert.equal(detail.plateNumber, car.plate);
  } finally {
    await closeDatabasePool();
    const pool = await getDatabasePool();
    await pool.request().batch('drop database [' + name + ']');
    await closeDatabasePool();
  }
});

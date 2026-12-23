import { sessionFetch, staffFetch } from '../support/session.js';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { randomBytes } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { app } from '../src/app.js';
import { getDatabasePool, closeDatabasePool } from '../src/config/database.js';

let fetch;

test('Формы получают справочники и отклоняют пустые запросы', async t => {
  const { url } = await start(t);
  assert.equal((await globalThis.fetch(url + 'orders')).status, 401);
  const mechanic = await staffFetch('Механик');
  assert.equal((await mechanic(url + 'clients')).status, 403);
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
  fetch = await staffFetch('Приёмщик заказов');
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
  if (response.status === 204 && status === 204) return;
  const result = await response.json();
  assert.equal(response.status, status, path + ' ' + (result.error ?? ''));
  return result.id;
}

// Запись проверяется только в отдельной базе, созданной этим тестом.
if (process.env.TEST_INTAKE === '1') test('Семь ролей, права клиента и полный цикл заказа', async t => {
  const name = 'sto_test_' + randomBytes(10).toString('hex');
  const admin = await getDatabasePool();
  await admin.request().batch('create database [' + name + ']');
  try {
    await closeDatabasePool();
    const db = await getDatabasePool(name);
    const check = await db.request().query('select db_name() as db');
    assert.equal(check.recordset[0].db, name);
    for (const script of ['01_create_tables', '02_insert_dictionaries', '04_views',
      '10_roles', '11_integrity', '05_procedures', '06_triggers', '07_indexes', '08_analytics',
      '09_repair_requests', '03_insert_test_data', '12_access', '11_integrity', '12_access', 'tests/15-access', '13_api', '13_api', 'tests/16-api',
      'tests/11-tests', 'tests/12-functional-tests', 'tests/13-procedure-tests', 'tests/14-analytics-tests']) {
      const file = new URL('../../database/' + script + '.sql', import.meta.url);
      const source = (await readFile(file, 'utf8')).replaceAll('[BD-2026-KR]', '[' + name + ']');
      for (const batch of source.split(/^\s*go\s*$/im)) {
        if (!batch.trim()) continue;
        const { recordsets } = await db.request().batch(batch);
        if (script.startsWith('tests/')) {
          const rows = recordsets.flat();
          const failed = rows.filter(row => row.Результат === 'Не пройдено');
          assert.deepEqual(failed, [], script + ': ' + JSON.stringify(failed.slice(0, 3)));
          for (const row of rows) if ('Не пройдено' in row) {
            console.log(script, row);
            assert.equal(row['Не пройдено'], 0);
          }
        }
      }
    }
    await assert.rejects(db.request().query("update dbo.[КЛИЕНТ] set [Адрес] = null"), { number: 547 });
    await assert.rejects(db.request().query("update dbo.[НАДБАВКА] set [Процент_надбавки] = 101"), { number: 547 });
    await assert.rejects(db.request().query("update dbo.[ТРАНСПОРТНОЕ_СРЕДСТВО] set [Год_выпуска] = 1950"), { number: 547 });
    const { url } = await start(t);
    const client = {
      kind: 'Физическое лицо', surname: 'Тест', firstName: 'Пример', phone: '70000000001',
      address: 'Учебный адрес', login: 'test_client', password: randomBytes(20).toString('hex'), role: 'Администратор системы',
    };
    const id = await post(url, 'clients', client, 201);
    await post(url, 'clients', client, 409);
    const legal = { ...client, phone: '70000000003', login: 'company', kind: 'Юридическое лицо', company: 'Тест' };
    await post(url, 'clients', { ...legal, taxId: '123' }, 400);
    await post(url, 'clients', { ...legal, taxId: '12345678' }, 201);
    const opts = await (await fetch(url + 'intake/options')).json();
    const car = { client: id, model: opts.models[0].id, body: opts.bodies[0].id,
      classId: opts.classes[0].id, plate: 'Х991ХХ99', vin: 'TEST1234567891234', year: 2020, mileage: 100 };
    await post(url, 'vehicles', { ...car, vin: 'invalid' }, 400);
    await post(url, 'vehicles', car, 201);
    const order = { client: id, plate: car.plate, advisor: opts.advisors[0].id, shop: opts.shops[0].id,
      repair: opts.repairs[0].id, reason: opts.reasons[0].id, payment: opts.payments[0].id, mileage: 123, due: '2099-12-31' };
    await post(url, 'orders', { ...order, mileage: 50 }, 400);
    await post(url, 'orders', { ...order, due: null }, 400);
    const orderId = await post(url, 'orders', order, 201);
    const path = 'orders/' + orderId;
    await post(url, path + '/edit', order, 204);
    const intake = fetch;
    assert.equal((await intake(url + 'requests')).status, 403);
    await post(url, 'requests/1/accept', {}, 403);
    fetch = await staffFetch('Бухгалтер');
    await post(url, path + '/finalize', { vat: 20 }, 400);
    fetch = intake;
    const login = await globalThis.fetch(url + 'login', {
      method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(client),
    });
    assert.equal(login.status, 204);
    fetch = sessionFetch(login.headers.get('set-cookie').split(';')[0]);
    const profile = await (await fetch(url + 'me')).json();
    assert.equal(profile.role, 'Заказчик');
    assert.deepEqual(profile.rights, ['orders']);
    for (const route of ['clients','vehicles','requests','accounts','stock','intake/options']) {
      assert.equal((await fetch(url + route)).status, 403);
    }
    await post(url, 'vehicles', car, 403);
    await post(url, 'requests', {}, 403);
    await post(url, 'orders', order, 403);
    assert.equal((await fetch(url + 'reports/overdue')).status, 403);
    assert.equal((await fetch(url + 'orders/1')).status, 404);
    assert.equal((await fetch(url + path)).status, 200);
    assert.deepEqual((await (await fetch(url + 'orders')).json()).items.map(row => row.id), [orderId]);
    await post(url, path + '/close', {}, 403);
    await post(url, 'logout', {}, 204);
    assert.equal((await fetch(url + path)).status, 401);
    fetch = await staffFetch('Администратор системы');
    const accounts = await (await fetch(url + 'accounts')).json();
    assert.equal(accounts.roles.length, 7);
    await post(url, 'orders', order, 403);
    await post(url, path + '/work', {}, 403);
    const employee = { ...client, phone: '70000000007', login: 'staff_test', role: 'Механик' };
    const staffId = await post(url, 'accounts', employee, 201);
    const change = { role: 'Бухгалтер', status: 'Активна' };
    await post(url, 'accounts/' + profile.id, change, 400);
    await post(url, 'accounts/' + (await (await fetch(url + 'me')).json()).id, change, 400);
    const session = await globalThis.fetch(url + 'login', {
      method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(employee),
    });
    const former = sessionFetch(session.headers.get('set-cookie').split(';')[0]);
    assert.equal((await former(url + path)).status, 404);
    await post(url, 'accounts/' + staffId, change, 204);
    assert.equal((await former(url + 'me')).status, 401);
    await post(url, 'accounts/' + staffId, { ...change, status: 'Заблокирована' }, 204);
    fetch = await staffFetch('Начальник СТО');
    await post(url, path + '/edit', order, 403);
    assert.equal((await fetch(url + 'accounts')).status, 403);
    fetch = await staffFetch('Кладовщик');
    const units = await (await fetch(url + 'inventory/units')).json();
    await post(url, 'inventory', { action: 'new', name: 'Тест', unit: units[0].id, minimum: 1, price: 99 }, 204);
    const code = (await (await fetch(url + 'stock')).json()).items.find(r => r.Запчасть === 'Тест').Артикул;
    const supplies = 'inventory/supplies';
    const draft = { code, supplier: 'Тест', quantity: 3 };
    const draftId = await post(url, supplies, { ...draft, action: 'create' }, 201);
    await post(url, supplies, { ...draft, action: 'update', id: draftId, quantity: 4 }, 200);
    assert.equal((await (await fetch(url + supplies)).json())[0].quantity, 4);
    await post(url, supplies, { action: 'delete', id: draftId }, 200);
    assert.deepEqual(await (await fetch(url + supplies)).json(), []);
    await post(url, 'inventory', { action: 'receive', code, quantity: 5 }, 204);
    await post(url, 'inventory', { action: 'decrease', code, quantity: 1 }, 204);
    await post(url, 'inventory', { action: 'minimum', code, minimum: 2 }, 204);
    assert.equal((await fetch(url + 'reports/overdue')).status, 403);
    const issue = { code, quantity: 1, source: 'СТО' };
    await post(url, path + '/part', { ...issue, source: 'Поставщик' }, 403);
    await post(url, path + '/part', { ...issue, source: 'Клиент' }, 403);
    await post(url, path + '/part', { ...issue, discount: 1 }, 403);
    await post(url, path + '/part', issue, 204);
    const stock = (await (await fetch(url + 'stock')).json()).items;
    assert.equal(stock.find(row => row.Артикул === code).Остаток, 3);
    const mechanic = await staffFetch('Механик');
    const mechanicId = (await (await mechanic(url + 'me')).json()).id;
    fetch = mechanic;
    await post(url, path + '/part', { code, quantity: 1, source: 'СТО' }, 403);
    await post(url, 'inventory', {}, 403);
    await post(url, supplies, { ...draft, action: 'create' }, 403);
    fetch = intake;
    const work = await (await fetch(url + 'orders/options/work')).json();
    await post(url, path + '/finalize', { vat: 20 }, 403);
    await post(url, path + '/work', { code: work.items[0].id, mechanic: mechanicId, hours: 2 }, 204);
    fetch = mechanic;
    const line = (await (await fetch(url + path)).json()).works[0].lineId;
    await post(url, path + '/part', { ...issue, discount: 1 }, 403);
    await post(url, path + '/complete', { line: line + 1, hours: 1 }, 400);

    await post(url, path + '/part', { code, source: 'СТО', quantity: 1 }, 204);
    fetch = await staffFetch('Бухгалтер');
    await post(url, path + '/finalize', { vat: 20 }, 204);
    const fixed = await (await fetch(url + path)).json();
    assert.equal(fixed.status, 'В работе');
    assert.equal(fixed.works.length, 1);
    assert.equal(fixed.parts.length, 2);
    await post(url, path + '/finish', {}, 400);
    fetch = mechanic;
    await post(url, path + '/complete', { line, hours: 1.5 }, 204);
    assert.equal((await (await fetch(url + path)).json()).works[0].actualHours, 1.5);
    fetch = await staffFetch('Бухгалтер');
    await post(url, path + '/close', {}, 400);
    await post(url, path + '/finish', {}, 204);
    await post(url, path + '/close', {}, 400);
    assert.equal((await fetch(url + 'reports/overdue?minimum=2')).status, 200);
    fetch = intake;
    await post(url, path + '/edit', order, 409);
    fetch = await staffFetch('Бухгалтер');
    await post(url, path + '/pay', { amount: 1 }, 400);
    fetch = await staffFetch('Бухгалтер');
    await post(url, path + '/pay', { amount: fixed.totalWithVat }, 204);
    await post(url, path + '/pay', { amount: fixed.totalWithVat }, 400);
    await post(url, path + '/close', {}, 204);
    const technical = await (await mechanic(url + path)).json();
    assert.equal(technical.works[0].actualHours, 1.5);
    assert.equal(technical.parts.length, 2);
    assert.doesNotMatch(JSON.stringify(technical), /payment|vat|total|price|rate|discount|surcharge|paidAt/i);
    const journal = (await (await mechanic(url + 'orders')).json()).items;
    assert.ok(journal.length && journal.every(row => row.totalWithVat == null));
    const inventory = (await (await mechanic(url + 'stock')).json()).items;
    assert.ok(inventory.length && inventory.every(row => !('Цена_без_НДС' in row)));
    const done = await (await fetch(url + path)).json();
    assert.equal(done.payment.status, 'Оплачено');
    assert.equal(done.status, 'Закрыт');
    fetch = intake;
    const second = await post(url, 'orders', order, 201);
    await post(url, 'orders/' + second + '/cancel', {}, 204);
    assert.equal((await (await fetch(url + 'orders/' + second)).json()).status, 'Отменён');
  } finally {
    await closeDatabasePool();
    const pool = await getDatabasePool();
    await pool.request().batch('drop database [' + name + ']');
    await closeDatabasePool();
  }
});

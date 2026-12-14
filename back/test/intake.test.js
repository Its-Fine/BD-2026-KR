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
  const mechanic = await staffFetch('Автомеханик');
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
  fetch = await staffFetch();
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
if (process.env.TEST_INTAKE === '1') test('Саморегистрация, права клиента и полный цикл заказа', async t => {
  const name = 'sto_test_' + randomBytes(10).toString('hex');
  const admin = await getDatabasePool();
  await admin.request().batch('create database [' + name + ']');
  try {
    await closeDatabasePool();
    const db = await getDatabasePool(name);
    const check = await db.request().query('select db_name() as db');
    assert.equal(check.recordset[0].db, name);
    for (const script of ['01_create_tables', '02_insert_dictionaries', '04_views',
      '05_procedures', '06_triggers', '03_insert_test_data', '09_repair_requests', '09_repair_requests']) {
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
    const signup = data => globalThis.fetch(url + 'register', {
      method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data),
    });
    assert.equal((await signup({ ...client, password: 'short' })).status, 400);
    const registered = await signup({ ...client, clientId: 1, userId: 1 });
    assert.equal(registered.status, 201);
    assert.deepEqual(await registered.json(), { registered: true });
    const self = sessionFetch(registered.headers.get('set-cookie').split(';')[0]);
    const profile = await (await self(url + 'me')).json();
    assert.equal(profile.role, 'Клиент');
    assert.deepEqual(profile.rights, ['orders', 'vehicles', 'requests', 'apply']);
    assert.deepEqual((await (await self(url + 'orders')).json()).items, []);
    assert.equal((await self(url + 'clients')).status, 403);
    assert.equal((await self(url + 'intake/options')).status, 403);
    const id = profile.clientId;
    assert.ok(id > 1);
    assert.equal((await signup({ ...client, login: 'other' })).status, 409);
    assert.equal((await signup({ ...client, phone: '70000000002' })).status, 409);
    await post(url, 'clients', { ...client, phone: '70000000002' }, 409);
    const legal = { ...client, phone: '70000000003', login: 'company', kind: 'Юридическое лицо', company: 'Тест' };
    await post(url, 'clients', { ...legal, taxId: '123' }, 400);
    await post(url, 'clients', { ...legal, taxId: '12345678' }, 201);
    const existing = await signup({ ...client, login: 'another', phone: legal.phone });
    assert.equal(existing.status, 409);
    assert.equal(existing.headers.get('set-cookie'), null);
    const company = await signup({ ...legal, login: 'self_company', phone: '70000000004', taxId: '1234567890' });
    assert.equal(company.status, 201);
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
    const staff = fetch;
    const second = sessionFetch(company.headers.get('set-cookie').split(';')[0]);
    fetch = self;
    const choices = await (await self(url + 'requests/options')).json();
    assert.equal(choices.clients, undefined);
    assert.deepEqual(choices.vehicles, []);
    await post(url, 'vehicles', { ...car, client: 1 }, 201);
    assert.equal((await (await self(url + 'vehicles')).json()).items.length, 1);
    assert.equal((await (await second(url + 'vehicles')).json()).items.length, 0);
    fetch = staff;
    const order = { client: id, plate: car.plate, advisor: opts.advisors[0].id, shop: opts.shops[0].id,
      repair: opts.repairs[0].id, reason: opts.reasons[0].id, payment: opts.payments[0].id, mileage: 123 };
    await post(url, 'orders', { ...order, mileage: 50 }, 400);
    const application = { ...order, description: 'Проверка подвески', client: 1 };
    fetch = second;
    await post(url, 'requests', application, 404);
    fetch = self;
    await post(url, 'orders', order, 403);
    await post(url, 'requests', { ...application, preferred: '2000-01-01' }, 400);
    const cancelled = await post(url, 'requests', application, 201);
    fetch = second;
    await post(url, 'requests/' + cancelled + '/cancel', {}, 409);
    assert.deepEqual((await (await second(url + 'requests')).json()).items, []);
    fetch = self;
    await post(url, 'requests/' + cancelled + '/cancel', {}, 204);
    const rejected = await post(url, 'requests', application, 201);
    const requestId = await post(url, 'requests', application, 201);
    const accept = 'requests/' + requestId + '/accept';
    await post(url, accept, order, 403);
    fetch = await staffFetch('Мастер-приёмщик');
    await post(url, 'requests/' + rejected + '/reject', { note: 'Нет мест' }, 204);
    await post(url, 'requests/' + cancelled + '/accept', order, 409);
    await post(url, accept, { ...order, mileage: 1 }, 400);
    const responses = await Promise.all([1, 2].map(() => fetch(url + accept, {
      method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ ...order, client: 1, advisor: 0, plate: 'invalid' }),
    })));
    assert.deepEqual(responses.map(r => r.status).sort(), [201, 409]);
    const orderId = (await responses.find(r => r.status === 201).json()).id;
    const list = (await (await self(url + 'requests')).json()).items;
    assert.deepEqual(list.map(r => r.status), ['Принята', 'Отклонена', 'Отменена']);
    assert.equal(list[0].orderId, orderId);
    assert.equal(list[1].rejection, 'Нет мест');
    fetch = self;
    await post(url, 'requests/' + requestId + '/cancel', {}, 409);
    fetch = staff;
    assert.equal((await self(url + 'orders/' + orderId)).status, 200);
    const detail = await (await fetch(url + 'orders/' + orderId)).json();
    assert.equal(detail.status, 'Открыт');
    assert.equal(detail.mileage, 123);
    assert.equal(detail.plateNumber, car.plate);
    const path = 'orders/' + orderId;
    const adminFetch = fetch;
    const login = await globalThis.fetch(url + 'login', {
      method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(client),
    });
    assert.equal(login.status, 204);
    fetch = sessionFetch(login.headers.get('set-cookie').split(';')[0]);
    assert.equal((await fetch(url + 'clients')).status, 403);
    assert.equal((await fetch(url + 'reports/overdue')).status, 403);
    assert.equal((await fetch(url + 'orders/1')).status, 404);
    assert.equal((await fetch(url + path)).status, 200);
    assert.deepEqual((await (await fetch(url + 'orders')).json()).items.map(row => row.id), [orderId]);
    await post(url, path + '/close', {}, 403);
    await post(url, 'logout', {}, 204);
    assert.equal((await fetch(url + path)).status, 401);
    fetch = adminFetch;
    const work = await (await fetch(url + 'orders/options/work')).json();
    const parts = await (await fetch(url + 'orders/options/part')).json();
    await post(url, path + '/finalize', { vat: 20 }, 400);
    await post(url, path + '/work', { code: work.items[0].id, mechanic: work.mechanics[0].id, hours: 2 }, 204);
    await post(url, path + '/part', { code: parts.items[0].id, source: 'СТО', quantity: 1 }, 204);
    await post(url, path + '/finalize', { vat: 20 }, 204);
    const fixed = await (await fetch(url + path)).json();
    assert.equal(fixed.status, 'В работе');
    assert.equal(fixed.works.length, 1);
    assert.equal(fixed.parts.length, 1);
    await post(url, path + '/part', { code: parts.items[0].id, source: 'СТО', quantity: 1 }, 400);
    await post(url, path + '/pay', { amount: 1 }, 400);
    fetch = await staffFetch('Бухгалтер');
    await post(url, path + '/pay', { amount: fixed.totalWithVat }, 204);
    await post(url, path + '/pay', { amount: fixed.totalWithVat }, 400);
    await post(url, path + '/close', {}, 403);
    fetch = await staffFetch('Мастер-приёмщик');
    await post(url, path + '/close', {}, 204);
    const done = await (await fetch(url + path)).json();
    assert.equal(done.payment.status, 'Оплачено');
    assert.equal(done.status, 'Закрыт');
    assert.equal((await (await self(url + 'requests')).json()).items[0].orderStatus, 'Закрыт');
    assert.equal((await (await self(url + path)).json()).payment.status, 'Оплачено');
  } finally {
    await closeDatabasePool();
    const pool = await getDatabasePool();
    await pool.request().batch('drop database [' + name + ']');
    await closeDatabasePool();
  }
});

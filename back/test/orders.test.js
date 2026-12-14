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
  url = `http://127.0.0.1:${server.address().port}/api/orders`;
});

after(async () => {
  server.close();
  await closeDatabasePool();
});

test('Некорректные запросы возвращают 400', async () => {
  for (const suffix of ['?limit=0', '?limit=101', '?limit=1&limit=2', '?offset=-1',
    '?limit=1.5', '/0', '/abc', '/2147483648']) {
    const response = await fetch(url + suffix);
    assert.equal(response.status, 400, suffix);
    assert.ok((await response.json()).error);
  }
});

test('Журнал совпадает с представлением, страницы идут по порядку', async () => {
  const pool = await getDatabasePool();
  const expected = await pool.request().query(`
    select top (10) [ID_заказ_наряда] as [id], [Общая_сумма_с_НДС] as [totalWithVat]
    from dbo.[V_ЗАКАЗ_НАРЯДЫ]
    order by [Дата_оформления] desc, [ID_заказ_наряда] desc;
  `);
  const response = await fetch(url);
  assert.equal(response.status, 200);
  const { items, limit, offset } = await response.json();
  assert.equal(limit, 10);
  assert.equal(offset, 0);
  assert.deepEqual(items.map(({ id, totalWithVat }) => ({ id, totalWithVat })),
    expected.recordset.map(row => ({ ...row })));

  const page = await (await fetch(url + '?limit=2&offset=1')).json();
  assert.deepEqual(page.items, items.slice(1, 3));
  const empty = await (await fetch(url + '?offset=2147483647')).json();
  assert.deepEqual(empty.items, []);
});

test('Карточка совпадает с журналом и данными по строкам и оплате', async t => {
  const { items } = await (await fetch(url)).json();
  if (!items.length) return t.skip('В базе нет заказ-нарядов.');

  const first = items[0];
  const response = await fetch(url + '/' + first.id);
  assert.equal(response.status, 200);
  const detail = await response.json();
  for (const key of Object.keys(first)) assert.equal(detail[key], first[key], key);
  assert.match(detail.createdDate, /^\d{4}-\d{2}-\d{2}$/);

  const pool = await getDatabasePool();
  const result = await pool.request().input('id', first.id).query(`
    select
      (select count(*) from dbo.[V_РАБОТЫ_В_ЗАКАЗАХ] where [FK_ID_заказ_наряда] = @id) as [works],
      (select count(*) from dbo.[V_ЗАПЧАСТИ_В_ЗАКАЗАХ] where [FK_ID_заказ_наряда] = @id) as [parts],
      (select [ID_оплаты] from dbo.[V_ОПЛАТЫ] where [FK_ID_заказ_наряда] = @id) as [paymentId];
  `);
  const row = result.recordset[0];
  assert.equal(detail.works.length, row.works);
  assert.equal(detail.parts.length, row.parts);
  assert.equal(detail.payment?.id ?? null, row.paymentId);
});

test('Несуществующий номер возвращает 404', async () => {
  const pool = await getDatabasePool();
  const result = await pool.request().query(`
    select isnull(max([ID_заказ_наряда]), 0) as [maxId] from dbo.[V_ЗАКАЗ_НАРЯДЫ];
  `);
  const response = await fetch(url + '/' + (result.recordset[0].maxId + 1));
  assert.equal(response.status, 404);
  assert.equal((await response.json()).error, 'Заказ-наряд не найден.');
});

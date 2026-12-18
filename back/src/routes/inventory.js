import { Router } from 'express';
import sql from 'mssql';
import { getDatabasePool } from '../config/database.js';
import { field, invalid } from '../services/clients.js';
import { number } from './intake.routes.js';

export const inventory = Router();

inventory.get('/supplies', async (req, res) => {
  const db = await getDatabasePool();
  const result = await db.request().input('actor', req.user.id).execute('api.ЧЕРНОВИКИ');
  res.json(result.recordset);
});

inventory.post('/supplies', async (req, res) => {
  const data = req.body ?? {};
  const db = await getDatabasePool();
  const request = db.request().input('actor', req.user.id);
  if (data.action !== 'create') request.input('id', sql.Int, number(data.id));
  if (data.action !== 'delete') {
    request.input('supplier', field(data.supplier, 100)).input('code', sql.Int, number(data.code))
      .input('quantity', sql.Int, number(data.quantity));
  }
  const commands = {
    create: 'api.ДОБАВИТЬ_ЧЕРНОВИК',
    update: 'api.ИЗМЕНИТЬ_ЧЕРНОВИК',
    delete: 'api.УДАЛИТЬ_ЧЕРНОВИК',
  };
  if (typeof data.action !== 'string' || !Object.hasOwn(commands, data.action)) invalid();
  const result = await request.execute(commands[data.action]);
  if (!result.recordset.length) return res.status(404).json({ error: 'Черновик уже удалён.' });
  res.status(data.action === 'create' ? 201 : 200).json(result.recordset[0]);
});

inventory.get('/units', async (req, res) => {
  const db = await getDatabasePool();
  const result = await db.request().input('actor', req.user.id).execute('api.ЕДИНИЦЫ');
  res.json(result.recordset);
});

inventory.post('/', async (req, res) => {
  const data = req.body ?? {};
  const db = await getDatabasePool();
  const request = db.request().input('actor', req.user.id);
  if (data.action !== 'new') request.input('Артикул', sql.Int, number(data.code));
  if (['new', 'price'].includes(data.action)) {
    if (!/^\d{1,10}(\.\d{1,2})?$/.test(data.price) || +data.price < 0) invalid('Проверьте цену.');
    request.input('Цена', sql.Decimal(12, 2), +data.price);
  }
  if (['new', 'minimum'].includes(data.action)) {
    request.input('minimum', sql.Int, number(data.minimum));
  }
  switch (data.action) {
    case 'new':
      await request.input('name', field(data.name, 100)).input('unit', sql.Int, number(data.unit)).execute('api.НОВАЯ_ДЕТАЛЬ');
      break;
    case 'minimum':
      if (!(await request.execute('api.МИНИМУМ')).recordset[0].changed) invalid();
      break;
    case 'price':
      await request.execute('api.ЦЕНА');
      break;
    case 'receive':
    case 'increase':
    case 'decrease':
      request.input('Количество', sql.Int, number(data.quantity));
      if (data.action === 'receive') await request.execute('api.ПРИХОД');
      else await request.input('Уменьшение', sql.Bit, data.action === 'decrease').execute('api.КОРРЕКТИРОВКА');
      break;
    default: invalid();
  }
  res.sendStatus(204);
});

inventory.use((error, _req, res, next) => {
  if (error.number >= 50000 && error.number < 60000) return res.status(400).json({ error: error.message });
  if ([547, 8115, 2627, 2601].includes(error.number)) return res.status(400).json({ error: 'Проверьте данные запчасти.' });
  next(error);
});

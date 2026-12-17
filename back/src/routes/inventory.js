import { Router } from 'express';
import sql from 'mssql';
import { getDatabasePool } from '../config/database.js';
import { field, invalid } from '../services/clients.js';
import { number } from './intake.routes.js';

export const inventory = Router();

inventory.get('/supplies', async (_req, res) => {
  const db = await getDatabasePool();
  const result = await db.request().query(`
    execute as user = N'sto_Кладовщик';
    select [ID_заявки] as id, [Поставщик] as supplier, [FK_Артикул] as code, [Количество] as quantity
    from dbo.[ЗАЯВКА_ПОСТАВЩИКУ] order by [ID_заявки] desc;
    revert;`);
  res.json(result.recordset);
});

inventory.post('/supplies', async (req, res) => {
  const data = req.body ?? {};
  const db = await getDatabasePool();
  const request = db.request();
  if (data.action !== 'create') request.input('id', sql.Int, number(data.id));
  if (data.action !== 'delete') {
    request.input('supplier', field(data.supplier, 100)).input('code', sql.Int, number(data.code))
      .input('quantity', sql.Int, number(data.quantity));
  }
  const commands = {
    create: `insert dbo.[ЗАЯВКА_ПОСТАВЩИКУ] ([Поставщик], [FK_Артикул], [Количество])
      output inserted.[ID_заявки] as id values (@supplier, @code, @quantity)`,
    update: `update dbo.[ЗАЯВКА_ПОСТАВЩИКУ] set [Поставщик] = @supplier, [FK_Артикул] = @code,
      [Количество] = @quantity output inserted.[ID_заявки] as id where [ID_заявки] = @id`,
    delete: `delete from dbo.[ЗАЯВКА_ПОСТАВЩИКУ] output deleted.[ID_заявки] as id where [ID_заявки] = @id`,
  };
  if (typeof data.action !== 'string' || !Object.hasOwn(commands, data.action)) invalid();
  const result = await request.query(`execute as user = N'sto_Кладовщик'; ${commands[data.action]}; revert;`);
  if (!result.recordset.length) return res.status(404).json({ error: 'Черновик уже удалён.' });
  res.status(data.action === 'create' ? 201 : 200).json(result.recordset[0]);
});

inventory.get('/units', async (_req, res) => {
  const db = await getDatabasePool();
  const result = await db.request().query(`
    select [ID_ед_измерения] as id, [Наименование] as label
    from dbo.[ЕДИНИЦА_ИЗМЕРЕНИЯ] order by label`);
  res.json(result.recordset);
});

inventory.post('/', async (req, res) => {
  const data = req.body ?? {};
  const db = await getDatabasePool();
  const request = db.request();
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
      await request.input('name', field(data.name, 100)).input('unit', sql.Int, number(data.unit)).query(`
        set xact_abort on;
        begin transaction;
        insert dbo.[НОМЕНКЛАТУРА_ЗАПЧАСТЕЙ] ([Наименование], [FK_ID_ед_измерения]) values (@name, @unit);
        declare @code int = scope_identity();
        insert dbo.[ОСТАТОК_НА_СКЛАДЕ] ([FK_Артикул], [Минимальный_остаток]) values (@code, @minimum);
        exec dbo.[P_ИЗМЕНИТЬ_ЦЕНУ_ЗАПЧАСТИ] @Артикул = @code, @Цена = @Цена;
        commit transaction;`);
      break;
    case 'minimum':
      if (!(await request.query(`
        update dbo.[ОСТАТОК_НА_СКЛАДЕ] set [Минимальный_остаток] = @minimum
        where [FK_Артикул] = @Артикул;
        select @@rowcount as changed;`)).recordset[0].changed) invalid();
      break;
    case 'price':
      await request.execute('dbo.P_ИЗМЕНИТЬ_ЦЕНУ_ЗАПЧАСТИ');
      break;
    case 'receive':
    case 'increase':
    case 'decrease':
      request.input('Количество', sql.Int, number(data.quantity)).input('Пользователь', sql.Int, req.user.id);
      if (data.action === 'receive') await request.execute('dbo.P_ПОСТУПЛЕНИЕ_НА_СКЛАД');
      else await request.input('Уменьшение', sql.Bit, data.action === 'decrease').execute('dbo.P_КОРРЕКТИРОВКА_СКЛАДА');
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

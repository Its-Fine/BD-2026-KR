import { Router } from 'express';
import sql from 'mssql';
import { allow } from '../auth.js';
import { getDatabasePool } from '../config/database.js';

export const actions = Router();

actions.get('/options/:kind', async (req, res) => {
  const { kind } = req.params;
  if (!['work', 'part'].includes(kind) || !req.user.rights.includes(kind)) {
    return res.status(403).json({ error: 'Нет доступа.' });
  }
  const pool = await getDatabasePool();
  const result = await pool.request().input('actor', req.user.id)
    .execute(kind === 'work' ? 'api.ВЫБОР_РАБОТ' : 'api.ВЫБОР_ДЕТАЛЕЙ');
  const [items, discounts, mechanics, extras] = result.recordsets;
  res.json({ items, discounts, mechanics, extras });
});

function numeric(value, decimal = false) {
  const pattern = decimal ? /^\d{1,10}(\.\d{1,2})?$/ : /^\d+$/;
  if (!['string', 'number'].includes(typeof value) || !pattern.test(value) ||
      (!decimal && (+value < 1 || +value > 2147483647))) {
    throw Object.assign(new Error('Проверьте числовые поля.'), { statusCode: 400 });
  }
  return Number(value);
}

actions.post('/:id/edit', allow('editOrder'), async (req, res) => {
  const pool = await getDatabasePool();
  const data = req.body ?? {};
  try {
    const result = await pool.request().input('id', sql.Int, numeric(req.params.id))
      .input('reason', sql.Int, numeric(data.reason)).input('repair', sql.Int, numeric(data.repair))
      .input('method', sql.Int, numeric(data.payment)).input('actor', req.user.id).execute('api.ИЗМЕНИТЬ_НАРЯД');
    if (!result.recordset[0].changed) return res.status(409).json({ error: 'Заказ недоступен для изменения.' });
    res.sendStatus(204);
  } catch (error) {
    if (error.number === 547) return res.status(400).json({ error: 'Ошибка выбора справочника.' });
    throw error;
  }
});

const procedures = {
  cancel: 'P_ОТМЕНИТЬ_ЗАКАЗ', finish: 'P_ЗАВЕРШИТЬ_РАБОТЫ',
  complete: 'P_ОТМЕТИТЬ_ВЫПОЛНЕНИЕ', work: 'P_ДОБАВИТЬ_РАБОТУ', part: 'P_ДОБАВИТЬ_ЗАПЧАСТЬ',
  finalize: 'P_ОФОРМИТЬ_ЗАКАЗ_НАРЯД', pay: 'P_ОПЛАТИТЬ_ЗАКАЗ', close: 'P_ЗАКРЫТЬ_ЗАКАЗ',
};

for (const [action, procedure] of Object.entries(procedures)) {
  actions.post('/:id/' + action, allow(action), async (req, res) => {
    const data = req.body ?? {};
    const pool = await getDatabasePool();
    const request = pool.request().input('Заказ', sql.Int, numeric(req.params.id));
    if (action === 'work' || action === 'part') {
      request.input('Артикул', sql.Int, numeric(data.code));
      if (data.discount) request.input('Акция', sql.Int, numeric(data.discount));
    }
    if (action === 'work') {
      request.input('Исполнитель', sql.Int, numeric(data.mechanic));
      request.input('Часы', sql.Decimal(8, 2), numeric(data.hours, true));
      if (data.extra) request.input('Надбавка', sql.Int, numeric(data.extra));
    }
    if (action === 'complete') {
      request.input('Строка', sql.Int, numeric(data.line));
      request.input('Часы', sql.Decimal(8, 2), numeric(data.hours, true));
    }
    if (action === 'part') {
      request.input('Количество', sql.Int, numeric(data.quantity));
      if (!['СТО', 'Клиент', 'Поставщик'].includes(data.source)) return res.status(400).json({ error: 'Выберите источник.' });
      request.input('Источник', sql.NVarChar(50), data.source);
    }
    if (action === 'finalize') request.input('Ставка_НДС', sql.Decimal(5, 2), numeric(data.vat, true));
    if (action === 'pay') request.input('Сумма', sql.Decimal(12, 2), numeric(data.amount, true));
    try {
      await request.input('actor', req.user.id).execute('api.' + procedure);
      res.sendStatus(204);
    } catch (error) {
      if (error.number === 53300) throw error;
      if (error.number >= 50000 && error.number < 60000) return res.status(400).json({ error: error.message });
      if ([547, 8115].includes(error.number)) return res.status(400).json({ error: 'Проверьте значения полей.' });
      throw error;
    }
  });
}

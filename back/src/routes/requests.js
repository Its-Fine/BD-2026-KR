import { Router } from 'express';
import sql from 'mssql';
import { allow } from '../auth.js';
import { getDatabasePool } from '../config/database.js';
import { field } from '../services/clients.js';
import { number, date } from './intake.routes.js';

export const requests = Router();

requests.get('/', async (req, res) => {
  const pool = await getDatabasePool();
  const result = await pool.request().input('actor', req.user.id).execute('api.ЗАЯВКИ');
  res.json({ items: result.recordset });
});

requests.post('/:id/reject', allow('intake'), async (req, res) => {
    const pool = await getDatabasePool();
    const result = await pool.request()
      .input('id', sql.Int, number(req.params.id))
      .input('note', sql.NVarChar(500), field(req.body?.note, 500))
      .input('actor', req.user.id).execute('api.ОТКЛОНИТЬ_ЗАЯВКУ');
    if (!result.recordset.length) return res.status(409).json({ error: 'Заявка уже обработана или не найдена.' });
    res.sendStatus(204);
});

requests.post('/:id/accept', allow('intake'), async (req, res) => {
  const data = req.body ?? {};
  const pool = await getDatabasePool();
  const result = await pool.request()
    .input('Заявка', sql.Int, number(req.params.id))
    .input('actor', sql.Int, req.user.id)
    .input('Вид_ремонта', sql.Int, number(data.repair))
    .input('Пробег', sql.Int, number(data.mileage))
    .input('Плановая_дата_закрытия', sql.Date, date(data.planned))
    .input('Срок_оплаты', sql.Date, date(data.due))
    .output('ID_заказа', sql.Int)
    .execute('api.ПРИНЯТЬ_ЗАЯВКУ');
  res.status(201).json({ id: result.output.ID_заказа });
});

requests.use((error, _req, res, next) => {
  if (error.number === 547) return res.status(400).json({ error: 'Проверьте даты и выбранные справочники.' });
  if (error.number >= 50000 && error.number < 60000) {
    return res.status(error.number === 53001 ? 409 : 400).json({ error: error.message });
  }
  next(error);
});

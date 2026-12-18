import { Router } from 'express';
import { revokeSessions } from '../auth.js';
import { getDatabasePool } from '../config/database.js';
import { field, invalid, createClient } from '../services/clients.js';
import { passwordHash } from '../services/password.js';

export const accounts = Router();

accounts.get('/', async (req, res) => {
  const db = await getDatabasePool();
  const { recordsets: [items, roles] } = await db.request().input('actor', req.user.id).execute('api.УЧЁТНЫЕ_ЗАПИСИ');
  res.json({ items, roles: roles.map(row => row.label) });
});

accounts.post('/', async (req, res) => {
  const data = req.body ?? {};
  if (data.role === 'Заказчик') {
    const { id } = await createClient(data, req.user.id);
    return res.status(201).json({ id });
  }
  const phone = field(data.phone, 25).replace(/[+()\s-]/g, '');
  if (!/^\d{10,11}$/.test(phone)) invalid('Телефон должен содержать 10 или 11 цифр.');
  if (typeof data.password !== 'string' || data.password.length < 12 || data.password.length > 128) {
    invalid('Пароль должен содержать от 12 до 128 символов.');
  }
  const db = await getDatabasePool();
  const result = await db.request().input('role', field(data.role, 50))
    .input('surname', field(data.surname, 30)).input('name', field(data.firstName, 30))
    .input('middle', field(data.middleName, 30, true)).input('phone', phone)
    .input('login', field(data.login, 100)).input('hash', await passwordHash(data.password))
    .input('actor', req.user.id).execute('api.НОВЫЙ_СОТРУДНИК');
  if (!result.recordset.length) invalid('Неизвестная роль.');
  res.status(201).json(result.recordset[0]);
});

accounts.post('/:id', async (req, res) => {
  const id = Number(req.params.id);
  if (!Number.isInteger(id) || id < 1 || id > 2147483647) invalid();
  if (id === req.user.id) invalid('Нельзя изменить свою роль или статус.');
  const role = field(req.body?.role, 50);
  const status = field(req.body?.status, 20);
  if (!['Активна', 'Неактивна', 'Заблокирована'].includes(status)) invalid();
  const db = await getDatabasePool();
  const { recordset } = await db.request().input('id', id).input('role', role).input('status', status).input('actor', req.user.id).execute('api.ИЗМЕНИТЬ_ПОЛЬЗОВАТЕЛЯ');
  if (!recordset.length) invalid('Роль недоступна для этой записи.');
  revokeSessions(id);
  res.sendStatus(204);
});

accounts.use((error, _req, res, next) => {
  if ([2601, 2627].includes(error.number)) return res.status(409).json({ error: 'Телефон или логин уже занят.' });
  next(error);
});

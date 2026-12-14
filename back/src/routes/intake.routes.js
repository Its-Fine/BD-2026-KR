import { Router } from 'express';
import { promisify } from 'node:util';
import { randomBytes, scrypt } from 'node:crypto';
import { options, registerClient, addVehicle, openOrder } from '../repositories/intake.repository.js';

export const intakeRouter = Router();
const derive = promisify(scrypt);

function invalid(message = 'Проверьте обязательные поля и формат данных.') {
  throw Object.assign(new Error(message), { statusCode: 400 });
}

function field(value, max, optional = false) {
  if (optional && (value == null || value === '')) return null;
  if (typeof value !== 'string' || !value.trim() || value.trim().length > max) invalid();
  return value.trim();
}

function number(value) {
  if (!['number', 'string'].includes(typeof value) || !/^\d+$/.test(value) || +value > 2147483647) invalid();
  return Number(value);
}

function date(value) {
  if (value == null || value === '') return null;
  const parsed = new Date(field(value, 10) + 'T00:00:00Z');
  if (isNaN(parsed.getTime()) || parsed.toISOString().slice(0, 10) !== value) invalid('Проверьте дату.');
  return parsed;
}

async function client(data) {
  const kind = field(data.kind, 30);
  const legal = kind === 'Юридическое лицо';
  if (!legal && kind !== 'Физическое лицо') invalid();
  const phone = field(data.phone, 25).replace(/[+()\s-]/g, '');
  if (!/^\d{10,11}$/.test(phone)) invalid('Введите 10 или 11 цифр телефона.');
  if (typeof data.password !== 'string' || data.password.length < 12 || data.password.length > 128) {
    invalid('Пароль должен содержать от 12 до 128 символов.');
  }
  const record = {
    kind, phone, login: field(data.login, 100), surname: field(data.surname, 30),
    firstName: field(data.firstName, 30), middleName: field(data.middleName, 30, true),
    company: legal ? field(data.company, 200) : null, taxId: legal ? field(data.taxId, 10) : null,
    address: field(data.address, 250, true),
  };
  const salt = randomBytes(16).toString('hex');
  const hash = await derive(data.password, salt, 64, { N: 32768, r: 8, p: 3, maxmem: 64 * 1024 ** 2 });
  record.hash = ['scrypt', 32768, 8, 3, salt, hash.toString('hex')].join('$');
  return registerClient(record);
}

function vehicle(data) {
  return addVehicle({
    client: number(data.client), model: number(data.model), classId: number(data.classId),
    body: number(data.body), plate: field(data.plate, 9).toUpperCase(), vin: field(data.vin, 17).toUpperCase(),
    year: number(data.year), mileage: number(data.mileage), color: field(data.color, 20, true),
  });
}

function order(data) {
  return openOrder({
    client: number(data.client), plate: field(data.plate, 9), mileage: number(data.mileage),
    advisor: number(data.advisor), shop: number(data.shop), repair: number(data.repair),
    reason: number(data.reason), payment: number(data.payment), due: date(data.due), planned: date(data.planned),
  });
}

intakeRouter.get('/intake/options', async (_req, res) => res.json(await options()));

for (const [path, create] of Object.entries({ clients: client, vehicles: vehicle, orders: order })) {
  intakeRouter.post('/' + path, async (req, res) => {
    const origin = req.get('origin');
    if (origin && !['http://127.0.0.1:5173', 'http://localhost:5173'].includes(origin)) {
      return res.status(403).json({ error: 'Запрос разрешён только из локального интерфейса.' });
    }
    if (!req.is('application/json') || !req.body) invalid();
    try {
      res.status(201).json(await create(req.body));
    } catch (error) {
      if (error.statusCode === 400) throw error;
      if ([2601, 2627].includes(error.number)) {
        return res.status(409).json({ error: path === 'clients'
          ? 'Телефон или логин уже используется.' : 'Госномер или VIN уже используется.' });
      }
      if (error.number >= 50000 && error.number < 60000) invalid(error.message);
      if (error.number === 547) invalid({
        clients: 'Проверьте реквизиты организации. ИНН / ЕДРПОУ должен содержать 8 или 10 цифр.',
        vehicles: 'Проверьте госномер (кириллица), VIN, год выпуска и выбранные справочники.',
        orders: 'Проверьте срок оплаты и выбранные справочники.',
      }[path]);
      console.error('Ошибка записи', path, error.number ?? error.code);
      res.status(500).json({ error: 'Не удалось сохранить данные. Проверьте подключение к базе.' });
    }
  });
}

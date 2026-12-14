import { Router } from 'express';
import { allow } from '../auth.js';
import { createClient, field, invalid } from '../services/clients.js';
import { options, addVehicle, openOrder } from '../repositories/intake.repository.js';

export const intakeRouter = Router();

export function number(value) {
  if (!['number', 'string'].includes(typeof value) || !/^\d+$/.test(value) || +value > 2147483647) invalid();
  return Number(value);
}

export function date(value) {
  if (value == null || value === '') return null;
  const parsed = new Date(field(value, 10) + 'T00:00:00Z');
  if (isNaN(parsed.getTime()) || parsed.toISOString().slice(0, 10) !== value) invalid('Проверьте дату.');
  return parsed;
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

intakeRouter.get('/requests/options', allow('apply'), async (req, res) => res.json(await options(req.user.clientId)));
intakeRouter.get('/intake/options', allow('intake'), async (_req, res) => res.json(await options()));

intakeRouter.post('/clients', allow('intake'), async (req, res) => {
  const { id } = await createClient(req.body);
  res.status(201).json({ id });
});

for (const [path, create] of Object.entries({ vehicles: vehicle, orders: order })) {
  intakeRouter.post('/' + path, async (req, res) => {
    const personal = path === 'vehicles' && req.user.rights.includes('apply');
    if (!personal && !req.user.rights.includes('intake')) return res.status(403).json({ error: 'Нет доступа.' });
    if (!req.is('application/json') || !req.body) invalid();
    try {
      if (personal) req.body.client = req.user.clientId;
      if (path === 'orders' && req.user.role === 'Мастер-приёмщик') req.body.advisor = req.user.id;
      res.status(201).json(await create(req.body));
    } catch (error) {
      if (error.statusCode === 400) throw error;
      if ([2601, 2627].includes(error.number)) {
        return res.status(409).json({ error: 'Госномер или VIN уже используется.' });
      }
      if (error.number >= 50000 && error.number < 60000) invalid(error.message);
      if (error.number === 547) invalid({
        vehicles: 'Проверьте госномер (кириллица), VIN, год выпуска и выбранные справочники.',
        orders: 'Проверьте срок оплаты и выбранные справочники.',
      }[path]);
      console.error('Ошибка записи', path, error.number ?? error.code);
      res.status(500).json({ error: 'Не удалось сохранить данные. Проверьте подключение к базе.' });
    }
  });
}

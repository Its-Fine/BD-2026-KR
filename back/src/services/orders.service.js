import { findOrderById, findOrders } from '../repositories/orders.repository.js';

const maxSqlInt = 2_147_483_647;

function parseInteger(value, name, min, max) {
  const number = Number(value);
  if (typeof value !== 'string' || !/^\d+$/.test(value) || number < min || number > max) {
    const error = new Error(`${name} должен быть целым числом от ${min} до ${max}.`);
    error.statusCode = 400;
    throw error;
  }
  return number;
}

export async function readOrders({ limit = '10', offset = '0' }, clientId) {
  const pageSize = parseInteger(limit, 'limit', 1, 100);
  const skip = parseInteger(offset, 'offset', 0, maxSqlInt);
  const items = await findOrders(pageSize, skip, clientId);
  return { items, limit: pageSize, offset: skip };
}

export async function readOrder(id, clientId) {
  return findOrderById(parseInteger(id, 'id', 1, maxSqlInt), clientId);
}

import { readOrder, readOrders } from '../services/orders.service.js';

export async function getOrders(request, response) {
  response.json(await readOrders(request.query, request.user));
}

export async function getOrder(request, response) {
  const order = await readOrder(request.params.id, request.user);
  if (!order) {
    return response.status(404).json({ error: 'Заказ-наряд не найден.' });
  }
  response.json(order);
}

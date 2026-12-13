import { Router } from 'express';
import { getOrder, getOrders } from '../controllers/orders.controller.js';

export const ordersRouter = Router();

ordersRouter.get('/', getOrders);
ordersRouter.get('/:id', getOrder);

import { Router } from 'express';
import {
  getApplicationHealth,
  getDatabaseHealth,
} from '../controllers/health.controller.js';

export const healthRouter = Router();

healthRouter.get('/', getApplicationHealth);
healthRouter.get('/database', getDatabaseHealth);

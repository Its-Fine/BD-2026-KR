import { accounts } from './routes/accounts.js';
import { inventory } from './routes/inventory.js';
import { requests } from './routes/requests.js';
import { auth, allow } from './auth.js';
import { actions } from './routes/actions.js';
import cors from 'cors';
import express from 'express';
import { env } from './config/env.js';
import { errorHandler } from './middleware/error-handler.js';
import { notFoundHandler } from './middleware/not-found.js';
import { catalogRouter } from './routes/catalog.routes.js';
import { intakeRouter } from './routes/intake.routes.js';
import { healthRouter } from './routes/health.routes.js';
import { ordersRouter } from './routes/orders.routes.js';

export const app = express();

app.disable('x-powered-by');
app.use(
  cors({
    origin: env.clientOrigin,
  }),
);
app.use(express.json({ limit: '1mb' }));

app.use('/api/health', healthRouter);
app.use('/api', auth);
app.use('/api/accounts', allow('accounts'), accounts);
app.use('/api/inventory', allow('inventory'), inventory);
app.use('/api/orders', allow('orders'), actions, ordersRouter);
app.use('/api', catalogRouter);
app.use('/api', intakeRouter);
app.use('/api/requests', allow('requests'), requests);

app.use(notFoundHandler);
app.use(errorHandler);

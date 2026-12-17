import { allow } from '../auth.js';
import { Router } from 'express';
import { catalogs, findCatalog } from '../repositories/catalog.repository.js';
import { readReport } from '../services/reports.service.js';

export const catalogRouter = Router();

for (const name of catalogs) {
  const right = { debts: 'payments' }[name] ?? name;
  catalogRouter.get('/' + name, allow(right), async (request, response) => {
    response.json({ items: await findCatalog(name, request.user.clientId) });
  });
}

catalogRouter.get('/reports/:name', allow('reports'), async (request, response) => {
  const allowed = request.user.reports;
  if (!allowed.includes('*') && !allowed.includes(request.params.name)) {
    return response.status(403).json({ error: 'Нет доступа к отчёту.' });
  }
  response.json({ items: await readReport(request.params.name, request.query, request.user.role) });
});

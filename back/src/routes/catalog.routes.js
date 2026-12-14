import { allow } from '../auth.js';
import { Router } from 'express';
import { catalogs, findCatalog } from '../repositories/catalog.repository.js';
import { readReport } from '../services/reports.service.js';

export const catalogRouter = Router();

for (const name of catalogs) {
  const right = { debts: 'payments', movements: 'stock' }[name] ?? name;
  catalogRouter.get('/' + name, allow(right), async (_request, response) => {
    response.json({ items: await findCatalog(name) });
  });
}

catalogRouter.get('/reports/:name', allow('reports'), async (request, response) => {
  response.json({ items: await readReport(request.params.name, request.query) });
});

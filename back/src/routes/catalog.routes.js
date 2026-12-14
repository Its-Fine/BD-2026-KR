import { Router } from 'express';
import { catalogs, findCatalog } from '../repositories/catalog.repository.js';
import { readReport } from '../services/reports.service.js';

export const catalogRouter = Router();

for (const name of catalogs) {
  catalogRouter.get('/' + name, async (_request, response) => {
    response.json({ items: await findCatalog(name) });
  });
}

catalogRouter.get('/reports/:name', async (request, response) => {
  response.json({ items: await readReport(request.params.name, request.query) });
});

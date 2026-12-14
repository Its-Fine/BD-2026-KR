import { createSession } from '../src/auth.js';
import { getDatabasePool } from '../src/config/database.js';

export async function staffFetch(role = 'Администратор') {
  const db = await getDatabasePool();
  const result = await db.request().input('role', role).query(`
    select top (1) p.[ID_пользователя] as id from dbo.[ПОЛЬЗОВАТЕЛЬ] p
    join dbo.[КАТЕГОРИЯ_ПОЛЬЗОВАТЕЛЯ] k on p.[FK_ID_категории] = k.[ID_категории]
    where k.[Наименование] = @role and p.[Статус_учётной_записи] = N'Активна'`);
  return sessionFetch('sto_session=' + createSession(result.recordset[0].id));
}

export function sessionFetch(cookie) {
  return (url, options = {}) => fetch(url, { ...options, headers: { ...options.headers, cookie } });
}

import { randomBytes, scrypt, timingSafeEqual } from 'node:crypto';
import { promisify } from 'node:util';
import { Router } from 'express';
import { getDatabasePool } from './config/database.js';

const derive = promisify(scrypt);
export async function passwordHash(password, salt = randomBytes(16).toString('hex')) {
  const hash = await derive(password, salt, 64, { N: 32768, r: 8, p: 3, maxmem: 64 * 1024 ** 2 });
  return ['scrypt', 32768, 8, 3, salt, hash.toString('hex')].join('$');
}

const intake = ['orders', 'clients', 'vehicles', 'works', 'stock', 'intake', 'work', 'part', 'finalize', 'close'];
const finance = ['orders', 'payments', 'pay', 'reports'];
const permissions = new Map([
  ['Администратор', [...new Set([...intake, ...finance])]],
  ['Начальник СТО', ['orders', 'clients', 'vehicles', 'works', 'stock', 'payments', 'reports']],
  ['Мастер-приёмщик', intake],
  ['Бухгалтер', finance],
  ['Автомеханик', ['orders', 'works', 'work']],
  ['Кладовщик', ['orders', 'stock', 'part']],
  ['Клиент', ['orders']],
]);

const sessions = new Map();
const ttl = 8 * 60 * 60 * 1000;
const cookie = 'sto_session';
const attributes = { httpOnly: true, sameSite: 'strict', path: '/api' };

export function createSession(id) {
  const token = randomBytes(32).toString('hex');
  sessions.set(token, { id, expires: Date.now() + ttl });
  return token;
}

function tokenOf(req) {
  return req.headers.cookie?.match(/(?:^|;\s*)sto_session=([\da-f]{64})(?:;|$)/)?.[1];
}

const failures = new Map();
setInterval(() => {
  for (const map of [sessions, failures]) {
    for (const [key, value] of map) if (value.expires <= Date.now()) map.delete(key);
  }
}, 60000).unref();

export const auth = Router();
auth.use((req, res, next) => {
  res.set('Cache-Control', 'no-store');
  if (req.method === 'POST') {
    const origin = req.get('origin');
    if ((origin && !['http://127.0.0.1:5173', 'http://localhost:5173'].includes(origin)) ||
        !req.is('application/json')) return res.status(403).json({ error: 'Запрос отклонён.' });
  }
  next();
});

auth.post('/login', async (req, res) => {
  const { login, password } = req.body ?? {};
  const deny = () => res.status(401).json({ error: 'Проверьте логин, пароль и статус учётной записи.' });
  if (typeof login !== 'string' || !login.trim() || login.length > 100 ||
      typeof password !== 'string' || password.length > 128) return deny();
  const attempt = failures.get(req.ip);
  if (attempt?.expires > Date.now() && attempt.count >= 10) {
    return res.status(429).json({ error: 'Слишком много попыток. Повторите через минуту.' });
  }
  failures.set(req.ip, { count: (attempt?.expires > Date.now() ? attempt.count : 0) + 1, expires: Date.now() + 60000 });
  const pool = await getDatabasePool();
  const { recordset: [row] } = await pool.request().input('login', login.trim()).query(`
    select [ID_пользователя] as id, [Пароль_хэш] as digest from dbo.[ПОЛЬЗОВАТЕЛЬ]
    where [Логин] = @login and [Статус_учётной_записи] = N'Активна'`);
  const salt = row?.digest.split('$')[4];
  const candidate = await passwordHash(password, salt);
  if (!salt || Buffer.byteLength(row.digest) !== Buffer.byteLength(candidate)
    || !timingSafeEqual(Buffer.from(row.digest), Buffer.from(candidate))) return deny();
  failures.delete(req.ip);
  sessions.delete(tokenOf(req));
  res.cookie(cookie, createSession(row.id), { ...attributes, maxAge: ttl }).sendStatus(204);
});

auth.post('/logout', (req, res) => {
  sessions.delete(tokenOf(req));
  res.clearCookie(cookie, attributes).sendStatus(204);
});

auth.use(async (req, res, next) => {
  const token = tokenOf(req);
  const session = sessions.get(token);
  if (session?.expires > Date.now()) {
    const pool = await getDatabasePool();
    const { recordset: [user] } = await pool.request().input('id', session.id).query(`
      select p.[ID_пользователя] as id, p.[Имя] as name, k.[Наименование] as role, c.[ID_клиента] as clientId
      from dbo.[ПОЛЬЗОВАТЕЛЬ] p
      join dbo.[КАТЕГОРИЯ_ПОЛЬЗОВАТЕЛЯ] k on p.[FK_ID_категории] = k.[ID_категории]
      left join dbo.[КЛИЕНТ] c on p.[ID_пользователя] = c.[FK_ID_пользователя]
      where p.[ID_пользователя] = @id and p.[Статус_учётной_записи] = N'Активна'`);
    if (user && permissions.has(user.role) && (user.role !== 'Клиент' || user.clientId)) {
      req.user = { ...user, rights: permissions.get(user.role) };
      return next();
    }
  }
  sessions.delete(token);
  res.status(401).json({ error: 'Войдите в систему.' });
});
auth.get('/me', (req, res) => res.json(req.user));

export function allow(permission) {
  return (req, res, next) => req.user.rights.includes(permission)
    ? next() : res.status(403).json({ error: 'Недостаточно прав для этой операции.' });
}

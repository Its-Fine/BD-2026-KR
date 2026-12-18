// Однократная локальная установка. В контейнер сайта этот файл не копируется.
import { readFile, writeFile } from 'node:fs/promises';
import { randomBytes } from 'node:crypto';
import { getDatabasePool, closeDatabasePool } from './src/config/database.js';

const file = new URL('./.env.api', import.meta.url);
try {
  const db = await getDatabasePool();
  const existing = await readFile(file, 'utf8').catch(error => {
    if (error.code !== 'ENOENT') throw error;
    return null;
  });
  const password = existing === null ? randomBytes(32).toString('hex') + 'Az7!'
    : existing.match(/^STO_API_PASSWORD=([a-f0-9]{64}Az7!)$/m)?.[1];
  if (!password) throw new Error('Bad config');
  const api = await readFile(new URL('../database/13_api.sql', import.meta.url), 'utf8');
  const script = await readFile(new URL('../database/14_bridge.sql', import.meta.url), 'utf8');
  const transaction = db.transaction();
  await transaction.begin();
  try {
    for (const batch of api.split(/^\s*go\s*$/im)) {
      if (batch.trim()) await transaction.request().batch(batch);
    }
    await transaction.request().input('password', password).input('known', existing !== null).query(script);
    if (existing === null) await writeFile(file, 'STO_API_PASSWORD=' + password + '\n', { flag: 'wx', mode: 0o600 });
    await transaction.commit();
  } catch (error) {
    await transaction.rollback().catch(() => {});
    throw error;
  }
  console.log('Учётная запись API настроена.');
} catch (error) {
  console.error('Ошибка настройки доступа API.', error.number ?? error.code ?? '');
  process.exitCode = 1;
} finally {
  await closeDatabasePool();
}

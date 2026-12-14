import { passwordHash } from './src/services/password.js';
import { getDatabasePool, closeDatabasePool } from './src/config/database.js';
import { createInterface } from 'node:readline';
import { Writable } from 'node:stream';

const pool = await getDatabasePool();
const terminal = createInterface({
  input: process.stdin, terminal: true,
  output: new Writable({ write(_chunk, _encoding, done) { done(); } }),
});
function prompt(label) {
  process.stdout.write(label);
  return new Promise(resolve => terminal.question('', value => {
    console.log();
    resolve(value);
  }));
}

try {
  const { recordset } = await pool.request().query(`
    select p.[Логин] as login, k.[Наименование] as role
    from dbo.[ПОЛЬЗОВАТЕЛЬ] p join dbo.[КАТЕГОРИЯ_ПОЛЬЗОВАТЕЛЯ] k on p.[FK_ID_категории] = k.[ID_категории]
    where p.[Пароль_хэш] = N'SEED_DISABLED' and p.[Статус_учётной_записи] = N'Активна'
    order by k.[Наименование], p.[Логин] `);
  console.table(recordset);
  if (recordset.length) {
    const index = await prompt('Введите индекс записи из таблицы (ввод скрыт) > ');
    const account = recordset.find((_, i) => String(i) === index);
    if (!account) throw new Error('Запись не выбрана.');
    console.log(account.login, account.role);
    const password = await prompt('Новый пароль (12–128 символов, ввод скрыт) > ');
    if (password.length < 12 || password.length > 128 ||
        password !== await prompt('Повторите пароль > ')) throw new Error('Проверьте длину и совпадение паролей.');
    const result = await pool.request().input('login', account.login).input('hash', await passwordHash(password))
      .query(`update dbo.[ПОЛЬЗОВАТЕЛЬ] set [Пароль_хэш] = @hash
        where [Логин] = @login and [Пароль_хэш] = N'SEED_DISABLED' and [Статус_учётной_записи] = N'Активна'`);
    console.log(result.rowsAffected[0] ? 'Готово. Теперь можно войти.' : 'Запись уже изменена.');
  }
} catch (error) {
  console.error(error.code ? 'Ошибка настройки учётной записи.' : error.message);
  process.exitCode = 1;
} finally {
  terminal.close();
  await closeDatabasePool();
}

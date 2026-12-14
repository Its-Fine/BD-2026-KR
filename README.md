# СТО · Заказ-наряд на ремонт автомобиля

## Запуск в Docker Desktop

Команды выполняются в PowerShell из корня проекта с файлом `docker-compose.yml`.
Для готовой базы нужен существующий том SQL Server и файл `.env` с переменной
`DB_PASSWORD`. Значение должно совпадать с действующим паролем SQL Server.

```powershell
docker compose up -d --build --wait
docker compose ps
Invoke-RestMethod 'http://127.0.0.1:5173/api/health/database'
```

[Открыть сайт](http://127.0.0.1:5173/) · [Регистрация клиента](http://127.0.0.1:5173/#register)

| Сервис Compose | Контейнер | Адрес в Windows |
| --- | --- | --- |
| frontend | sto-frontend | http://127.0.0.1:5173 |
| backend | sto-backend | http://127.0.0.1:3000/api/health |
| database | sto-database | `127.0.0.1,1434` в SSMS |

Vite собирает React при сборке образа. Nginx отдаёт готовые файлы и передаёт
запросы `/api/` сервису `backend:3000`. Node.js обращается к SQL Server
по имени `database` на порту 1433. Все три порта опубликованы только на
локальном компьютере. База хранится в томе `sqlserver-data`.

Для первого входа сотрудника с тестовой учётной записью задай пароль
в терминале командой `docker compose exec backend npm run setup`.
Клиенты могут зарегистрироваться через сайт. При перезапуске API нужно войти заново.

## Управление

- Остановить проект с сохранением данных — `docker compose stop`.
- Снова запустить — `docker compose up -d --wait`.
- После изменений кода пересобрать приложения — `docker compose up -d --build --wait backend frontend`.
- Просмотреть журналы — `docker compose logs --tail 50 backend frontend`.

Для разработки с автоматическим обновлением останови только приложения
командой `docker compose stop frontend backend`. Запусти локальные
[сервер](back/README.md) и [интерфейс](front/README.md) в отдельных терминалах.
Перед возвратом к Docker освободи порты 3000 и 5173, остановив оба процесса через Ctrl+C.

## Первый запуск с пустым томом

На новом компьютере создай в корне `.env` и задай `DB_PASSWORD` для SQL Server.
Запусти `docker compose up -d database`. Дождись подключения через SSMS
и выполни SQL-скрипты из [database](database) в порядке 00, 01, 02, 04, 05,
06, 07, 08, 09. Для учебных записей выполни 03 один раз на пустых основных
таблицах после 05 и 06. Затем запусти проект командой из первого раздела.
Compose не выполняет SQL-скрипты автоматически. Для готовой базы повторная
инициализация не требуется.

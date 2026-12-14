# STO backend

Node.js API for the course project «Заказ-наряд на ремонт автомобиля».

## Local start

The SQL Server container must be running from the project root:

```powershell
docker compose up -d database
```

Install dependencies and run the development server:

```powershell
cd .\back
npm install
npm run dev
```

The backend reads `DB_PASSWORD` from the project root `.env`. Other settings have local defaults and can be overridden in `back/.env`; see `.env.example`.

## Health endpoints

- `GET http://localhost:3000/api/health`
- `GET http://localhost:3000/api/health/database`

The second endpoint confirms that the API can connect to `BD-2026-KR`.

## Вход и права

Из папки `back` запусти `npm run setup` в отдельном терминале PowerShell.
Выбери индекс активной тестовой записи с ролью «Администратор» и дважды
введи свой пароль (12–128 символов). Ввод скрыт. Запомни логин из столбца
`login`. Команда заменяет только заглушку `SEED_DISABLED` выбранной записи.
Для проверки других ролей повтори команду с другим индексом.

`POST /api/login` принимает JSON с полями `login` и `password`. После входа
сервер устанавливает HttpOnly cookie. `GET /api/me` возвращает имя, роль и
разрешения. `POST /api/logout` завершает сеанс. Сессии хранятся в памяти
до 8 часов или до перезапуска сервера. Для POST нужен Content-Type application/json.
Без входа доступны проверка состояния сервера и маршруты входа и выхода.

| Категория | Доступ |
| --- | --- |
| Администратор | Все разделы и операции |
| Начальник СТО | Просмотр всех разделов и отчётов |
| Мастер-приёмщик | Регистрация клиента, приём автомобиля, работы и детали, оформление и закрытие |
| Автомеханик | Просмотр заказов и работ, добавление работ от своего имени |
| Кладовщик | Заказы, склад и добавление деталей |
| Бухгалтер | Заказы, оплаты, задолженности и отчёты |
| Клиент | Обзор и карточки только собственных заказов |

Права приложения заданы в `src/auth.js`. Роль и статус сервер получает из БД при каждом запросе.
Запросы к `/api/orders/:id/work`, `/part`, `/finalize`, `/pay`, `/close`
(POST с тем же префиксом) вызывают процедуры из `database/05_procedures.sql`.
Успешный ответ имеет статус 204.

## Заказ-наряды

Сервер слушает только `127.0.0.1`.
При локальном запуске React может обращаться к этим маршрутам через прокси Vite.

- `GET /api/orders` возвращает объект с массивом `items` и параметрами `limit`, `offset`.
  Сначала идут новые заказы по дате оформления. При одинаковой дате первым идёт
  заказ с большим ID. По умолчанию сервер выдаёт 10 записей.
- `GET /api/orders?limit=5&offset=0` возвращает первые пять записей. Для следующей
  страницы укажи `offset=5`. За пределами журнала массив `items` пуст.
- `GET /api/orders/:id` возвращает заказ, массивы работ `works` и запчастей
  `parts`, а также объект `payment`. Если записи об оплате нет, `payment` равен
  `null`. Статус заказа и статус оплаты учитываются отдельно.

Даты заказа передаются в формате `YYYY-MM-DD`. Суммы, скидки и надбавки
берутся из представлений SQL Server. Сервер не пересчитывает стоимость.
Параметр `limit` принимает целые числа от 1 до 100, `offset` от 0 до 2147483647,
`id` от 1 до 2147483647. Ошибка параметра возвращает HTTP 400, отсутствие заказа — 404.

### Проверка из PowerShell

```powershell
# Введи логин и пароль администратора в локальном окне PowerShell
$credential = Get-Credential
$body = @{login=$credential.UserName; password=$credential.GetNetworkCredential().Password} | ConvertTo-Json
Invoke-RestMethod 'http://127.0.0.1:3000/api/login' -Method Post -ContentType 'application/json; charset=utf-8' -Body $body -SessionVariable sto
Remove-Variable body, credential
$orders = Invoke-RestMethod -WebSession $sto 'http://127.0.0.1:3000/api/orders?limit=5'
$orders.items | Format-Table id, createdDate, make, model, status, totalWithVat
if ($orders.items.Count -gt 0) {
    $orderId = $orders.items[0].id
    Invoke-RestMethod -WebSession $sto "http://127.0.0.1:3000/api/orders/$orderId" | ConvertTo-Json -Depth 5
}
```

## Регистрация и приём автомобиля

Интерфейс предназначен для локального учебного запуска. Не открывай доступ к серверу из внешней сети.

- `GET /api/intake/options` возвращает справочники для форм и связь автомобилей с владельцами.
- `POST /api/clients` регистрирует физлицо или организацию. Пользователь и клиент
  сохраняются в одной транзакции. Категорию «Клиент» задаёт сервер. В поле
  пароля хранится хэш scrypt с параметрами и индивидуальной солью.
- `POST /api/vehicles` добавляет автомобиль с привязкой к клиенту.
- `POST /api/orders` вызывает `dbo.[P_СОЗДАТЬ_ЗАКАЗ_НАРЯД]`. Проверку пробега,
  установку статуса и обновление сведений об автомобиле выполняет SQL Server.

Формы отправляют JSON. Успех возвращает HTTP 201 с полем `id` (для машины это госномер).
При ошибке данных сервер возвращает 400, при дублировании записи — 409.

Полную проверку записи можно запустить из папки `back` с правами на создание
и удаление временной базы. Тест создаёт отдельную базу со случайным именем
из SQL-скриптов проекта и удаляет её после проверки.

```powershell
$env:TEST_INTAKE = '1'
try { npm test } finally { Remove-Item Env:TEST_INTAKE }
```

## Справочники, склад и оплаты

Все маршруты ниже работают на чтение и возвращают объект с массивом `items`.
Пустой массив означает, что записей нет. Названия полей на русском языке
используются в заголовках таблиц React.

| Маршрут GET | Данные |
| --- | --- |
| `/api/clients` | Клиенты и их телефоны |
| `/api/vehicles` | Автомобили, владельцы и последний пробег |
| `/api/works` | Работы и действующие цены нормо-часа |
| `/api/stock` | Остатки запчастей с актуальной ценой |
| `/api/movements` | Движения склада с номерами заказов |
| `/api/payments` | Платежи |
| `/api/debts` | Задолженность |

## Отчёты

Для `GET /api/reports/:name` сервер выбирает процедуру из списка в
`src/services/reports.service.js` и передаёт типизированные параметры через
`mssql`. Расчёты выполняют процедуры из `database/08_analytics.sql`.

| Значения `:name` | Параметры |
| --- | --- |
| `revenue` (выручка), `deadlines` (сроки ремонта) | `?year=2026`, год от 1000 до 9998 |
| `mechanics` (механики), `brands` (марки), `repeat` (повторные обращения), `reasons` (причины обращений) | `?from=2026-01-01&to=2026-12-31`, обе даты включительно |
| `popular` (топ работ) | `?sort=Частота` или `?sort=Выручка` (по умолчанию) |
| `overdue` (просрочка), `shortage` (дефицит запчастей), `inactive` (неактивные клиенты) | Без параметров |

Неизвестный отчёт возвращает HTTP 404. Ошибка в параметрах отчёта возвращает HTTP 400.

```powershell
# Используй сессию из примера выше
$report = Invoke-RestMethod -WebSession $sto 'http://127.0.0.1:3000/api/reports/revenue?year=2026'
$report.items | Format-Table
```

Для обычных интеграционных тестов выполни `npm test` из папки `back` при запущенной
базе с представлениями из `database/04_views.sql` и процедурами из
`database/08_analytics.sql`. Тесты запускают временные серверы на свободных
портах и только читают данные.

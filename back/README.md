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

## Заказ-наряды

Сервер слушает только `127.0.0.1`. Авторизации пока нет.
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
$orders = Invoke-RestMethod 'http://127.0.0.1:3000/api/orders?limit=5'
$orders.items | Format-Table id, createdDate, make, model, status, totalWithVat
if ($orders.items.Count -gt 0) {
    $orderId = $orders.items[0].id
    Invoke-RestMethod "http://127.0.0.1:3000/api/orders/$orderId" | ConvertTo-Json -Depth 5
}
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
$report = Invoke-RestMethod 'http://127.0.0.1:3000/api/reports/revenue?year=2026'
$report.items | Format-Table
```

Для интеграционных тестов выполни `npm test` из папки `back` при запущенной
базе с представлениями из `database/04_views.sql` и процедурами из
`database/08_analytics.sql`. Тесты запускают временные серверы на свободных
портах и только читают данные.

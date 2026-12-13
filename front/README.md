# Интерфейс системы СТО

Клиентская часть курсового проекта «Заказ-наряд на ремонт автомобиля».
Интерфейс создан на React и запускается через Vite.

## Запуск

Сначала должны быть запущены SQL Server и backend. Затем из папки `front`:

```powershell
npm install
npm run dev
```

Интерфейс будет доступен по адресу <http://localhost:5173>.

Во время разработки запросы `/api` перенаправляются на backend
`http://localhost:3000` через настройки в `vite.config.js`.

## Проверка

```powershell
npm run lint
npm run build
```

## Оформление

Шрифты Oswald и Montserrat подключены локально через Fontsource.
Фотографии разделов взяты с Unsplash и сохранены в `src/assets`.

- [repair.webp](https://unsplash.com/photos/a-man-working-on-a-vehicle-with-a-wrench-HYCy1IHYUo0)
- [car.webp](https://unsplash.com/photos/black-porsche-911-parked-in-garage-wTTDIVnYzkE)
- [parts.webp](https://unsplash.com/photos/closeup-photo-of-vehicle-engine-OwBRQ0bykX8)

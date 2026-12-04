set ansi_nulls on;
set quoted_identifier on;
set ansi_padding on;
set ansi_warnings on;
set arithabort on;
set concat_null_yields_null on;
set numeric_roundabort off;
go

use [BD-2026-KR];
go

-- Поиск клиентов и сотрудников по ФИО
create nonclustered index [IX_ПОЛЬЗОВАТЕЛЬ_ФИО]
on dbo.[ПОЛЬЗОВАТЕЛЬ] ([Фамилия], [Имя]);
go

-- Список сотрудников по категории
create nonclustered index [IX_ПОЛЬЗОВАТЕЛЬ_КАТЕГОРИЯ]
on dbo.[ПОЛЬЗОВАТЕЛЬ] ([FK_ID_категории], [Фамилия]);
go

-- Автомобили клиента
create nonclustered index [IX_ТС_КЛИЕНТ]
on dbo.[ТРАНСПОРТНОЕ_СРЕДСТВО] ([FK_ID_клиента]);
go

-- Поиск автомобилей по модели
create nonclustered index [IX_ТС_МОДЕЛЬ]
on dbo.[ТРАНСПОРТНОЕ_СРЕДСТВО] ([FK_ID_модели]);
go

-- История заказов клиента
create nonclustered index [IX_ЗАКАЗ_КЛИЕНТ_ДАТА]
on dbo.[ЗАКАЗ_НАРЯД] ([FK_ID_клиента], [Дата_оформления] desc);
go

-- История обслуживания автомобиля
create nonclustered index [IX_ЗАКАЗ_ТС_ДАТА]
on dbo.[ЗАКАЗ_НАРЯД] ([FK_Гос_номер], [Дата_оформления] desc);
go

-- Отчеты по организации за период
create nonclustered index [IX_ЗАКАЗ_ОРГАНИЗАЦИЯ_ДАТА]
on dbo.[ЗАКАЗ_НАРЯД] ([FK_ID_организации], [Дата_оформления] desc);
go

-- Заказы мастера-приемщика
create nonclustered index [IX_ЗАКАЗ_ПРИЕМЩИК_ДАТА]
on dbo.[ЗАКАЗ_НАРЯД] ([FK_ID_пользователя_принимающего], [Дата_оформления] desc);
go

-- Работы заказа и расчет суммы
create nonclustered index [IX_РАБОТЫ_ЗАКАЗ]
on dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ] ([FK_ID_заказ_наряда])
include ([Итоговая_сумма_без_НДС]);
go

-- Работы конкретного исполнителя
create nonclustered index [IX_РАБОТЫ_ИСПОЛНИТЕЛЬ]
on dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ] ([FK_ID_пользователя_исполнителя]);
go

-- Запчасти заказа, расчет суммы и проверка выдачи
create nonclustered index [IX_ЗАПЧАСТИ_ЗАКАЗ_АРТИКУЛ]
on dbo.[ЗАПЧАСТЬ_В_ЗАКАЗ_НАРЯДЕ] ([FK_ID_заказ_наряда], [FK_Артикул])
include ([Количество], [Источник_детали], [Сумма_без_НДС]);
go

-- История и агрегирование движений по артикулу
create nonclustered index [IX_СКЛАД_АРТИКУЛ_ДАТА]
on dbo.[ДВИЖЕНИЕ_СКЛАДА] ([FK_Артикул], [Дата_время] desc)
include ([Количество], [Тип_движения]);
go

-- Проверка выдач по заказу
create nonclustered index [IX_СКЛАД_ЗАКАЗ_АРТИКУЛ]
on dbo.[ДВИЖЕНИЕ_СКЛАДА] ([FK_ID_заказ_наряда], [FK_Артикул])
include ([Количество], [Тип_движения]);
go

-- Отчет по проведенным платежам
create nonclustered index [IX_ОПЛАТА_ДАТА]
on dbo.[ОПЛАТА] ([Дата_оплаты])
include ([Сумма])
where [Статус_оплаты] = N'Оплачено';
go
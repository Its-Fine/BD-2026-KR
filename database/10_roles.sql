use [BD-2026-KR];
go

-- Для существующей базы обновить также процедуры из 05_procedures.sql.
set xact_abort on;
begin transaction;

update dbo.[КАТЕГОРИЯ_ПОЛЬЗОВАТЕЛЯ]
set [Наименование] = case [Наименование]
    when N'Администратор' then N'Администратор системы'
    when N'Мастер-приёмщик' then N'Приёмщик заказов'
    when N'Автомеханик' then N'Механик'
    when N'Клиент' then N'Заказчик'
end
where [Наименование] in (N'Администратор', N'Мастер-приёмщик', N'Автомеханик', N'Клиент');

-- Факт выполнения хранится отдельно от строк с зафиксированной стоимостью.
if object_id(N'dbo.[ВЫПОЛНЕНИЕ_РАБОТЫ]', N'U') is null
    create table dbo.[ВЫПОЛНЕНИЕ_РАБОТЫ] (
        [FK_ID_строки] int primary key references dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ] ([ID_строки]),
        [Фактические_часы] decimal(8,2) not null check ([Фактические_часы] > 0),
        [Выполнено] datetime2(0) not null default sysdatetime()
    );
commit transaction;
go

create or alter procedure dbo.[P_ОТМЕТИТЬ_ВЫПОЛНЕНИЕ]
    @Заказ int, @Строка int, @Исполнитель int, @Часы decimal(8,2)
as
begin
    set nocount on;
    set xact_abort on;
    begin transaction;
    if not exists (
        select 1 from dbo.[ЗАКАЗ_НАРЯД] z with (updlock, holdlock)
        join dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ] r on r.[FK_ID_заказ_наряда] = z.[ID_заказ_наряда]
        where z.[ID_заказ_наряда] = @Заказ and z.[Статус] in (N'Открыт', N'В работе')
            and r.[ID_строки] = @Строка and r.[FK_ID_пользователя_исполнителя] = @Исполнитель
    ) throw 53002, N'Строка недоступна для изменения.', 1;

    update dbo.[ВЫПОЛНЕНИЕ_РАБОТЫ]
    set [Фактические_часы] = @Часы
    where [FK_ID_строки] = @Строка;
    if @@rowcount = 0
        insert dbo.[ВЫПОЛНЕНИЕ_РАБОТЫ] ([FK_ID_строки], [Фактические_часы])
        values (@Строка, @Часы);
    commit transaction;
end;
go

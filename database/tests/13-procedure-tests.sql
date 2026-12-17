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

set nocount on;

-- Проверка отсутствия открытых транзакций
if @@trancount <> 0
begin
    ;throw 59999, N'Завершите открытую транзакцию.', 1;
end;

declare @Tests table (
    id INT identity,
    name NVARCHAR(250),
    cmd NVARCHAR(MAX),
    expected INT
);
declare @Results table (
    id INT,
    [Проверка] NVARCHAR(250),
    [Результат] NVARCHAR(30),
    [Код] INT,
    [Описание] NVARCHAR(4000)
);

-- ========================================
-- 1. ПРОЦЕДУРЫ И ПРЕДСТАВЛЕНИЯ
-- ========================================

insert @Tests (name, cmd, expected)
values
-- Тест 1
(
    N'Неверная оплата через процедуру',
    N'
    declare @id INT, @sum DECIMAL(12, 2), @method INT;
    select top (1) @id = z.[ID_заказ_наряда], @sum = z.[Общая_сумма_с_НДС], @method = z.[FK_ID_способа_оплаты]
    from dbo.[ЗАКАЗ_НАРЯД] z
    where z.[Статус] in (N''В работе'', N''Закрыт'')
        and z.[Общая_сумма_с_НДС] > 0
        and not exists (select 1 from dbo.[ОПЛАТА] o where o.[FK_ID_заказ_наряда] = z.[ID_заказ_наряда]);
    if @id is null
        throw 59998, N''Нет неоплаченного оформленного заказа'',1;
    set @sum = @sum + 1;
    exec dbo.[P_ОПЛАТИТЬ_ЗАКАЗ] @id, @sum;
    ',
    50024
),

-- Тест 2
(
    N'Корректная оплата через процедуру',
    N'
    declare @id INT, @sum DECIMAL(12, 2), @method INT;
    select top (1) @id = z.[ID_заказ_наряда], @sum = z.[Общая_сумма_с_НДС], @method = z.[FK_ID_способа_оплаты]
    from dbo.[ЗАКАЗ_НАРЯД] z
    where z.[Статус] in (N''В работе'', N''Закрыт'')
        and z.[Общая_сумма_с_НДС] > 0
        and not exists (select 1 from dbo.[ОПЛАТА] o where o.[FK_ID_заказ_наряда] = z.[ID_заказ_наряда]);
    if @id is null
        throw 59998, N''Нет неоплаченного оформленного заказа'',1;
    exec dbo.[P_ОПЛАТИТЬ_ЗАКАЗ] @id, @sum;
    if not exists (select 1 from dbo.[ОПЛАТА] where [FK_ID_заказ_наряда] = @id and [Сумма] = @sum and [Статус_оплаты] = N''Оплачено'')
        throw 59997, N''Оплата не сохранена'',1;
    ',
    0
),

-- Тест 3
(
    N'Поступление на склад',
    N'
    declare @a INT, @u INT, @qty INT, @cnt INT;
    select top (1) @a = [FK_Артикул],@qty = [Количество_в_наличии]
    from dbo.[ОСТАТОК_НА_СКЛАДЕ] where [Количество_в_наличии] between 0 and 1000000;
    select top (1) @u = [ID_пользователя]
    from dbo.[ПОЛЬЗОВАТЕЛЬ] where [Статус_учётной_записи] = N''Активна'';
    if @a is null or @u is null
        throw 59998, N''Нет складских данных'',1;
    select @cnt = count(*)
    from dbo.[ДВИЖЕНИЕ_СКЛАДА] where [FK_Артикул] = @a;
    exec dbo.[P_ПОСТУПЛЕНИЕ_НА_СКЛАД] @a, 2, @u;
    if not exists (select 1 from dbo.[ОСТАТОК_НА_СКЛАДЕ] where [FK_Артикул] = @a and [Количество_в_наличии] = @qty + 2)
        or (select count(*) from dbo.[ДВИЖЕНИЕ_СКЛАДА] where [FK_Артикул] = @a) <> @cnt + 1
        throw 59997, N''Некорректный остаток или движение'',1;
    ',
    0
),

-- Тест 4
(
    N'Запрет расхода сверх остатка',
    N'
    declare @a INT, @u INT, @qty INT, @cnt INT;
    select top (1) @a = [FK_Артикул],@qty = [Количество_в_наличии]
    from dbo.[ОСТАТОК_НА_СКЛАДЕ] where [Количество_в_наличии] between 0 and 1000000;
    select top (1) @u = [ID_пользователя]
    from dbo.[ПОЛЬЗОВАТЕЛЬ] where [Статус_учётной_записи] = N''Активна'';
    if @a is null or @u is null
        throw 59998, N''Нет складских данных'',1;
    select @cnt = count(*)
    from dbo.[ДВИЖЕНИЕ_СКЛАДА] where [FK_Артикул] = @a;
    set @qty = @qty + 1;
    exec dbo.[P_КОРРЕКТИРОВКА_СКЛАДА] @a, @qty, @u, 1;
    ',
    50017
),

-- Тест 5
(
    N'Закрытие заказа',
    N'
    declare @id INT;
    select top (1) @id = [ID_заказ_наряда]
    from dbo.[ЗАКАЗ_НАРЯД] where [Статус] = N''В работе'';
    if @id is null
        throw 59998, N''Нет заказа в работе'',1;
    insert dbo.[ВЫПОЛНЕНИЕ_РАБОТЫ] ([FK_ID_строки], [Фактические_часы])
    select [ID_строки], [Количество_нормо_часов] from dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ] r
    where [FK_ID_заказ_наряда] = @id and not exists
        (select 1 from dbo.[ВЫПОЛНЕНИЕ_РАБОТЫ] f where f.[FK_ID_строки] = r.[ID_строки]);
    exec dbo.[P_ЗАВЕРШИТЬ_РАБОТЫ] @id;
    declare @Итого decimal(12,2) = (select [Общая_сумма_с_НДС] from dbo.[ЗАКАЗ_НАРЯД] where [ID_заказ_наряда] = @id);
    if not exists (select 1 from dbo.[ОПЛАТА] where [FK_ID_заказ_наряда] = @id and [Статус_оплаты] = N''Оплачено'')
        exec dbo.[P_ОПЛАТИТЬ_ЗАКАЗ] @id, @Итого;
    exec dbo.[P_ЗАКРЫТЬ_ЗАКАЗ] @id;
    if not exists (select 1 from dbo.[ЗАКАЗ_НАРЯД] where [ID_заказ_наряда] = @id and [Статус] = N''Закрыт'' and [Дата_закрытия] = cast(getdate() as DATE))
        throw 59997, N''Заказ не закрыт'',1;
    ',
    0
),

-- Тест 6
(
    N'Запрет добавления работы в оформленный заказ',
    N'
    declare @id INT;
    select top (1) @id = [ID_заказ_наряда]
    from dbo.[ЗАКАЗ_НАРЯД] where [Статус] = N''В работе'';
    if @id is null
        throw 59998, N''Нет заказа в работе'',1;
    exec dbo.[P_ДОБАВИТЬ_РАБОТУ] @id, 1, 1, 1;
    ',
    50007
),

-- Тест 7
(
    N'Доступность V_КЛИЕНТЫ',
    N'
    declare @n BIGINT;
    select @n = count_big(*)
    from dbo.[V_КЛИЕНТЫ];
    ',
    0
),

-- Тест 8
(
    N'Доступность V_ТРАНСПОРТНЫЕ_СРЕДСТВА',
    N'
    declare @n BIGINT;
    select @n = count_big(*)
    from dbo.[V_ТРАНСПОРТНЫЕ_СРЕДСТВА];
    ',
    0
),

-- Тест 9
(
    N'Доступность V_ЗАКАЗ_НАРЯДЫ',
    N'
    declare @n BIGINT;
    select @n = count_big(*)
    from dbo.[V_ЗАКАЗ_НАРЯДЫ];
    ',
    0
),

-- Тест 10
(
    N'Доступность V_РАБОТЫ_В_ЗАКАЗАХ',
    N'
    declare @n BIGINT;
    select @n = count_big(*)
    from dbo.[V_РАБОТЫ_В_ЗАКАЗАХ];
    ',
    0
),

-- Тест 11
(
    N'Доступность V_ЗАПЧАСТИ_В_ЗАКАЗАХ',
    N'
    declare @n BIGINT;
    select @n = count_big(*)
    from dbo.[V_ЗАПЧАСТИ_В_ЗАКАЗАХ];
    ',
    0
),

-- Тест 12
(
    N'Доступность V_АКТУАЛЬНЫЕ_ЦЕНЫ_РАБОТ',
    N'
    declare @n BIGINT;
    select @n = count_big(*)
    from dbo.[V_АКТУАЛЬНЫЕ_ЦЕНЫ_РАБОТ];
    ',
    0
),

-- Тест 13
(
    N'Доступность V_АКТУАЛЬНЫЕ_ЦЕНЫ_ЗАПЧАСТЕЙ',
    N'
    declare @n BIGINT;
    select @n = count_big(*)
    from dbo.[V_АКТУАЛЬНЫЕ_ЦЕНЫ_ЗАПЧАСТЕЙ];
    ',
    0
),

-- Тест 14
(
    N'Доступность V_СКЛАД',
    N'
    declare @n BIGINT;
    select @n = count_big(*)
    from dbo.[V_СКЛАД];
    ',
    0
),

-- Тест 15
(
    N'Доступность V_ОПЛАТЫ',
    N'
    declare @n BIGINT;
    select @n = count_big(*)
    from dbo.[V_ОПЛАТЫ];
    ',
    0
),

-- Тест 16
(
    N'Доступность V_ЗАДОЛЖЕННОСТЬ',
    N'
    declare @n BIGINT;
    select @n = count_big(*)
    from dbo.[V_ЗАДОЛЖЕННОСТЬ];
    ',
    0
),

-- Тест 17
(
    N'Доступность V_ПОЛЬЗОВАТЕЛИ',
    N'
    declare @n BIGINT;
    select @n = count_big(*)
    from dbo.[V_ПОЛЬЗОВАТЕЛИ];
    ',
    0
),

-- Тест 18
(
    N'Доступность V_ДВИЖЕНИЕ_СКЛАДА',
    N'
    declare @n BIGINT;
    select @n = count_big(*)
    from dbo.[V_ДВИЖЕНИЕ_СКЛАДА];
    ',
    0
),

-- Тест 19
(
    N'Доступность V_ВЫРУЧКА_ПО_МЕСЯЦАМ',
    N'
    declare @n BIGINT;
    select @n = count_big(*)
    from dbo.[V_ВЫРУЧКА_ПО_МЕСЯЦАМ];
    ',
    0
);

-- ========================================
-- 2. ВЫПОЛНЕНИЕ ТЕСТОВ
-- ========================================

declare @i INT = 1, @n INT, @name NVARCHAR(250), @cmd NVARCHAR(MAX),
    @expected INT, @err INT, @msg NVARCHAR(4000), @status NVARCHAR(30);
select @n = count(*)
from @Tests;

while @i <= @n
begin
    select
        @name = name,
        @cmd = cmd,
        @expected = expected
    from @Tests
    where id = @i;

    select @err = null, @msg = null, @status = null;
    begin try
        begin transaction;
        exec sys.sp_executesql @cmd;
        if @@trancount > 0
            rollback transaction;
        set @status = case
            when @expected = 0 then N'Пройдено'
            else N'Не пройдено'
        end;
        set @msg = case when @expected = 0 then N'Условия подтверждены' else N'Ожидаемая ошибка не возникла' end;
    end try

    begin catch
        select @err = error_number(), @msg = error_message();
        if @@trancount > 0
            rollback transaction;
        set @status = case
            when @err = 59998 then N'Пропущено'
            when @err = @expected then N'Пройдено'
            else N'Не пройдено'
        end;
    end catch;

    insert @Results values (@i, @name, @status, @err, @msg);
    set @i += 1;
end;

-- Итоговые результаты
select * from @Results order by id;
select count(*) as [Всего],
    sum(case when [Результат] = N'Пройдено' then 1 else 0 end) as [Пройдено],
    sum(case when [Результат] = N'Не пройдено' then 1 else 0 end) as [Не пройдено],
    sum(case when [Результат] = N'Пропущено' then 1 else 0 end) as [Пропущено]
from @Results;

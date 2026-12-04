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
set xact_abort off;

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
-- 1. ФУНКЦИОНАЛЬНЫЕ ТЕСТЫ
-- ========================================

insert @Tests (name, cmd, expected)
values
-- Тест 1
(
    N'Запрет отрицательного остатка',
    N'
    update top (1) dbo.[ОСТАТОК_НА_СКЛАДЕ]
    set [Количество_в_наличии] = -1;
    if @@rowcount = 0
        throw 59998, N''Нет подходящих данных'', 1;
    ',
    547
),

-- Тест 2
(
    N'Запрет отрицательного количества запчастей',
    N'
    update top (1) dbo.[ЗАПЧАСТЬ_В_ЗАКАЗ_НАРЯДЕ]
    set [Количество] = -1;
    if @@rowcount = 0
        throw 59998, N''Нет подходящих данных'', 1;
    ',
    547
),

-- Тест 3
(
    N'Запрет нулевого количества запчастей',
    N'
    update top (1) dbo.[ЗАПЧАСТЬ_В_ЗАКАЗ_НАРЯДЕ]
    set [Количество] = 0;
    if @@rowcount = 0
        throw 59998, N''Нет подходящих данных'', 1;
    ',
    547
),

-- Тест 4
(
    N'Запрет отрицательных нормо-часов',
    N'
    update top (1) dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ]
    set [Количество_нормо_часов] = -1;
    if @@rowcount = 0
        throw 59998, N''Нет подходящих данных'', 1;
    ',
    547
),

-- Тест 5
(
    N'Запрет отрицательной цены работы',
    N'
    update top (1) dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ]
    set [Цена_нормо_часа_на_момент_оформления] = -1;
    if @@rowcount = 0
        throw 59998, N''Нет подходящих данных'', 1;
    ',
    547
),

-- Тест 6
(
    N'Запрет отрицательной цены запчасти',
    N'
    update top (1) dbo.[ЗАПЧАСТЬ_В_ЗАКАЗ_НАРЯДЕ]
    set [Цена_за_единицу_на_момент_оформления] = -1;
    if @@rowcount = 0
        throw 59998, N''Нет подходящих данных'', 1;
    ',
    547
),

-- Тест 7
(
    N'Запрет скидки на работы больше 100%',
    N'
    update top (1) dbo.[АКЦИЯ_НА_РАБОТЫ]
    set [Процент_скидки] = 101;
    if @@rowcount = 0
        throw 59998, N''Нет подходящих данных'', 1;
    ',
    547
),

-- Тест 8
(
    N'Запрет отрицательной скидки на работы',
    N'
    update top (1) dbo.[АКЦИЯ_НА_РАБОТЫ]
    set [Процент_скидки] = -1;
    if @@rowcount = 0
        throw 59998, N''Нет подходящих данных'', 1;
    ',
    547
),

-- Тест 9
(
    N'Запрет скидки на запчасти больше 100%',
    N'
    update top (1) dbo.[АКЦИЯ_НА_ЗАПЧАСТИ]
    set [Процент_скидки] = 101;
    if @@rowcount = 0
        throw 59998, N''Нет подходящих данных'', 1;
    ',
    547
),

-- Тест 10
(
    N'Запрет отрицательной надбавки',
    N'
    update top (1) dbo.[НАДБАВКА]
    set [Процент_надбавки] = -1;
    if @@rowcount = 0
        throw 59998, N''Нет подходящих данных'', 1;
    ',
    547
),

-- Тест 11
(
    N'Запрет отрицательного пробега',
    N'
    update top (1) dbo.[ТРАНСПОРТНОЕ_СРЕДСТВО]
    set [Пробег_последний] = -1;
    if @@rowcount = 0
        throw 59998, N''Нет подходящих данных'', 1;
    ',
    547
),

-- Тест 12
(
    N'Запрет некорректного года выпуска',
    N'
    update top (1) dbo.[ТРАНСПОРТНОЕ_СРЕДСТВО]
    set [Год_выпуска] = 1800;
    if @@rowcount = 0
        throw 59998, N''Нет подходящих данных'', 1;
    ',
    547
),

-- Тест 13
(
    N'Запрет некорректного периода акции',
    N'
    update top (1) dbo.[АКЦИЯ_НА_РАБОТЫ]
    set [Дата_окончания] = dateadd(day, -1, [Дата_начала]);
    if @@rowcount = 0
        throw 59998, N''Нет подходящих данных'', 1;
    ',
    547
),

-- Тест 14
(
    N'Запрет закрытия до оформления наряда',
    N'
    update top (1) dbo.[ЗАКАЗ_НАРЯД]
    set [Дата_закрытия] = dateadd(day, -1, [Дата_оформления]);
    if @@rowcount = 0
        throw 59998, N''Нет подходящих данных'', 1;
    ',
    547
),

-- Тест 15
(
    N'Запрет срока оплаты до оформления',
    N'
    update top (1) dbo.[ЗАКАЗ_НАРЯД]
    set [Срок_оплаты] = dateadd(day, -1, [Дата_оформления]);
    if @@rowcount = 0
        throw 59998, N''Нет подходящих данных'', 1;
    ',
    547
),

-- Тест 16
(
    N'Нулевая проведённая оплата',
    N'
    declare @id INT, @sum DECIMAL(12, 2), @method INT;
    select top (1) @id = z.[ID_заказ_наряда], @sum = z.[Общая_сумма_с_НДС], @method = z.[FK_ID_способа_оплаты]
    from dbo.[ЗАКАЗ_НАРЯД] z
    where z.[Статус] in (N''В работе'', N''Закрыт'')
        and z.[Общая_сумма_с_НДС] > 0
        and not exists (
        select 1
        from dbo.[ОПЛАТА] o
        where o.[FK_ID_заказ_наряда] = z.[ID_заказ_наряда]);
    if @id is null
        throw 59998, N''Нет неоплаченного оформленного заказа'', 1;
    insert dbo.[ОПЛАТА] ([FK_ID_заказ_наряда], [FK_ID_способа_оплаты], [Дата_оплаты], [Сумма], [Статус_оплаты])
    values (@id, @method, sysdatetime(), 0, N''Оплачено'');
    ',
    51014
),

-- Тест 17
(
    N'Запрет отрицательной оплаты',
    N'
    update top (1) dbo.[ОПЛАТА]
    set [Сумма] = -1;
    if @@rowcount = 0
        throw 59998, N''Нет подходящих данных'', 1;
    ',
    547
),

-- Тест 18
(
    N'Обязательное наименование марки ТС',
    N'
    update top (1) dbo.[МАРКА_ТС]
    set [Наименование] = null;
    if @@rowcount = 0
        throw 59998, N''Нет подходящих данных'', 1;
    ',
    515
),

-- Тест 19
(
    N'Запрет ссылки на несуществующего клиента',
    N'
    if exists (
        select 1
        from dbo.[КЛИЕНТ]
        where [ID_клиента] = -1)
        throw 59998, N''Тестовый ID существует'', 1;
    update top (1) dbo.[ЗАКАЗ_НАРЯД]
    set [FK_ID_клиента] = -1;
    if @@rowcount = 0
        throw 59998, N''Нет данных'', 1;
    ',
    547
),

-- Тест 20
(
    N'Запрет ссылки на несуществующую модель ТС',
    N'
    if exists (
        select 1
        from dbo.[МОДЕЛЬ_ТС]
        where [ID_модели] = -1)
        throw 59998, N''Тестовый ID существует'', 1;
    update top (1) dbo.[ТРАНСПОРТНОЕ_СРЕДСТВО]
    set [FK_ID_модели] = -1;
    if @@rowcount = 0
        throw 59998, N''Нет данных'', 1;
    ',
    547
),

-- Тест 21
(
    N'Одна запись остатка на запчасть',
    N'
    if (
        select count(*)
        from dbo.[ОСТАТОК_НА_СКЛАДЕ]) < 2
        throw 59998, N''Нужно минимум две записи'', 1;
    update dbo.[ОСТАТОК_НА_СКЛАДЕ]
    set [FK_Артикул] = (
        select top (1) [FK_Артикул]
        from dbo.[ОСТАТОК_НА_СКЛАДЕ]
        order by [ID_остатка])
    where [ID_остатка] = (
        select max([ID_остатка])
        from dbo.[ОСТАТОК_НА_СКЛАДЕ]);
    ',
    2627
),

-- Тест 22
(
    N'Одна оплата на заказ-наряд',
    N'
    if (
        select count(*)
        from dbo.[ОПЛАТА]) < 2
        throw 59998, N''Нужно минимум две записи'', 1;
    update dbo.[ОПЛАТА]
    set [FK_ID_заказ_наряда] = (
        select top (1) [FK_ID_заказ_наряда]
        from dbo.[ОПЛАТА]
        order by [ID_оплаты])
    where [ID_оплаты] = (
        select max([ID_оплаты])
        from dbo.[ОПЛАТА]);
    ',
    2627
),

-- Тест 23
(
    N'Неверная сумма новой оплаты',
    N'
    declare @id INT, @sum DECIMAL(12, 2), @method INT;
    select top (1) @id = z.[ID_заказ_наряда], @sum = z.[Общая_сумма_с_НДС], @method = z.[FK_ID_способа_оплаты]
    from dbo.[ЗАКАЗ_НАРЯД] z
    where z.[Статус] in (N''В работе'', N''Закрыт'')
        and z.[Общая_сумма_с_НДС] > 0
        and not exists (
        select 1
        from dbo.[ОПЛАТА] o
        where o.[FK_ID_заказ_наряда] = z.[ID_заказ_наряда]);
    if @id is null
        throw 59998, N''Нет неоплаченного оформленного заказа'', 1;
    insert dbo.[ОПЛАТА] ([FK_ID_заказ_наряда], [FK_ID_способа_оплаты], [Дата_оплаты], [Сумма], [Статус_оплаты])
    values (@id, @method, sysdatetime(), @sum+1, N''Оплачено'');
    ',
    51014
),

-- Тест 24
(
    N'Запрет неправильной итоговой суммы наряда',
    N'
    update top (1) dbo.[ЗАКАЗ_НАРЯД]
    set [Общая_сумма_с_НДС] = [Сумма_без_НДС]+[НДС]+1
    where [Дата_закрытия] is not null
        and [Сумма_без_НДС] is not null
        and [НДС] is not null;
    if @@rowcount = 0
        throw 59998, N''Нет подходящих данных'', 1;
    ',
    547
),

-- Тест 25
(
    N'Пересечение: ЦЕНА_РАБОТЫ_ИСТОРИЯ',
    N'
    declare @a INT, @d DATE;
    select top (1) @a = h.[FK_Артикул_работы], @d = dateadd(day, 1, h.[Дата_начала_действия])
    from dbo.[ЦЕНА_РАБОТЫ_ИСТОРИЯ] h
    where (h.[Дата_окончания_действия] is null
            or h.[Дата_окончания_действия] > h.[Дата_начала_действия])
        and not exists (
        select 1
        from dbo.[ЦЕНА_РАБОТЫ_ИСТОРИЯ] x
        where x.[FK_Артикул_работы] = h.[FK_Артикул_работы]
            and x.[Дата_начала_действия] = dateadd(day, 1, h.[Дата_начала_действия]));
    if @a is null
        throw 59998, N''Нет подходящего периода'', 1;
    insert dbo.[ЦЕНА_РАБОТЫ_ИСТОРИЯ] ([FK_Артикул_работы], [Цена_нормо_часа_без_НДС], [Дата_начала_действия], [Дата_окончания_действия])
    values (@a, 100, @d, @d);
    ',
    51001
),

-- Тест 26
(
    N'Пересечение: ЦЕНА_ЗАПЧАСТИ_ИСТОРИЯ',
    N'
    declare @a INT, @d DATE;
    select top (1) @a = h.[FK_Артикул_запчасти], @d = dateadd(day, 1, h.[Дата_начала_действия])
    from dbo.[ЦЕНА_ЗАПЧАСТИ_ИСТОРИЯ] h
    where (h.[Дата_окончания_действия] is null
            or h.[Дата_окончания_действия] > h.[Дата_начала_действия])
        and not exists (
        select 1
        from dbo.[ЦЕНА_ЗАПЧАСТИ_ИСТОРИЯ] x
        where x.[FK_Артикул_запчасти] = h.[FK_Артикул_запчасти]
            and x.[Дата_начала_действия] = dateadd(day, 1, h.[Дата_начала_действия]));
    if @a is null
        throw 59998, N''Нет подходящего периода'', 1;
    insert dbo.[ЦЕНА_ЗАПЧАСТИ_ИСТОРИЯ] ([FK_Артикул_запчасти], [Цена_без_НДС], [Дата_начала_действия], [Дата_окончания_действия])
    values (@a, 100, @d, @d);
    ',
    51001
),

-- Тест 27
(
    N'Неизменность стоимости оформленного наряда',
    N'
    update top (1) dbo.[ЗАКАЗ_НАРЯД]
    set [Сумма_без_НДС] = [Сумма_без_НДС]+1, [Общая_сумма_с_НДС] = [Общая_сумма_с_НДС]+1
    where [Статус] in (N''В работе'', N''Закрыт'')
        and [Сумма_без_НДС] is not null
        and [Общая_сумма_с_НДС] is not null;
    if @@rowcount = 0
        throw 59998, N''Нет подходящих данных'', 1;
    ',
    51010
),

-- Тест 28
(
    N'Запрет отрицательного количества движения',
    N'
    update top (1) dbo.[ДВИЖЕНИЕ_СКЛАДА]
    set [Количество] = -1;
    if @@rowcount = 0
        throw 59998, N''Нет подходящих данных'', 1;
    ',
    547
),

-- Тест 29
(
    N'Запрет неизвестного типа движения склада',
    N'
    update top (1) dbo.[ДВИЖЕНИЕ_СКЛАДА]
    set [Тип_движения] = N''Ошибка'';
    if @@rowcount = 0
        throw 59998, N''Нет подходящих данных'', 1;
    ',
    547
),

-- Тест 30
(
    N'Запрет отрицательной исторической цены',
    N'
    update top (1) dbo.[ЦЕНА_РАБОТЫ_ИСТОРИЯ]
    set [Цена_нормо_часа_без_НДС] = -1;
    if @@rowcount = 0
        throw 59998, N''Нет подходящих данных'', 1;
    ',
    547
);

-- ========================================
-- 2. ВЫПОЛНЕНИЕ ТЕСТОВ
-- ========================================

declare @i INT = 1,
    @n INT,
    @name NVARCHAR(250),
    @cmd NVARCHAR(MAX),
    @expected INT,
    @err INT,
    @msg NVARCHAR(4000),
    @status NVARCHAR(30);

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

    select
        @err = null,
        @msg = null,
        @status = null;

    begin try
        begin transaction;

        exec sys.sp_executesql @cmd;

        if @@trancount > 0
            rollback transaction;

        set @status = case
            when @expected = 0 then N'Пройдено'
            else N'Не пройдено'
        end;

        set @msg = case
            when @expected = 0 then N'Условия подтверждены'
            else N'Ожидаемая ошибка не возникла'
        end;
    end try
    begin catch
        select
            @err = error_number(),
            @msg = error_message();

        if @@trancount > 0
            rollback transaction;

        set @status = case
            when @err = 59998 then N'Пропущено'
            when @err = @expected
                or (@expected = 2627 and @err = 2601)
                then N'Пройдено'
            else N'Не пройдено'
        end;
    end catch;

    insert @Results
    values (@i, @name, @status, @err, @msg);

    set @i += 1;
end;

-- ========================================
-- 3. РЕЗУЛЬТАТЫ ТЕСТИРОВАНИЯ
-- ========================================

select *
from @Results
order by id;

select *
from @Results
where [Результат] <> N'Пройдено'
order by id;

select
    count(*) as [Всего],
    sum(case
        when [Результат] = N'Пройдено' then 1
        else 0
    end) as [Пройдено],
    sum(case
        when [Результат] = N'Не пройдено' then 1
        else 0
    end) as [Не пройдено],
    sum(case
        when [Результат] = N'Пропущено' then 1
        else 0
    end) as [Пропущено]
from @Results;

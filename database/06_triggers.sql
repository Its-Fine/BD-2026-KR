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


create or alter trigger dbo.[TR_РАБОТЫ_ПЕРИОДЫ_ЦЕН]
on dbo.[ЦЕНА_РАБОТЫ_ИСТОРИЯ]
after insert, update
as
begin
    set nocount on;

    if exists (
        select 1
        from inserted i
        join dbo.[ЦЕНА_РАБОТЫ_ИСТОРИЯ] c with (updlock, holdlock)
            on c.[FK_Артикул_работы] = i.[FK_Артикул_работы]
            and c.[ID_цены] <> i.[ID_цены]
        where (i.[Дата_окончания_действия] is null
                or c.[Дата_начала_действия] <= i.[Дата_окончания_действия])
            and (c.[Дата_окончания_действия] is null
                or i.[Дата_начала_действия] <= c.[Дата_окончания_действия])
    )
        throw 51001, N'Периоды действия цен пересекаются.', 1;
end;
go

create or alter trigger dbo.[TR_ЗАПЧАСТИ_ПЕРИОДЫ_ЦЕН]
on dbo.[ЦЕНА_ЗАПЧАСТИ_ИСТОРИЯ]
after insert, update
as
begin
    set nocount on;

    if exists (
        select 1
        from inserted i
        join dbo.[ЦЕНА_ЗАПЧАСТИ_ИСТОРИЯ] c with (updlock, holdlock)
            on c.[FK_Артикул_запчасти] = i.[FK_Артикул_запчасти]
            and c.[ID_цены] <> i.[ID_цены]
        where (i.[Дата_окончания_действия] is null
                or c.[Дата_начала_действия] <= i.[Дата_окончания_действия])
            and (c.[Дата_окончания_действия] is null
                or i.[Дата_начала_действия] <= c.[Дата_окончания_действия])
    )
        throw 51001, N'Периоды действия цен пересекаются.', 1;
end;
go

create or alter trigger dbo.[TR_РАБОТЫ_ЗАКАЗА]
on dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ]
after insert, update, delete
as
begin
    set nocount on;

    if exists (
        select 1
        from (
            select [FK_ID_заказ_наряда] from inserted
            union
            select [FK_ID_заказ_наряда] from deleted
        ) s
        join dbo.[ЗАКАЗ_НАРЯД] z with (updlock, holdlock)
            on s.[FK_ID_заказ_наряда] = z.[ID_заказ_наряда]
        where z.[Статус] <> N'Открыт'
    )
        throw 51002, N'Изменять строки оформленного заказа нельзя.', 1;

    if exists (
        select 1 from inserted i
        cross apply (select round(i.[Количество_нормо_часов]
            * i.[Цена_нормо_часа_на_момент_оформления]
            * (1 + i.[Надбавка_процент_снимок] / 100.0), 2) as [База]) b
        where i.[Сумма_скидки] <> round(b.[База] * i.[Скидка_процент_снимок] / 100.0, 2)
            or i.[Итоговая_сумма_без_НДС] <> b.[База] - i.[Сумма_скидки]
    )
        throw 51003, N'Неверно рассчитана стоимость работы.', 1;
end;
go

create or alter trigger dbo.[TR_ЗАПЧАСТИ_ЗАКАЗА]
on dbo.[ЗАПЧАСТЬ_В_ЗАКАЗ_НАРЯДЕ]
after insert, update, delete
as
begin
    set nocount on;

    if exists (
        select 1
        from (
            select [FK_ID_заказ_наряда] from inserted
            union
            select [FK_ID_заказ_наряда] from deleted
        ) s
        join dbo.[ЗАКАЗ_НАРЯД] z with (updlock, holdlock)
            on s.[FK_ID_заказ_наряда] = z.[ID_заказ_наряда]
        where z.[Статус] <> N'Открыт'
    )
        throw 51002, N'Изменять строки оформленного заказа нельзя.', 1;

    if exists (
        select 1 from inserted i
        where i.[Сумма_скидки] <> round(i.[Количество]
            * i.[Цена_за_единицу_на_момент_оформления] * i.[Скидка_процент_снимок] / 100.0, 2)
            or i.[Сумма_без_НДС] <> i.[Количество]
                * i.[Цена_за_единицу_на_момент_оформления] - i.[Сумма_скидки]
            or (i.[Источник_детали] = N'Клиент' and
                (i.[Цена_за_единицу_на_момент_оформления] <> 0
                 or i.[FK_ID_акции] is not null or i.[Скидка_процент_снимок] <> 0))
    )
        throw 51004, N'Неверно рассчитана стоимость запчасти.', 1;

    -- Строка СТО уже сопровождается выдачей со склада в процедуре.
    -- Изменение или удаление такой строки требует отдельной процедуры возврата.
    if exists (select 1 from deleted where [Источник_детали] = N'СТО')
        throw 51005, N'Изменение выданной запчасти требует возврата на склад.', 1;

    if exists (
        select 1 from inserted i
        where i.[Источник_детали] = N'СТО'
            and (select isnull(sum(cast(s.[Количество] as BIGINT)), 0)
                 from dbo.[ЗАПЧАСТЬ_В_ЗАКАЗ_НАРЯДЕ] s
                 where s.[FK_ID_заказ_наряда] = i.[FK_ID_заказ_наряда]
                    and s.[FK_Артикул] = i.[FK_Артикул] and s.[Источник_детали] = N'СТО')
                <> (select isnull(sum(cast(d.[Количество] as BIGINT)), 0)
                    from dbo.[ДВИЖЕНИЕ_СКЛАДА] d
                    where d.[FK_ID_заказ_наряда] = i.[FK_ID_заказ_наряда]
                        and d.[FK_Артикул] = i.[FK_Артикул] and d.[Тип_движения] = N'Выдача')
    )
        throw 51006, N'Количество запчастей не соответствует выдаче со склада.', 1;
end;
go

create or alter trigger dbo.[TR_ЗАКАЗ_НАРЯД]
on dbo.[ЗАКАЗ_НАРЯД]
after insert, update
as
begin
    set nocount on;

    -- Новый заказ всегда открытый; суммы фиксируются при переходе в работу.
    if exists (
        select 1 from inserted i
        left join deleted d on i.[ID_заказ_наряда] = d.[ID_заказ_наряда]
        where d.[ID_заказ_наряда] is null and i.[Статус] <> N'Открыт'
    )
        throw 51007, N'Новый заказ должен иметь статус Открыт.', 1;

    if exists (
        select 1 from inserted i
        join deleted d on i.[ID_заказ_наряда] = d.[ID_заказ_наряда]
        where i.[Статус] <> d.[Статус]
            and not ((d.[Статус] = N'Открыт' and i.[Статус] in (N'В работе', N'Отменён'))
                  or (d.[Статус] = N'В работе' and i.[Статус] = N'Выполнен')
                  or (d.[Статус] = N'Выполнен' and i.[Статус] = N'Закрыт'))
    )
        throw 51008, N'Недопустимый переход статуса заказа.', 1;

    if exists (
        select 1 from inserted i join deleted d on d.[ID_заказ_наряда] = i.[ID_заказ_наряда]
        join dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ] r on r.[FK_ID_заказ_наряда] = i.[ID_заказ_наряда]
        left join dbo.[ВЫПОЛНЕНИЕ_РАБОТЫ] f on f.[FK_ID_строки] = r.[ID_строки]
        where i.[Статус] in (N'Выполнен', N'Закрыт') and i.[Статус] <> d.[Статус]
            and f.[FK_ID_строки] is null
    ) throw 53101, N'Есть работы без отметки механика.', 1;

    if exists (
        select 1 from inserted i join deleted d on d.[ID_заказ_наряда] = i.[ID_заказ_наряда]
        where i.[Статус] = N'Закрыт' and d.[Статус] <> i.[Статус] and not exists (
            select 1 from dbo.[ОПЛАТА] o where o.[FK_ID_заказ_наряда] = i.[ID_заказ_наряда]
                and o.[Статус_оплаты] = N'Оплачено' and o.[Сумма] = i.[Общая_сумма_с_НДС])
    ) throw 53102, N'Для закрытия нужна полная оплата.', 1;

    if exists (
        select 1 from inserted i where i.[Статус] = N'Отменён' and (
            exists (select 1 from dbo.[ЗАПЧАСТЬ_В_ЗАКАЗ_НАРЯДЕ] p
                where p.[FK_ID_заказ_наряда] = i.[ID_заказ_наряда])
            or exists (select 1 from dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ] r
                join dbo.[ВЫПОЛНЕНИЕ_РАБОТЫ] f on f.[FK_ID_строки] = r.[ID_строки]
                where r.[FK_ID_заказ_наряда] = i.[ID_заказ_наряда]))
    ) throw 53103, N'Нельзя отменить заказ с деталями или выполненными работами.', 1;

    if exists (
        select 1 from inserted i
        left join deleted d on i.[ID_заказ_наряда] = d.[ID_заказ_наряда]
        join dbo.[ТРАНСПОРТНОЕ_СРЕДСТВО] t on i.[FK_Гос_номер] = t.[Гос_номер]
        where (d.[ID_заказ_наряда] is null or i.[FK_Гос_номер] <> d.[FK_Гос_номер]
            or i.[FK_ID_клиента] <> d.[FK_ID_клиента])
            and i.[FK_ID_клиента] <> t.[FK_ID_клиента]
    )
        throw 51009, N'Автомобиль не принадлежит клиенту.', 1;

    if exists (
        select 1 from inserted i
        join deleted d on i.[ID_заказ_наряда] = d.[ID_заказ_наряда]
        where d.[Статус] <> N'Открыт' and (
            i.[Сумма_без_НДС] <> d.[Сумма_без_НДС]
            or i.[НДС] <> d.[НДС]
            or i.[Общая_сумма_с_НДС] <> d.[Общая_сумма_с_НДС]
            or i.[Признак_начисления_НДС] <> d.[Признак_начисления_НДС]
            or i.[FK_ID_способа_оплаты] <> d.[FK_ID_способа_оплаты]
            or i.[FK_ID_клиента] <> d.[FK_ID_клиента]
            or i.[FK_Гос_номер] <> d.[FK_Гос_номер])
    )
        throw 51010, N'Зафиксированные данные заказа изменять нельзя.', 1;

    if exists (
        select 1 from inserted i
        where (i.[Статус] = N'Открыт' and i.[Общая_сумма_с_НДС] <> 0)
            or (i.[Статус] = N'Закрыт' and i.[Дата_закрытия] is null)
            or (i.[Статус] <> N'Закрыт' and i.[Дата_закрытия] is not null)
    )
        throw 51011, N'Сумма или дата закрытия не соответствует статусу.', 1;

    if exists (
        select 1 from inserted i
        join deleted d on i.[ID_заказ_наряда] = d.[ID_заказ_наряда]
        outer apply (select sum(r.[Итоговая_сумма_без_НДС]) as [Сумма], count_big(*) as [Число]
            from dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ] r where r.[FK_ID_заказ_наряда] = i.[ID_заказ_наряда]) r
        outer apply (select sum(p.[Сумма_без_НДС]) as [Сумма], count_big(*) as [Число]
            from dbo.[ЗАПЧАСТЬ_В_ЗАКАЗ_НАРЯДЕ] p where p.[FK_ID_заказ_наряда] = i.[ID_заказ_наряда]) p
        where d.[Статус] = N'Открыт' and i.[Статус] = N'В работе'
            and (r.[Число] + p.[Число] = 0
                or i.[Сумма_без_НДС] <> isnull(r.[Сумма], 0) + isnull(p.[Сумма], 0))
    )
        throw 51012, N'Пустой заказ или неверная итоговая сумма.', 1;
end;
go

create or alter trigger dbo.[TR_ОПЛАТА]
on dbo.[ОПЛАТА]
after insert, update, delete
as
begin
    set nocount on;

    if exists (select 1 from deleted where [Статус_оплаты] = N'Оплачено')
        throw 51013, N'Проведённую оплату изменять или удалять нельзя.', 1;

    if exists (
        select 1 from inserted i
        join dbo.[ЗАКАЗ_НАРЯД] z with (updlock, holdlock)
            on i.[FK_ID_заказ_наряда] = z.[ID_заказ_наряда]
        where i.[Статус_оплаты] = N'Оплачено'
            and (z.[Статус] not in (N'В работе', N'Выполнен')
                or i.[Сумма] <> z.[Общая_сумма_с_НДС]
                or i.[FK_ID_способа_оплаты] <> z.[FK_ID_способа_оплаты]
                or cast(i.[Дата_оплаты] as DATE) < z.[Дата_оформления])
    )
        throw 51014, N'Оплата не соответствует оформленному заказу.', 1;
end;
go

create or alter trigger dbo.[TR_ДВИЖЕНИЕ_СКЛАДА]
on dbo.[ДВИЖЕНИЕ_СКЛАДА]
after insert, update, delete
as
begin
    set nocount on;

    if exists (select 1 from deleted)
        throw 51015, N'Историю движения склада нельзя изменять или удалять.', 1;

    if exists (
        select 1 from inserted i
        join dbo.[ЗАКАЗ_НАРЯД] z on i.[FK_ID_заказ_наряда] = z.[ID_заказ_наряда]
        where i.[Тип_движения] = N'Выдача' and z.[Статус] <> N'Открыт'
    )
        throw 51016, N'Выдача допускается только для открытого заказа.', 1;

    -- P_ДВИЖЕНИЕ_СКЛАДА обновляет остаток до вставки движения.
    if exists (
        select 1 from (select distinct [FK_Артикул] from inserted) i
        left join dbo.[ОСТАТОК_НА_СКЛАДЕ] o on i.[FK_Артикул] = o.[FK_Артикул]
        outer apply (
            select sum(case when d.[Тип_движения] in (N'Выдача', N'Корректировка расход')
                then -cast(d.[Количество] as BIGINT) else cast(d.[Количество] as BIGINT) end) as [Итого]
            from dbo.[ДВИЖЕНИЕ_СКЛАДА] d where d.[FK_Артикул] = i.[FK_Артикул]
        ) s
        where o.[ID_остатка] is null or o.[Количество_в_наличии] <> isnull(s.[Итого], 0)
    )
        throw 51017, N'Остаток не соответствует истории движений.', 1;
end;
go

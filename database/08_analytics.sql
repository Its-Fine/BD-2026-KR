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

--1
create or alter procedure dbo.[P_ОТЧЁТ_ВЫРУЧКА]
    @Год INT
as
begin
    set nocount on;

    select
        month(o.[Дата_оплаты]) as [Месяц],
        v.[Наименование] as [Вид_ремонта],
        count(*) as [Количество_оплат],
        sum(o.[Сумма]) as [Выручка]
    from dbo.[ОПЛАТА] o
    join dbo.[ЗАКАЗ_НАРЯД] z
        on o.[FK_ID_заказ_наряда] = z.[ID_заказ_наряда]
    join dbo.[ВИД_РЕМОНТА] v
        on z.[FK_ID_вида_ремонта] = v.[ID_вида_ремонта]
    where o.[Статус_оплаты] = N'Оплачено'
        and o.[Дата_оплаты] >= datefromparts(@Год, 1, 1)
        and o.[Дата_оплаты] < datefromparts(@Год + 1, 1, 1)
    group by
        month(o.[Дата_оплаты]),
        v.[ID_вида_ремонта],
        v.[Наименование]
    order by [Месяц], [Вид_ремонта];
end;
go
--2
create or alter procedure dbo.[P_ОТЧЁТ_ВЫРАБОТКА_МЕХАНИКОВ]
    @Дата_начала DATE,
    @Дата_окончания DATE
as
begin
    set nocount on;

    select
        p.[ID_пользователя],
        concat_ws(N' ', p.[Фамилия], p.[Имя], p.[Отчество]) as [Механик],
        count(r.[ID_строки]) as [Количество_работ],
        count(distinct r.[FK_ID_заказ_наряда]) as [Количество_заказов],
        sum(r.[Количество_нормо_часов]) as [Нормо_часы],
        sum(f.[Фактические_часы]) as [Фактические_часы],
        count(*) - count(f.[FK_ID_строки]) as [Работ_без_отметки],
        sum(r.[Итоговая_сумма_без_НДС]) as [Сумма_работ]
    from dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ] r
    left join dbo.[ВЫПОЛНЕНИЕ_РАБОТЫ] f on f.[FK_ID_строки] = r.[ID_строки]
    join dbo.[ПОЛЬЗОВАТЕЛЬ] p
        on r.[FK_ID_пользователя_исполнителя] = p.[ID_пользователя]
    join dbo.[ЗАКАЗ_НАРЯД] z
        on r.[FK_ID_заказ_наряда] = z.[ID_заказ_наряда]
    where z.[Статус] = N'Закрыт'
        and z.[Дата_закрытия] between @Дата_начала and @Дата_окончания
    group by
        p.[ID_пользователя],
        p.[Фамилия],
        p.[Имя],
        p.[Отчество]
    order by [Нормо_часы] desc;
end;
go
--3
create or alter procedure dbo.[P_ОТЧЁТ_ТОП_РАБОТ]
    @Сортировка NVARCHAR(20) = N'Выручка'
as
begin
    set nocount on;

    if @Сортировка is null
        or @Сортировка not in (N'Выручка', N'Частота')
    begin
        ;throw 52001, N'Недопустимый способ сортировки.', 1;
    end;

    select top (10)
        s.[Артикул],
        s.[Наименование_работы],
        count(*) as [Количество_работ],
        sum(r.[Количество_нормо_часов]) as [Нормо_часы],
        sum(r.[Итоговая_сумма_без_НДС]) as [Выручка_без_НДС]
    from dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ] r
    join dbo.[СПРАВОЧНИК_РАБОТ] s
        on r.[FK_Артикул] = s.[Артикул]
    join dbo.[ЗАКАЗ_НАРЯД] z
        on r.[FK_ID_заказ_наряда] = z.[ID_заказ_наряда]
    join dbo.[ОПЛАТА] o
        on z.[ID_заказ_наряда] = o.[FK_ID_заказ_наряда]
    where o.[Статус_оплаты] = N'Оплачено'
        and z.[Статус] = N'Закрыт'
        and o.[Дата_оплаты] >= dateadd(year, -1, getdate())
        and o.[Дата_оплаты] <= getdate()
    group by
        s.[Артикул],
        s.[Наименование_работы]
    order by
        case when @Сортировка = N'Выручка'
            then sum(r.[Итоговая_сумма_без_НДС])
        end desc,
        case when @Сортировка = N'Частота'
            then count(*)
        end desc,
        s.[Артикул];
end;
go
--4
create or alter procedure dbo.[P_ОТЧЁТ_ПРОСРОЧЕННАЯ_ЗАДОЛЖЕННОСТЬ]
    @Дней int = 1
as
begin
    set nocount on;

    select
        [ID_заказ_наряда],
        [FK_ID_клиента],
        [Клиент],
        [Гос_номер],
        [Дата_оформления],
        [Срок_оплаты],
        [Общая_сумма_с_НДС],
        [Оплачено],
        [Задолженность],
        [Дней_просрочки]
    from dbo.[V_ЗАДОЛЖЕННОСТЬ]
    where [Статус_задолженности] = N'Просрочено' and [Дней_просрочки] >= @Дней
    order by [Дней_просрочки] desc;
end;
go
--5
create or alter procedure dbo.[P_ОТЧЁТ_СТАТИСТИКА_МАРОК]
    @Дата_начала DATE,
    @Дата_окончания DATE
as
begin
    set nocount on;

    select
        ma.[ID_марки],
        ma.[Наименование] as [Марка],
        count(z.[ID_заказ_наряда]) as [Количество_визитов],
        count(distinct t.[Гос_номер]) as [Количество_автомобилей],
        count(distinct z.[FK_ID_клиента]) as [Количество_клиентов],
        sum(z.[Общая_сумма_с_НДС]) as [Сумма_заказов],
        cast(
            avg(z.[Общая_сумма_с_НДС])
            as DECIMAL(12,2)
        ) as [Средний_чек],
        cast(
            1.0 * count(z.[ID_заказ_наряда])
            / nullif(count(distinct t.[Гос_номер]), 0)
            as DECIMAL(10,2)
        ) as [Среднее_количество_визитов]
    from dbo.[ЗАКАЗ_НАРЯД] z
    join dbo.[ТРАНСПОРТНОЕ_СРЕДСТВО] t
        on z.[FK_Гос_номер] = t.[Гос_номер]
    join dbo.[МОДЕЛЬ_ТС] mo
        on t.[FK_ID_модели] = mo.[ID_модели]
    join dbo.[МАРКА_ТС] ma
        on mo.[FK_ID_марки] = ma.[ID_марки]
    where z.[Статус] in (N'В работе', N'Выполнен', N'Закрыт')
        and z.[Дата_оформления] between @Дата_начала and @Дата_окончания
    group by
        ma.[ID_марки],
        ma.[Наименование]
    order by [Количество_визитов] desc;
end;
go
--6
create or alter procedure dbo.[P_ОТЧЁТ_МИНИМАЛЬНЫЕ_ОСТАТКИ]
    @Дефицит int = 0
as
begin
    set nocount on;

    ;with [Расход] as (
        select
            [FK_Артикул],
            sum([Количество]) as [Расход_за_30_дней]
        from dbo.[ДВИЖЕНИЕ_СКЛАДА]
        where [Тип_движения] = N'Выдача'
            and [Дата_время] >= dateadd(day, -30, sysdatetime())
            and [Дата_время] <= sysdatetime()
        group by [FK_Артикул]
    )
    select
        n.[Артикул],
        n.[Наименование] as [Запчасть],
        e.[Наименование] as [Единица_измерения],
        o.[Количество_в_наличии],
        o.[Минимальный_остаток],
        o.[Минимальный_остаток] -
            o.[Количество_в_наличии] as [Недостающее_количество],
        isnull(r.[Расход_за_30_дней], 0) as [Расход_за_30_дней]
    from dbo.[ОСТАТОК_НА_СКЛАДЕ] o
    join dbo.[НОМЕНКЛАТУРА_ЗАПЧАСТЕЙ] n
        on o.[FK_Артикул] = n.[Артикул]
    join dbo.[ЕДИНИЦА_ИЗМЕРЕНИЯ] e
        on n.[FK_ID_ед_измерения] = e.[ID_ед_измерения]
    left join [Расход] r
        on n.[Артикул] = r.[FK_Артикул]
    where o.[Количество_в_наличии] < o.[Минимальный_остаток]
        and o.[Минимальный_остаток] - o.[Количество_в_наличии] >= @Дефицит
    order by [Недостающее_количество] desc;
end;
go
--7
create or alter procedure dbo.[P_ОТЧЁТ_НЕАКТИВНЫЕ_КЛИЕНТЫ]
    @Месяцев int = 12
as
begin
    set nocount on;

    select
        k.[ID_клиента],
        case
            when k.[Тип_клиента] = N'Юридическое лицо'
                then k.[Наименование_организации]
            else concat_ws(N' ', k.[Фамилия], k.[Имя], k.[Отчество])
        end as [Клиент],
        k.[Телефон],
        max(z.[Дата_оформления]) as [Последний_визит],
        datediff(
            day,
            max(z.[Дата_оформления]),
            cast(getdate() as DATE)
        ) as [Дней_без_посещений]
    from dbo.[V_КЛИЕНТЫ] k
    join dbo.[ЗАКАЗ_НАРЯД] z
        on k.[ID_клиента] = z.[FK_ID_клиента]
    where z.[Статус] <> N'Отменён'
        and z.[Дата_оформления] <= cast(getdate() as DATE)
    group by
        k.[ID_клиента],
        k.[Тип_клиента],
        k.[Наименование_организации],
        k.[Фамилия],
        k.[Имя],
        k.[Отчество],
        k.[Телефон]
    having max(z.[Дата_оформления]) <
        dateadd(month, -@Месяцев, cast(getdate() as DATE))
    order by [Последний_визит];
end;
go
--8
create or alter procedure dbo.[P_ОТЧЁТ_СРОКИ_РЕМОНТА]
    @Год INT
as
begin
    set nocount on;

    select
        month([Дата_закрытия]) as [Месяц],
        count(*) as [Количество_закрытых],
        count([Плановая_дата_закрытия]) as [Количество_запланированных],

        sum(
            case
                when [Дата_закрытия] <= [Плановая_дата_закрытия]
                    then 1
                else 0
            end
        ) as [Закрыто_в_срок],

        sum(
            case
                when [Дата_закрытия] > [Плановая_дата_закрытия]
                    then 1
                else 0
            end
        ) as [Закрыто_с_опозданием],

        cast(
            100.0 * sum(
                case
                    when [Дата_закрытия] <= [Плановая_дата_закрытия]
                        then 1
                    else 0
                end
            ) / nullif(count([Плановая_дата_закрытия]), 0)
            as DECIMAL(5,2)
        ) as [Процент_закрытых_в_срок],

        cast(
            avg(
                cast(
                    datediff(day, [Дата_оформления], [Дата_закрытия])
                    as DECIMAL(10,2)
                )
            )
            as DECIMAL(10,2)
        ) as [Средняя_длительность_ремонта]

    from dbo.[ЗАКАЗ_НАРЯД]
    where [Статус] = N'Закрыт'
        and [Дата_закрытия] >= datefromparts(@Год, 1, 1)
        and [Дата_закрытия] < datefromparts(@Год + 1, 1, 1)
    group by month([Дата_закрытия])
    order by [Месяц];
end;
go
--9
create or alter procedure dbo.[P_ОТЧЁТ_ПОВТОРНЫЕ_ОБРАЩЕНИЯ]
    @Дата_начала DATE,
    @Дата_окончания DATE
as
begin
    set nocount on;

    select
        k.[ID_клиента],
        case
            when k.[Тип_клиента] = N'Юридическое лицо'
                then k.[Наименование_организации]
            else concat_ws(N' ', k.[Фамилия], k.[Имя], k.[Отчество])
        end as [Клиент],
        count(z.[ID_заказ_наряда]) as [Количество_визитов],
        min(z.[Дата_оформления]) as [Первый_визит_за_период],
        max(z.[Дата_оформления]) as [Последний_визит_за_период],
        sum(z.[Общая_сумма_с_НДС]) as [Сумма_заказов]
    from dbo.[V_КЛИЕНТЫ] k
    join dbo.[ЗАКАЗ_НАРЯД] z
        on k.[ID_клиента] = z.[FK_ID_клиента]
    where z.[Статус] <> N'Отменён'
        and z.[Дата_оформления] between @Дата_начала and @Дата_окончания
    group by
        k.[ID_клиента],
        k.[Тип_клиента],
        k.[Наименование_организации],
        k.[Фамилия],
        k.[Имя],
        k.[Отчество]
    having count(z.[ID_заказ_наряда]) >= 2
    order by
        [Количество_визитов] desc,
        [Сумма_заказов] desc;
end;
go
--10
create or alter procedure dbo.[P_ОТЧЁТ_ПРИЧИНЫ_ОБРАЩЕНИЙ]
    @Дата_начала DATE,
    @Дата_окончания DATE
as
begin
    set nocount on;

    select
        p.[ID_причины],
        p.[Наименование_причины],
        count(z.[ID_заказ_наряда]) as [Количество_заказов],

        cast(
            avg(
                case
                    when z.[Статус] in (N'В работе', N'Выполнен', N'Закрыт')
                        then z.[Общая_сумма_с_НДС]
                end
            )
            as DECIMAL(12,2)
        ) as [Средняя_сумма_заказа],

        cast(
            avg(
                case
                    when z.[Статус] = N'Закрыт'
                        then cast(
                            datediff(
                                day,
                                z.[Дата_оформления],
                                z.[Дата_закрытия]
                            )
                            as DECIMAL(10,2)
                        )
                end
            )
            as DECIMAL(10,2)
        ) as [Средняя_длительность_обслуживания]

    from dbo.[ЗАКАЗ_НАРЯД] z
    join dbo.[ПРИЧИНА_ОБРАЩЕНИЯ] p
        on z.[FK_ID_причины] = p.[ID_причины]
    where z.[Статус] <> N'Отменён'
        and z.[Дата_оформления] between @Дата_начала and @Дата_окончания
    group by
        p.[ID_причины],
        p.[Наименование_причины]
    order by [Количество_заказов] desc;
end;
go


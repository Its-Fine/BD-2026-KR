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

print N'========================================';
print N'1. ПРОВЕРКА СТРУКТУРЫ БАЗЫ ДАННЫХ';
print N'========================================';

-- Название текущей базы данных
select db_name() as [База данных];

-- Количество объектов базы данных
select
    (select count(*) from sys.tables) as [Таблицы],
    (select count(*) from sys.views) as [Представления],
    (select count(*) from sys.procedures) as [Процедуры],
    (select count(*) from sys.triggers) as [Триггеры],
    (select count(*) from sys.foreign_keys) as [Внешние ключи],
    (select count(*) from sys.check_constraints) as [CHECK],
    (select count(*) from sys.key_constraints
        where type = 'PK') as [Первичные ключи],
    (select count(*) from sys.key_constraints
        where type = 'UQ') as [UNIQUE];

-- Список таблиц и количество записей
select
    t.name as [Таблица],
    sum(p.rows) as [Количество записей]
from sys.tables t
join sys.partitions p
    on t.object_id = p.object_id
where p.index_id in (0, 1)
group by t.name
order by t.name;

-- Таблицы без первичного ключа
select
    t.name as [Таблица без первичного ключа]
from sys.tables t
where not exists (
    select 1
    from sys.key_constraints k
    where k.parent_object_id = t.object_id
        and k.type = 'PK'
);


print N'========================================';
print N'2. ПРОВЕРКА ЦЕЛОСТНОСТИ ДАННЫХ';
print N'========================================';

-- Физическая и логическая целостность
dbcc checkdb with no_infomsgs;

-- Проверка соблюдения ограничений
dbcc checkconstraints with all_constraints;


print N'========================================';
print N'3. ДЕКЛАРАТИВНЫЕ ОГРАНИЧЕНИЯ';
print N'========================================';

-- Первичные ключи
select
    object_name(parent_object_id) as [Таблица],
    name as [Первичный ключ]
from sys.key_constraints
where type = 'PK';

-- Внешние ключи
select
    name as [Внешний ключ],
    object_name(parent_object_id) as [Таблица],
    object_name(referenced_object_id) as [Связанная таблица],
    is_disabled as [Отключен],
    is_not_trusted as [Не проверен]
from sys.foreign_keys;

-- Ограничения CHECK
select
    object_name(parent_object_id) as [Таблица],
    name as [Ограничение],
    definition as [Условие],
    is_disabled as [Отключено],
    is_not_trusted as [Не проверено]
from sys.check_constraints;

-- Уникальные ограничения
select
    object_name(parent_object_id) as [Таблица],
    name as [Ограничение UNIQUE]
from sys.key_constraints
where type = 'UQ';

-- Уникальные индексы
select
    object_name(object_id) as [Таблица],
    name as [Уникальный индекс],
    is_disabled as [Отключен]
from sys.indexes
where is_unique = 1
    and is_primary_key = 0;

-- Обязательные поля NOT NULL
select
    t.name as [Таблица],
    c.name as [Обязательное поле]
from sys.columns c
join sys.tables t
    on c.object_id = t.object_id
where c.is_nullable = 0
order by t.name, c.column_id;

-- Значения DEFAULT
select
    object_name(parent_object_id) as [Таблица],
    col_name(parent_object_id, parent_column_id) as [Поле],
    definition as [Значение по умолчанию]
from sys.default_constraints;


print N'========================================';
print N'4. ПРОЦЕДУРНЫЕ ОБЪЕКТЫ';
print N'========================================';

-- Триггеры
select
    name as [Триггер],
    object_name(parent_id) as [Таблица],
    case
        when is_disabled = 0 then N'Активен'
        else N'Отключен'
    end as [Состояние]
from sys.triggers
where parent_class = 1;

-- Хранимые процедуры
select
    name as [Хранимая процедура],
    create_date as [Дата создания],
    modify_date as [Дата изменения]
from sys.procedures;

-- Представления
select
    name as [Представление],
    create_date as [Дата создания]
from sys.views;

-- Индексы
select
    object_name(object_id) as [Таблица],
    name as [Индекс],
    type_desc as [Тип],
    is_unique as [Уникальный],
    is_disabled as [Отключен]
from sys.indexes
where object_id in (
    select object_id
    from sys.tables
)
and index_id > 0
order by [Таблица];


print N'========================================';
print N'5. ПРОВЕРКА БИЗНЕС-ЛОГИКИ СТО';
print N'========================================';

-- Таблица результатов тестирования
drop table if exists #TestResults;

create table #TestResults (
    [ID] INT IDENTITY(1,1) primary key,
    [Проверка] NVARCHAR(250),
    [Результат] NVARCHAR(30),
    [Количество_нарушений] INT null,
    [Описание] NVARCHAR(4000) null
);

-- Перечень проверяемых условий
declare @Tests table (
    [ID] INT IDENTITY(1,1),
    [Название] NVARCHAR(250),
    [Запрос] NVARCHAR(MAX)
);

insert into @Tests ([Название], [Запрос])
values

-- 1. Отрицательные складские остатки
(
    N'Отрицательные складские остатки',
    N'select @Errors = count(*)
      from dbo.[ОСТАТОК_НА_СКЛАДЕ]
      where [Количество_в_наличии] < 0'
),

-- 2. Повторяющиеся складские остатки
(
    N'Повторяющиеся остатки одной запчасти',
    N'select @Errors = count(*)
      from (
          select [FK_Артикул]
          from dbo.[ОСТАТОК_НА_СКЛАДЕ]
          group by [FK_Артикул]
          having count(*) > 1
      ) t'
),

-- 3. Некорректное количество запчастей
(
    N'Количество запчастей в заказ-наряде',
    N'select @Errors = count(*)
      from dbo.[ЗАПЧАСТЬ_В_ЗАКАЗ_НАРЯДЕ]
      where [Количество] <= 0'
),

-- 4. Некорректное количество нормо-часов
(
    N'Количество нормо-часов',
    N'select @Errors = count(*)
      from dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ]
      where [Количество_нормо_часов] <= 0'
),

-- 5. Отрицательная цена работы
(
    N'Цена работы в заказ-наряде',
    N'select @Errors = count(*)
      from dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ]
      where [Цена_нормо_часа_на_момент_оформления] < 0'
),

-- 6. Отрицательная цена запчасти
(
    N'Цена запчасти в заказ-наряде',
    N'select @Errors = count(*)
      from dbo.[ЗАПЧАСТЬ_В_ЗАКАЗ_НАРЯДЕ]
      where [Цена_за_единицу_на_момент_оформления] < 0'
),

-- 7. Некорректная скидка на работы
(
    N'Процент скидки на работы',
    N'select @Errors = count(*)
      from dbo.[АКЦИЯ_НА_РАБОТЫ]
      where [Процент_скидки] < 0
          or [Процент_скидки] > 100'
),

-- 8. Некорректная скидка на запчасти
(
    N'Процент скидки на запчасти',
    N'select @Errors = count(*)
      from dbo.[АКЦИЯ_НА_ЗАПЧАСТИ]
      where [Процент_скидки] < 0
          or [Процент_скидки] > 100'
),

-- 9. Отрицательная надбавка
(
    N'Процент надбавки',
    N'select @Errors = count(*)
      from dbo.[НАДБАВКА]
      where [Процент_надбавки] < 0'
),

-- 10. Период действия акции на работы
(
    N'Период действия акции на работы',
    N'select @Errors = count(*)
      from dbo.[АКЦИЯ_НА_РАБОТЫ]
      where [Дата_окончания] < [Дата_начала]'
),

-- 11. Период действия акции на запчасти
(
    N'Период действия акции на запчасти',
    N'select @Errors = count(*)
      from dbo.[АКЦИЯ_НА_ЗАПЧАСТИ]
      where [Дата_окончания] < [Дата_начала]'
),

-- 12. Дата закрытия заказ-наряда
(
    N'Дата закрытия заказ-наряда',
    N'select @Errors = count(*)
      from dbo.[ЗАКАЗ_НАРЯД]
      where [Дата_закрытия] < [Дата_оформления]'
),

-- 13. Срок оплаты
(
    N'Срок оплаты заказ-наряда',
    N'select @Errors = count(*)
      from dbo.[ЗАКАЗ_НАРЯД]
      where [Срок_оплаты] < [Дата_оформления]'
),

-- 14. Отрицательная сумма заказ-наряда
(
    N'Отрицательные суммы заказ-наряда',
    N'select @Errors = count(*)
      from dbo.[ЗАКАЗ_НАРЯД]
      where [Сумма_без_НДС] < 0
          or [НДС] < 0
          or [Общая_сумма_с_НДС] < 0'
),

-- 15. Корректность итоговой суммы
(
    N'Общая сумма заказ-наряда с НДС',
    N'select @Errors = count(*)
      from dbo.[ЗАКАЗ_НАРЯД]
      where abs(
          [Сумма_без_НДС] + [НДС]
          - [Общая_сумма_с_НДС]
      ) > 0.01'
),

-- 16. НДС при отключенном начислении
(
    N'НДС при отсутствии признака начисления',
    N'select @Errors = count(*)
      from dbo.[ЗАКАЗ_НАРЯД]
      where [Признак_начисления_НДС] = 0
          and [НДС] <> 0'
),

-- 17. Повторная оплата заказ-наряда
(
    N'Повторная оплата заказ-наряда',
    N'select @Errors = count(*)
      from (
          select [FK_ID_заказ_наряда]
          from dbo.[ОПЛАТА]
          group by [FK_ID_заказ_наряда]
          having count(*) > 1
      ) t'
),

-- 18. Некорректная сумма оплаты
(
    N'Отрицательная или нулевая оплата',
    N'select @Errors = count(*)
      from dbo.[ОПЛАТА]
      where [Сумма] <= 0'
),

-- 19. Соответствие оплаты заказ-наряду
(
    N'Соответствие оплаты итоговой сумме',
    N'select @Errors = count(*)
      from dbo.[ОПЛАТА] o
      join dbo.[ЗАКАЗ_НАРЯД] z
          on o.[FK_ID_заказ_наряда] =
             z.[ID_заказ_наряда]
      where abs(
          o.[Сумма] - z.[Общая_сумма_с_НДС]
      ) > 0.01'
),

-- 20. Отрицательная цена в истории работ
(
    N'История цен на работы',
    N'select @Errors = count(*)
      from dbo.[ЦЕНА_РАБОТЫ_ИСТОРИЯ]
      where [Цена_нормо_часа_без_НДС] < 0'
),

-- 21. Отрицательная цена в истории запчастей
(
    N'История цен на запчасти',
    N'select @Errors = count(*)
      from dbo.[ЦЕНА_ЗАПЧАСТИ_ИСТОРИЯ]
      where [Цена_без_НДС] < 0'
),

-- 22. Период действия цены работы
(
    N'Период действия цены работы',
    N'select @Errors = count(*)
      from dbo.[ЦЕНА_РАБОТЫ_ИСТОРИЯ]
      where [Дата_окончания_действия] <=
            [Дата_начала_действия]'
),

-- 23. Период действия цены запчасти
(
    N'Период действия цены запчасти',
    N'select @Errors = count(*)
      from dbo.[ЦЕНА_ЗАПЧАСТИ_ИСТОРИЯ]
      where [Дата_окончания_действия] <=
            [Дата_начала_действия]'
),

-- 24. Пересечение периодов цен работ
(
    N'Пересечение периодов цен работ',
    N'select @Errors = count(*)
      from dbo.[ЦЕНА_РАБОТЫ_ИСТОРИЯ] a
      join dbo.[ЦЕНА_РАБОТЫ_ИСТОРИЯ] b
          on a.[FK_Артикул_работы] =
             b.[FK_Артикул_работы]
          and a.[ID_цены] < b.[ID_цены]
      where (
          b.[Дата_окончания_действия] is null
          or a.[Дата_начала_действия] <
             b.[Дата_окончания_действия]
      )
      and (
          a.[Дата_окончания_действия] is null
          or b.[Дата_начала_действия] <
             a.[Дата_окончания_действия]
      )'
),

-- 25. Пересечение периодов цен запчастей
(
    N'Пересечение периодов цен запчастей',
    N'select @Errors = count(*)
      from dbo.[ЦЕНА_ЗАПЧАСТИ_ИСТОРИЯ] a
      join dbo.[ЦЕНА_ЗАПЧАСТИ_ИСТОРИЯ] b
          on a.[FK_Артикул_запчасти] =
             b.[FK_Артикул_запчасти]
          and a.[ID_цены] < b.[ID_цены]
      where (
          b.[Дата_окончания_действия] is null
          or a.[Дата_начала_действия] <
             b.[Дата_окончания_действия]
      )
      and (
          a.[Дата_окончания_действия] is null
          or b.[Дата_начала_действия] <
             a.[Дата_окончания_действия]
      )'
),

-- 26. Количество в движениях склада
(
    N'Количество в движениях склада',
    N'select @Errors = count(*)
      from dbo.[ДВИЖЕНИЕ_СКЛАДА]
      where [Количество] <= 0'
),

-- 27. Допустимые типы движения склада
(
    N'Тип движения склада',
    N'select @Errors = count(*)
      from dbo.[ДВИЖЕНИЕ_СКЛАДА]
      where [Тип_движения] not in (
          N''Поступление'',
          N''Выдача'',
          N''Корректировка''
      )'
),

-- 28. Отрицательный пробег
(
    N'Пробег транспортного средства',
    N'select @Errors = count(*)
      from dbo.[ТРАНСПОРТНОЕ_СРЕДСТВО]
      where [Пробег_последний] < 0'
),

-- 29. Некорректный год выпуска
(
    N'Год выпуска транспортного средства',
    N'select @Errors = count(*)
      from dbo.[ТРАНСПОРТНОЕ_СРЕДСТВО]
      where [Год_выпуска] < 1886
          or [Год_выпуска] > year(getdate()) + 1'
);


print N'========================================';
print N'6. ВЫПОЛНЕНИЕ ПРОВЕРОК';
print N'========================================';

declare @ID INT = 1;
declare @MaxID INT;
declare @Name NVARCHAR(250);
declare @Query NVARCHAR(MAX);
declare @Errors INT;

select @MaxID = max([ID])
from @Tests;

while @ID <= @MaxID
begin

    select
        @Name = [Название],
        @Query = [Запрос]
    from @Tests
    where [ID] = @ID;

    set @Errors = 0;

    begin try

        execute sp_executesql
            @Query,
            N'@Errors INT output',
            @Errors = @Errors output;

        insert into #TestResults (
            [Проверка],
            [Результат],
            [Количество_нарушений],
            [Описание]
        )
        values (
            @Name,
            case
                when @Errors = 0 then N'Пройдено'
                else N'Не пройдено'
            end,
            @Errors,
            case
                when @Errors = 0
                    then N'Нарушений не обнаружено'
                else N'Обнаружены некорректные данные'
            end
        );

    end try

    begin catch

        insert into #TestResults (
            [Проверка],
            [Результат],
            [Количество_нарушений],
            [Описание]
        )
        values (
            @Name,
            N'Ошибка проверки',
            null,
            error_message()
        );

    end catch;

    set @ID += 1;

end;


print N'========================================';
print N'7. ИТОГОВЫЕ РЕЗУЛЬТАТЫ';
print N'========================================';

-- Результаты всех проверок
select
    [ID],
    [Проверка],
    [Результат],
    [Количество_нарушений],
    [Описание]
from #TestResults
order by [ID];

-- Только проблемные проверки
select *
from #TestResults
where [Результат] <> N'Пройдено';

-- Общая статистика
select
    count(*) as [Всего проверок],
    sum(case
        when [Результат] = N'Пройдено'
        then 1 else 0
    end) as [Пройдено],

    sum(case
        when [Результат] = N'Не пройдено'
        then 1 else 0
    end) as [Не пройдено],

    sum(case
        when [Результат] = N'Ошибка проверки'
        then 1 else 0
    end) as [Ошибки выполнения],

    cast(
        100.0 * sum(case
            when [Результат] = N'Пройдено'
            then 1 else 0
        end) / nullif(count(*), 0)
        as DECIMAL(5,2)
    ) as [Процент успешных проверок]

from #TestResults;

drop table #TestResults;

set nocount off;

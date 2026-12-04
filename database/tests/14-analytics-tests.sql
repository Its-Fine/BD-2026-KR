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

declare @Год INT = year(getdate());
declare @Начало DATE = datefromparts(@Год, 1, 1);
declare @Конец DATE = cast(getdate() as DATE);

-- 1. Выручка по месяцам
exec dbo.[P_ОТЧЁТ_ВЫРУЧКА]
    @Год;

-- 2. Выработка механиков
exec dbo.[P_ОТЧЁТ_ВЫРАБОТКА_МЕХАНИКОВ]
    @Начало, @Конец;

-- 3. Топ-10 работ по выручке
exec dbo.[P_ОТЧЁТ_ТОП_РАБОТ]
    N'Выручка';

-- 3. Топ-10 работ по частоте
exec dbo.[P_ОТЧЁТ_ТОП_РАБОТ]
    N'Частота';

-- 4. Просроченная задолженность
exec dbo.[P_ОТЧЁТ_ПРОСРОЧЕННАЯ_ЗАДОЛЖЕННОСТЬ];

-- 5. Статистика по маркам
exec dbo.[P_ОТЧЁТ_СТАТИСТИКА_МАРОК]
    @Начало, @Конец;

-- 6. Минимальные остатки
exec dbo.[P_ОТЧЁТ_МИНИМАЛЬНЫЕ_ОСТАТКИ];

-- 7. Неактивные клиенты
exec dbo.[P_ОТЧЁТ_НЕАКТИВНЫЕ_КЛИЕНТЫ];

-- 8. Сроки ремонта
exec dbo.[P_ОТЧЁТ_СРОКИ_РЕМОНТА]
    @Год;

-- 9. Повторные обращения
exec dbo.[P_ОТЧЁТ_ПОВТОРНЫЕ_ОБРАЩЕНИЯ]
    @Начало, @Конец;

-- 10. Причины обращений
exec dbo.[P_ОТЧЁТ_ПРИЧИНЫ_ОБРАЩЕНИЙ]
    @Начало, @Конец;
go
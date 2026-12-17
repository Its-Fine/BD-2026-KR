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


-- Открыт: редактируемый заказ; В работе: сумма зафиксирована; Закрыт: работы завершены.
-- Закрытие требует выполнения всех работ и полной оплаты. Ставка НДС передаётся явно.
-- Запчасть клиента имеет нулевую стоимость; выдача СТО одновременно добавляет строку заказа.
-- Внутренняя P_ДВИЖЕНИЕ_СКЛАДА не предназначена для прямого вызова из API.
-- Вызывать публичные процедуры вне внешней транзакции; при ошибке откат всей транзакции.

create or alter procedure dbo.[P_ИЗМЕНИТЬ_ЦЕНУ_РАБОТЫ]
    @Артикул INT,
    @Цена DECIMAL(12,2),
    @Дата DATE = null
as
begin
    set nocount on;
    set xact_abort on;
    begin try
        begin transaction;
        set @Дата = isnull(@Дата, cast(getdate() as DATE));
        if @Цена is null or @Цена < 0
            throw 50001, N'Недопустимая цена.', 1;
        if not exists (select 1 from dbo.[СПРАВОЧНИК_РАБОТ] with (updlock, holdlock) where [Артикул] = @Артикул)
            throw 50002, N'Артикул не найден.', 1;
        if exists (select 1 from dbo.[ЦЕНА_РАБОТЫ_ИСТОРИЯ] with (updlock, holdlock)
                   where [FK_Артикул_работы] = @Артикул and [Дата_начала_действия] >= @Дата)
            throw 50003, N'Новая дата должна быть позже всех существующих дат начала.', 1;
        update dbo.[ЦЕНА_РАБОТЫ_ИСТОРИЯ]
        set [Дата_окончания_действия] = dateadd(day, -1, @Дата)
        where [FK_Артикул_работы] = @Артикул
            and ([Дата_окончания_действия] is null or [Дата_окончания_действия] >= @Дата);
        insert dbo.[ЦЕНА_РАБОТЫ_ИСТОРИЯ] ([FK_Артикул_работы], [Цена_нормо_часа_без_НДС], [Дата_начала_действия], [Дата_окончания_действия])
        values (@Артикул, @Цена, @Дата, null);
        commit transaction;
    end try
    begin catch
        if xact_state() <> 0 rollback transaction;
        throw;
    end catch;
end;
go

create or alter procedure dbo.[P_ИЗМЕНИТЬ_ЦЕНУ_ЗАПЧАСТИ]
    @Артикул INT,
    @Цена DECIMAL(12,2),
    @Дата DATE = null
as
begin
    set nocount on;
    set xact_abort on;
    begin try
        begin transaction;
        set @Дата = isnull(@Дата, cast(getdate() as DATE));
        if @Цена is null or @Цена < 0
            throw 50001, N'Недопустимая цена.', 1;
        if not exists (select 1 from dbo.[НОМЕНКЛАТУРА_ЗАПЧАСТЕЙ] with (updlock, holdlock) where [Артикул] = @Артикул)
            throw 50002, N'Артикул не найден.', 1;
        if exists (select 1 from dbo.[ЦЕНА_ЗАПЧАСТИ_ИСТОРИЯ] with (updlock, holdlock)
                   where [FK_Артикул_запчасти] = @Артикул and [Дата_начала_действия] >= @Дата)
            throw 50003, N'Новая дата должна быть позже всех существующих дат начала.', 1;
        update dbo.[ЦЕНА_ЗАПЧАСТИ_ИСТОРИЯ]
        set [Дата_окончания_действия] = dateadd(day, -1, @Дата)
        where [FK_Артикул_запчасти] = @Артикул
            and ([Дата_окончания_действия] is null or [Дата_окончания_действия] >= @Дата);
        insert dbo.[ЦЕНА_ЗАПЧАСТИ_ИСТОРИЯ] ([FK_Артикул_запчасти], [Цена_без_НДС], [Дата_начала_действия], [Дата_окончания_действия])
        values (@Артикул, @Цена, @Дата, null);
        commit transaction;
    end try
    begin catch
        if xact_state() <> 0 rollback transaction;
        throw;
    end catch;
end;
go

create or alter procedure dbo.[P_СОЗДАТЬ_ЗАКАЗ_НАРЯД]
    @Клиент INT,
    @Гос_номер NVARCHAR(9),
    @Принимающий INT,
    @Организация INT,
    @Вид_ремонта INT,
    @Причина INT,
    @Способ_оплаты INT,
    @Пробег INT,
    @Срок_оплаты DATE = null,
    @ID_заказа INT = null output,
    @Плановая_дата_закрытия DATE = null
as
begin
    set nocount on;
    set xact_abort on;

    begin try
        begin transaction;

        declare
            @НДС BIT,
            @Старый_пробег INT,
            @Дата_оформления DATE = cast(getdate() as DATE);

        -- Проверка плановой даты закрытия
        if @Срок_оплаты is null throw 53104, N'Укажите срок оплаты.', 1;
        if @Плановая_дата_закрытия < @Дата_оформления
        begin
            throw 50100, N'Плановая дата закрытия не может быть раньше даты оформления.', 1;
        end;

        -- Проверка автомобиля и пробега
        select @Старый_пробег = [Пробег_последний]
        from dbo.[ТРАНСПОРТНОЕ_СРЕДСТВО]
            with (updlock, holdlock)
        where [Гос_номер] = @Гос_номер
            and [FK_ID_клиента] = @Клиент;

        if @Старый_пробег is null
            or @Пробег is null
            or @Пробег < @Старый_пробег
        begin
            throw 50004, N'Автомобиль не принадлежит клиенту или пробег неверен.', 1;
        end;

        -- Проверка принимающего сотрудника
        if not exists (
            select 1
            from dbo.[ПОЛЬЗОВАТЕЛЬ] p
            join dbo.[КАТЕГОРИЯ_ПОЛЬЗОВАТЕЛЯ] k
                on p.[FK_ID_категории] = k.[ID_категории]
            where p.[ID_пользователя] = @Принимающий
                and p.[Статус_учётной_записи] = N'Активна'
                and k.[Наименование] = N'Приёмщик заказов'
        )
        begin
            throw 50005, N'Принимающий сотрудник не найден или неактивен.', 1;
        end;

        -- Проверка организации
        select @НДС = [Плательщик_НДС]
        from dbo.[ОРГАНИЗАЦИЯ_СТО]
        where [ID_организации] = @Организация;

        if @НДС is null
        begin
            throw 50006, N'Организация не найдена.', 1;
        end;

        -- Создание заказ-наряда
        insert into dbo.[ЗАКАЗ_НАРЯД] (
            [FK_ID_клиента],
            [FK_Гос_номер],
            [FK_ID_пользователя_принимающего],
            [FK_ID_организации],
            [FK_ID_вида_ремонта],
            [FK_ID_причины],
            [FK_ID_способа_оплаты],
            [Дата_оформления],
            [Плановая_дата_закрытия],
            [Срок_оплаты],
            [Статус],
            [Пробег_на_дату_приёма],
            [Признак_начисления_НДС]
        )
        values (
            @Клиент,
            @Гос_номер,
            @Принимающий,
            @Организация,
            @Вид_ремонта,
            @Причина,
            @Способ_оплаты,
            @Дата_оформления,
            @Плановая_дата_закрытия,
            @Срок_оплаты,
            N'Открыт',
            @Пробег,
            @НДС
        );

        -- Получение ID созданного заказа
        set @ID_заказа = cast(scope_identity() as INT);

        -- Обновление пробега автомобиля
        update dbo.[ТРАНСПОРТНОЕ_СРЕДСТВО]
        set [Пробег_последний] = @Пробег
        where [Гос_номер] = @Гос_номер;

        commit transaction;
    end try

    begin catch
        if xact_state() <> 0
            rollback transaction;

        throw;
    end catch;
end;
go
go

create or alter procedure dbo.[P_ДОБАВИТЬ_РАБОТУ]
    @Заказ INT,
    @Артикул INT,
    @Исполнитель INT,
    @Часы DECIMAL(8,2),
    @Акция INT = null,
    @Надбавка INT = null
as
begin
    set nocount on;
    set xact_abort on;
    begin try
        begin transaction;
        if not exists (select 1 from dbo.[ЗАКАЗ_НАРЯД] with (updlock, holdlock)
            where [ID_заказ_наряда] = @Заказ and [Статус] = N'Открыт')
            throw 50007, N'Заказ отсутствует или уже оформлен.', 1;
        if @Часы is null or @Часы <= 0 throw 50008, N'Неверное количество часов.', 1;
        if not exists (select 1 from dbo.[ПОЛЬЗОВАТЕЛЬ] p
            join dbo.[КАТЕГОРИЯ_ПОЛЬЗОВАТЕЛЯ] k on p.[FK_ID_категории] = k.[ID_категории]
            where p.[ID_пользователя] = @Исполнитель and p.[Статус_учётной_записи] = N'Активна'
            and k.[Наименование] = N'Механик')
            throw 50009, N'Исполнитель не найден или неактивен.', 1;
        declare @Дата DATE = cast(getdate() as DATE), @Цена DECIMAL(12,2), @Число INT,
            @Скидка DECIMAL(5,2) = 0, @Процент_надбавки DECIMAL(5,2) = 0,
            @База DECIMAL(12,2), @Сумма_скидки DECIMAL(12,2);
        select @Цена = max([Цена_нормо_часа_без_НДС]), @Число = count(*)
        from dbo.[ЦЕНА_РАБОТЫ_ИСТОРИЯ] where [FK_Артикул_работы] = @Артикул
            and [Дата_начала_действия] <= @Дата and ([Дата_окончания_действия] is null or [Дата_окончания_действия] >= @Дата);
        if @Число <> 1 throw 50010, N'Не найдена единственная действующая цена.', 1;
        if @Акция is not null
        begin
            set @Скидка = null;
            select @Скидка = [Процент_скидки] from dbo.[АКЦИЯ_НА_РАБОТЫ]
            where [ID_акции] = @Акция and [Активна] = 1 and [Дата_начала] <= @Дата
                and ([Дата_окончания] is null or [Дата_окончания] >= @Дата);
            if @Скидка is null throw 50011, N'Акция не действует.', 1;
        end;
        if @Надбавка is not null
        begin
            set @Процент_надбавки = null;
            select @Процент_надбавки = [Процент_надбавки] from dbo.[НАДБАВКА] where [ID_надбавки] = @Надбавка;
            if @Процент_надбавки is null throw 50012, N'Надбавка не найдена.', 1;
        end;
        set @База = round(@Часы * @Цена * (1 + @Процент_надбавки / 100.0), 2);
        set @Сумма_скидки = round(@База * @Скидка / 100.0, 2);
        insert dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ] ([FK_ID_заказ_наряда], [FK_Артикул], [FK_ID_пользователя_исполнителя],
            [Количество_нормо_часов], [Цена_нормо_часа_на_момент_оформления], [FK_ID_акции], [Скидка_процент_снимок],
            [Сумма_скидки], [FK_ID_надбавки], [Надбавка_процент_снимок], [Итоговая_сумма_без_НДС])
        values (@Заказ, @Артикул, @Исполнитель, @Часы, @Цена, @Акция, @Скидка, @Сумма_скидки,
            @Надбавка, @Процент_надбавки, @База - @Сумма_скидки);
        commit transaction;
    end try
    begin catch
        if xact_state() <> 0 rollback transaction;
        throw;
    end catch;
end;
go

create or alter procedure dbo.[P_ДВИЖЕНИЕ_СКЛАДА]
    @Артикул INT,
    @Количество INT,
    @Пользователь INT,
    @Тип NVARCHAR(30),
    @Заказ INT = null,
    @Примечание NVARCHAR(500) = null
as
begin
    set nocount on;
    set xact_abort on;
    if @@trancount = 0 throw 50013, N'Внутренняя процедура требует транзакцию.', 1;
    if @Количество is null or @Количество <= 0 or @Тип is null
        or @Тип not in (N'Поступление', N'Выдача', N'Корректировка', N'Корректировка расход')
        throw 50014, N'Недопустимое движение.', 1;
    if not exists (select 1 from dbo.[НОМЕНКЛАТУРА_ЗАПЧАСТЕЙ] with (updlock, holdlock) where [Артикул] = @Артикул)
        throw 50015, N'Запчасть не найдена.', 1;
    if not exists (select 1 from dbo.[ПОЛЬЗОВАТЕЛЬ] where [ID_пользователя] = @Пользователь and [Статус_учётной_записи] = N'Активна')
        throw 50016, N'Ответственный неактивен или отсутствует.', 1;
    if not exists (select 1 from dbo.[ОСТАТОК_НА_СКЛАДЕ] with (updlock, holdlock) where [FK_Артикул] = @Артикул)
        insert dbo.[ОСТАТОК_НА_СКЛАДЕ] ([FK_Артикул], [Количество_в_наличии]) values (@Артикул, 0);
    declare @Изменение INT = case when @Тип in (N'Выдача', N'Корректировка расход') then -@Количество else @Количество end;
    update dbo.[ОСТАТОК_НА_СКЛАДЕ]
    set [Количество_в_наличии] = [Количество_в_наличии] + @Изменение, [Дата_обновления] = sysdatetime()
    where [FK_Артикул] = @Артикул and [Количество_в_наличии] + @Изменение >= 0;
    if @@rowcount = 0 throw 50017, N'Недостаточно запчастей на складе.', 1;
    insert dbo.[ДВИЖЕНИЕ_СКЛАДА] ([FK_Артикул], [Тип_движения], [Количество], [FK_ID_заказ_наряда], [FK_ID_пользователя], [Примечание])
    values (@Артикул, @Тип, @Количество, @Заказ, @Пользователь, @Примечание);
end;
go

create or alter procedure dbo.[P_ПОСТУПЛЕНИЕ_НА_СКЛАД]
    @Артикул INT,
    @Количество INT,
    @Пользователь INT,
    @Примечание NVARCHAR(500) = null
as
begin
    set nocount on;
    set xact_abort on;
    begin try
        begin transaction;
        exec dbo.[P_ДВИЖЕНИЕ_СКЛАДА] @Артикул, @Количество, @Пользователь, N'Поступление', null, @Примечание;
        commit transaction;
    end try
    begin catch
        if xact_state() <> 0 rollback transaction;
        throw;
    end catch;
end;
go

create or alter procedure dbo.[P_КОРРЕКТИРОВКА_СКЛАДА]
    @Артикул INT,
    @Количество INT,
    @Пользователь INT,
    @Уменьшение BIT = 0,
    @Примечание NVARCHAR(500) = null
as
begin
    set nocount on;
    set xact_abort on;
    begin try
        begin transaction;
        declare @Тип NVARCHAR(30) = case when @Уменьшение = 1 then N'Корректировка расход' else N'Корректировка' end;
        exec dbo.[P_ДВИЖЕНИЕ_СКЛАДА] @Артикул, @Количество, @Пользователь, @Тип, null, @Примечание;
        commit transaction;
    end try
    begin catch
        if xact_state() <> 0 rollback transaction;
        throw;
    end catch;
end;
go

create or alter procedure dbo.[P_ДОБАВИТЬ_ЗАПЧАСТЬ]
    @Заказ INT,
    @Артикул INT,
    @Количество INT,
    @Пользователь INT,
    @Источник NVARCHAR(50) = N'СТО',
    @Акция INT = null
as
begin
    set nocount on;
    set xact_abort on;
    begin try
        begin transaction;
        if not exists (select 1 from dbo.[ЗАКАЗ_НАРЯД] with (updlock, holdlock)
            where [ID_заказ_наряда] = @Заказ and [Статус] = N'Открыт')
            throw 50007, N'Заказ отсутствует или уже оформлен.', 1;
        if @Количество is null or @Количество <= 0 or @Источник is null or @Источник not in (N'СТО', N'Клиент', N'Поставщик')
            throw 50018, N'Недопустимое количество или источник детали.', 1;
        declare @Дата DATE = cast(getdate() as DATE), @Цена DECIMAL(12,2) = 0, @Число INT,
            @Скидка INT = 0, @Сумма_скидки DECIMAL(12,2);
        if @Источник in (N'СТО', N'Поставщик')
        begin
            select @Цена = max([Цена_без_НДС]), @Число = count(*)
            from dbo.[ЦЕНА_ЗАПЧАСТИ_ИСТОРИЯ] where [FK_Артикул_запчасти] = @Артикул
                and [Дата_начала_действия] <= @Дата and ([Дата_окончания_действия] is null or [Дата_окончания_действия] >= @Дата);
            if @Число <> 1 throw 50019, N'Не найдена единственная действующая цена.', 1;
            if @Акция is not null
            begin
                set @Скидка = null;
                select @Скидка = [Процент_скидки] from dbo.[АКЦИЯ_НА_ЗАПЧАСТИ]
                where [ID_акции] = @Акция and [Активна] = 1 and [Дата_начала] <= @Дата
                    and ([Дата_окончания] is null or [Дата_окончания] >= @Дата);
                if @Скидка is null throw 50020, N'Акция не действует.', 1;
            end;
            if @Источник = N'СТО'
                exec dbo.[P_ДВИЖЕНИЕ_СКЛАДА] @Артикул, @Количество, @Пользователь, N'Выдача', @Заказ;
        end
        else if @Акция is not null throw 50021, N'Акция не применяется к детали клиента.', 1;
        set @Сумма_скидки = round(@Количество * @Цена * @Скидка / 100.0, 2);
        insert dbo.[ЗАПЧАСТЬ_В_ЗАКАЗ_НАРЯДЕ] ([FK_ID_заказ_наряда], [FK_Артикул], [Количество],
            [Цена_за_единицу_на_момент_оформления], [Источник_детали], [Скидка_процент_снимок],
            [Сумма_скидки], [Сумма_без_НДС], [FK_ID_акции])
        values (@Заказ, @Артикул, @Количество, @Цена, @Источник, @Скидка, @Сумма_скидки,
            @Количество * @Цена - @Сумма_скидки, @Акция);
        commit transaction;
    end try
    begin catch
        if xact_state() <> 0 rollback transaction;
        throw;
    end catch;
end;
go

create or alter procedure dbo.[P_ВЫДАЧА_СО_СКЛАДА]
    @Заказ INT,
    @Артикул INT,
    @Количество INT,
    @Пользователь INT,
    @Акция INT = null
as
begin
    set nocount on;
    set xact_abort on;
    -- Выдача всегда создаёт строку заказа, чтобы исключить двойное списание.
    exec dbo.[P_ДОБАВИТЬ_ЗАПЧАСТЬ] @Заказ, @Артикул, @Количество, @Пользователь, N'СТО', @Акция;
end;
go

create or alter procedure dbo.[P_ОФОРМИТЬ_ЗАКАЗ_НАРЯД]
    @Заказ INT,
    @Ставка_НДС DECIMAL(5,2)
as
begin
    set nocount on;
    set xact_abort on;
    begin try
        begin transaction;
        if not exists (select 1 from dbo.[ЗАКАЗ_НАРЯД] with (updlock, holdlock)
            where [ID_заказ_наряда] = @Заказ and [Статус] = N'Открыт')
            throw 50007, N'Заказ отсутствует или уже оформлен.', 1;
        if @Ставка_НДС is null or @Ставка_НДС not between 0 and 100
            throw 50022, N'Неверная ставка НДС.', 1;
        if not exists (select 1 from dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ] where [FK_ID_заказ_наряда] = @Заказ)
            and not exists (select 1 from dbo.[ЗАПЧАСТЬ_В_ЗАКАЗ_НАРЯДЕ] where [FK_ID_заказ_наряда] = @Заказ)
            throw 50023, N'Нельзя оформить пустой заказ.', 1;
        declare @Сумма DECIMAL(12,2), @НДС DECIMAL(12,2);
        ;with [Строки] as (
            select [Итоговая_сумма_без_НДС] as [Сумма] from dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ] where [FK_ID_заказ_наряда] = @Заказ
            union all
            select [Сумма_без_НДС] from dbo.[ЗАПЧАСТЬ_В_ЗАКАЗ_НАРЯДЕ] where [FK_ID_заказ_наряда] = @Заказ
        )
        select @Сумма = isnull(sum([Сумма]), 0) from [Строки];
        select @НДС = case when [Признак_начисления_НДС] = 1 then round(@Сумма * @Ставка_НДС / 100.0, 2) else 0 end
        from dbo.[ЗАКАЗ_НАРЯД] where [ID_заказ_наряда] = @Заказ;
        update dbo.[ЗАКАЗ_НАРЯД]
        set [Сумма_без_НДС] = @Сумма, [НДС] = @НДС, [Общая_сумма_с_НДС] = @Сумма + @НДС,
            [Статус] = N'В работе'
        where [ID_заказ_наряда] = @Заказ;
        commit transaction;
    end try
    begin catch
        if xact_state() <> 0 rollback transaction;
        throw;
    end catch;
end;
go

create or alter procedure dbo.[P_ОПЛАТИТЬ_ЗАКАЗ]
    @Заказ INT,
    @Сумма DECIMAL(12,2)
as
begin
    set nocount on;
    set xact_abort on;
    begin try
        begin transaction;
        declare @Итого DECIMAL(12,2), @Способ INT;
        select @Итого = [Общая_сумма_с_НДС], @Способ = [FK_ID_способа_оплаты]
        from dbo.[ЗАКАЗ_НАРЯД] with (updlock, holdlock)
        where [ID_заказ_наряда] = @Заказ and [Статус] in (N'В работе', N'Выполнен');
        if @Итого is null or @Сумма is null or @Сумма <> @Итого
            throw 50024, N'Заказ не оформлен или сумма не совпадает с итогом.', 1;
        if exists (select 1 from dbo.[ОПЛАТА] with (updlock, holdlock) where [FK_ID_заказ_наряда] = @Заказ and [Статус_оплаты] = N'Оплачено')
            throw 50025, N'Заказ уже оплачен.', 1;
        update dbo.[ОПЛАТА] set [FK_ID_способа_оплаты] = @Способ, [Дата_оплаты] = sysdatetime(), [Сумма] = @Сумма, [Статус_оплаты] = N'Оплачено'
        where [FK_ID_заказ_наряда] = @Заказ;
        if @@rowcount = 0
            insert dbo.[ОПЛАТА] ([FK_ID_заказ_наряда], [FK_ID_способа_оплаты], [Дата_оплаты], [Сумма], [Статус_оплаты])
            values (@Заказ, @Способ, sysdatetime(), @Сумма, N'Оплачено');
        commit transaction;
    end try
    begin catch
        if xact_state() <> 0 rollback transaction;
        throw;
    end catch;
end;
go

create or alter procedure dbo.[P_ЗАКРЫТЬ_ЗАКАЗ]
    @Заказ INT
as
begin
    set nocount on;
    set xact_abort on;
    begin try
        begin transaction;
        update dbo.[ЗАКАЗ_НАРЯД] with (updlock)
        set [Статус] = N'Закрыт', [Дата_закрытия] = cast(getdate() as DATE)
        where [ID_заказ_наряда] = @Заказ and [Статус] = N'Выполнен';
        if @@rowcount = 0 throw 50026, N'Закрыть можно только выполненный заказ.', 1;
        commit transaction;
    end try
    begin catch
        if xact_state() <> 0 rollback transaction;
        throw;
    end catch;
end;
go

create or alter procedure dbo.[P_ЗАВЕРШИТЬ_РАБОТЫ] @Заказ int
as
begin
    set nocount on;
    update dbo.[ЗАКАЗ_НАРЯД] set [Статус] = N'Выполнен'
    where [ID_заказ_наряда] = @Заказ and [Статус] = N'В работе';
    if @@rowcount = 0 throw 53105, N'Заказ должен быть в работе.', 1;
end;
go

create or alter procedure dbo.[P_ОТМЕНИТЬ_ЗАКАЗ] @Заказ int
as
begin
    set nocount on;
    update dbo.[ЗАКАЗ_НАРЯД] set [Статус] = N'Отменён'
    where [ID_заказ_наряда] = @Заказ and [Статус] = N'Открыт';
    if @@rowcount = 0 throw 53106, N'Отменить можно только открытый заказ.', 1;
end;
go

create or alter procedure dbo.[P_ДЕАКТИВИРОВАТЬ_КЛИЕНТОВ]
as
begin
    set nocount on;
    declare @Порог date = dateadd(year, -2, cast(getdate() as date));
    update p set [Статус_учётной_записи] = N'Неактивна'
    from dbo.[ПОЛЬЗОВАТЕЛЬ] p
    join dbo.[КЛИЕНТ] c on c.[FK_ID_пользователя] = p.[ID_пользователя]
    where p.[Статус_учётной_записи] = N'Активна' and p.[Дата_регистрации] < @Порог
        and not exists (select 1 from dbo.[ЗАКАЗ_НАРЯД] z
            where z.[FK_ID_клиента] = c.[ID_клиента] and z.[Дата_оформления] >= @Порог
                and z.[Статус] <> N'Отменён');
end;
go

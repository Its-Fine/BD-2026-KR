use [BD-2026-KR];
go

-- Дополнение к 01 и 05. Повторный запуск сохраняет заявки.
if object_id(N'dbo.[ЗАЯВКА_НА_РЕМОНТ]', N'U') is null
begin
    create table dbo.[ЗАЯВКА_НА_РЕМОНТ] (
        [ID_заявки] int identity primary key,
        [FK_ID_клиента] int not null references dbo.[КЛИЕНТ] ([ID_клиента]),
        [FK_Гос_номер] nvarchar(9) not null references dbo.[ТРАНСПОРТНОЕ_СРЕДСТВО] ([Гос_номер]),
        [FK_ID_организации] int not null references dbo.[ОРГАНИЗАЦИЯ_СТО] ([ID_организации]),
        [FK_ID_причины] int not null references dbo.[ПРИЧИНА_ОБРАЩЕНИЯ] ([ID_причины]),
        [FK_ID_способа_оплаты] int not null references dbo.[СПОСОБ_ОПЛАТЫ] ([ID_способа_оплаты]),
        [Описание] nvarchar(1000) not null check (len(trim([Описание])) > 0),
        [Создана] datetime2(0) not null default sysdatetime(),
        [Желаемая_дата] date null,
        [Статус] nvarchar(20) not null default N'Новая',
        [Причина_отказа] nvarchar(500) null,
        [FK_ID_заказ_наряда] int null references dbo.[ЗАКАЗ_НАРЯД] ([ID_заказ_наряда]),
        check ([Желаемая_дата] is null or [Желаемая_дата] >= cast([Создана] as date)),
        check (
            ([Статус] = N'Принята' and [FK_ID_заказ_наряда] is not null and [Причина_отказа] is null)
            or ([Статус] in (N'Новая', N'Отменена') and [FK_ID_заказ_наряда] is null and [Причина_отказа] is null)
            or ([Статус] = N'Отклонена' and [FK_ID_заказ_наряда] is null
                and [Причина_отказа] is not null and len(trim([Причина_отказа])) > 0)
        )
    );
    create index [IX_Заявки_клиента] on dbo.[ЗАЯВКА_НА_РЕМОНТ] ([FK_ID_клиента], [ID_заявки]);
end;
go

create or alter procedure dbo.[P_ПРИНЯТЬ_ЗАЯВКУ]
    @Заявка int, @Принимающий int, @Вид_ремонта int, @Пробег int,
    @Плановая_дата_закрытия date = null, @Срок_оплаты date = null,
    @ID_заказа int output
as
begin
    set nocount on;
    set xact_abort on;
    begin try
        begin transaction;
        declare @Клиент int, @Номер nvarchar(9), @СТО int, @Причина int, @Оплата int;
        select @Клиент = [FK_ID_клиента], @Номер = [FK_Гос_номер], @СТО = [FK_ID_организации],
            @Причина = [FK_ID_причины], @Оплата = [FK_ID_способа_оплаты]
        from dbo.[ЗАЯВКА_НА_РЕМОНТ] with (updlock, holdlock)
        where [ID_заявки] = @Заявка and [Статус] = N'Новая';

        if @Клиент is null throw 53001, N'Заявка уже обработана или не найдена.', 1;

        exec dbo.[P_СОЗДАТЬ_ЗАКАЗ_НАРЯД]
            @Клиент = @Клиент, @Гос_номер = @Номер, @Принимающий = @Принимающий,
            @Организация = @СТО, @Вид_ремонта = @Вид_ремонта, @Причина = @Причина,
            @Способ_оплаты = @Оплата, @Пробег = @Пробег, @Срок_оплаты = @Срок_оплаты,
            @Плановая_дата_закрытия = @Плановая_дата_закрытия, @ID_заказа = @ID_заказа output;

        update dbo.[ЗАЯВКА_НА_РЕМОНТ]
        set [Статус] = N'Принята', [FK_ID_заказ_наряда] = @ID_заказа
        where [ID_заявки] = @Заявка;
        commit transaction;
    end try
    begin catch
        if xact_state() <> 0 rollback transaction;
        throw;
    end catch;
end;
go

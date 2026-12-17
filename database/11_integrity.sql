use [BD-2026-KR];
go
set xact_abort on;
set ansi_nulls on;
set quoted_identifier on;
set ansi_padding on;
set ansi_warnings on;
set arithabort on;
set concat_null_yields_null on;
set numeric_roundabort off;
begin transaction;

-- Заменяем только старые списки значений, включая автоматически названные check.
declare @ddl nvarchar(max) = N'';
select @ddl += N'alter table dbo.' + quotename(object_name(parent_object_id))
    + N' drop constraint ' + quotename(name) + N';'
from sys.check_constraints
where (parent_object_id = object_id(N'dbo.ЗАКАЗ_НАРЯД')
    and definition like N'%Открыт%' and definition like N'%Отменён%' and definition not like N'%Выполнен%')
    or (parent_object_id = object_id(N'dbo.ЗАПЧАСТЬ_В_ЗАКАЗ_НАРЯДЕ')
    and definition like N'%СТО%' and definition like N'%Клиент%' and definition not like N'%Поставщик%');
exec sys.sp_executesql @ddl;

if object_id(N'dbo.CK_Статусы_наряда') is null
    alter table dbo.[ЗАКАЗ_НАРЯД] add constraint [CK_Статусы_наряда]
        check ([Статус] in (N'Открыт', N'В работе', N'Выполнен', N'Закрыт', N'Отменён'));
if object_id(N'dbo.CK_Источники_деталей') is null
    alter table dbo.[ЗАПЧАСТЬ_В_ЗАКАЗ_НАРЯДЕ] add constraint [CK_Источники_деталей]
        check ([Источник_детали] in (N'СТО', N'Клиент', N'Поставщик'));
if object_id(N'dbo.CK_Срок_обязателен') is null
    alter table dbo.[ЗАКАЗ_НАРЯД] add constraint [CK_Срок_обязателен]
        check ([Срок_оплаты] is not null and [Дата_оформления] <= cast(getdate() as date));
if object_id(N'dbo.CK_Адрес_клиента') is null
    alter table dbo.[КЛИЕНТ] add constraint [CK_Адрес_клиента]
        check ([Адрес] is not null and len(trim([Адрес])) > 0);
if object_id(N'dbo.CK_Год_ТС') is null
    alter table dbo.[ТРАНСПОРТНОЕ_СРЕДСТВО] add constraint [CK_Год_ТС] check ([Год_выпуска] > 1950);
if object_id(N'dbo.CK_Лимит_надбавки') is null
    alter table dbo.[НАДБАВКА] add constraint [CK_Лимит_надбавки] check ([Процент_надбавки] <= 100);
if object_id(N'dbo.CK_Лимит_снимка') is null
    alter table dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ] add constraint [CK_Лимит_снимка] check ([Надбавка_процент_снимок] <= 100);
if object_id(N'dbo.UQ_Название_СТО') is null
    alter table dbo.[ОРГАНИЗАЦИЯ_СТО] add constraint [UQ_Название_СТО] unique ([Название]);
if not exists (select 1 from sys.indexes where object_id = object_id(N'dbo.КЛИЕНТ') and name = N'UX_Клиент_ИНН')
    create unique index [UX_Клиент_ИНН] on dbo.[КЛИЕНТ] ([ИНН_ЕДРПОУ]) where [ИНН_ЕДРПОУ] is not null;

if object_id(N'dbo.ЗАЯВКА_ПОСТАВЩИКУ') is null
begin
    create table dbo.[ЗАЯВКА_ПОСТАВЩИКУ] (
        [ID_заявки] int identity primary key,
        [FK_Артикул] int not null references dbo.[НОМЕНКЛАТУРА_ЗАПЧАСТЕЙ] ([Артикул]),
        [Поставщик] nvarchar(100) not null check (len(trim([Поставщик])) > 0),
        [Количество] int not null check ([Количество] > 0),
        [Создана] datetime2(0) not null default sysdatetime()
    );
    create index [IX_Заявки_Артикул] on dbo.[ЗАЯВКА_ПОСТАВЩИКУ] ([FK_Артикул]);
end;
commit transaction;
go

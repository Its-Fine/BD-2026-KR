use [BD-2026-KR];
go
-- Тестовый пользователь существует только во временной базе интеграционного теста.
if db_name() not like N'sto[_]test[_]%' throw 53310, N'Нужна временная база.', 1;
create user [test_bridge] without login;
alter role [sto_api] add member [test_bridge];
declare @customer int, @client int, @total int;
select top (1) @customer = c.[FK_ID_пользователя], @client = c.[ID_клиента]
from dbo.[КЛИЕНТ] c join dbo.[V_ПРОФИЛЬ_API] p on p.id = c.[FK_ID_пользователя]
join dbo.[ЗАКАЗ_НАРЯД] z on z.[FK_ID_клиента] = c.[ID_клиента];
select @total = count(*) from dbo.[ЗАКАЗ_НАРЯД] where [FK_ID_клиента] = @client;
declare @orders table (id int, createdDate varchar(10), customer nvarchar(300), plate nvarchar(20),
    make nvarchar(100), model nvarchar(100), repair nvarchar(100), status nvarchar(30), amount decimal(12,2));
execute as user = N'test_bridge';
if isnull(has_perms_by_name(N'dbo.ПОЛЬЗОВАТЕЛЬ','OBJECT','SELECT'),0) = 1
    or isnull(has_perms_by_name(N'dbo.ЗАКАЗ_НАРЯД','OBJECT','UPDATE'),0) = 1
    or isnull(has_perms_by_name(N'dbo.P_ЗАКРЫТЬ_ЗАКАЗ','OBJECT','EXECUTE'),0) = 1
    throw 53311, N'Избыточные права API.', 1;
insert @orders exec api.[ЖУРНАЛ] @customer, 100, 0;
begin try
    exec api.[УЧЁТНЫЕ_ЗАПИСИ] @customer;
    throw 53312, N'Заказчику доступны пользователи.', 1;
end try
begin catch
    if error_number() <> 53300 throw;
end catch;
revert;
if @total = 0 or @total <> (select count(*) from @orders) or exists (
    select 1 from @orders o join dbo.[ЗАКАЗ_НАРЯД] z on z.[ID_заказ_наряда] = o.id
    where z.[FK_ID_клиента] <> @client
) throw 53313, N'Ошибка фильтра заказов.', 1;
go

use [BD-2026-KR];
go
-- Проверяем разрешения без записи данных. Требуется учебное наполнение.
declare @Клиент int, @Имя sysname, @Механик int, @Число int, @Ошибка bit;
select top (1) @Клиент = z.[FK_ID_клиента], @Имя = concat(N'sto_id_', c.[FK_ID_пользователя])
from dbo.[ЗАКАЗ_НАРЯД] z join dbo.[КЛИЕНТ] c on c.[ID_клиента] = z.[FK_ID_клиента]
join dbo.[V_ПОЛЬЗОВАТЕЛИ] p on p.[ID_пользователя] = c.[FK_ID_пользователя]
where p.[Статус_учётной_записи] = N'Активна';
select @Число = count(*) from dbo.[ЗАКАЗ_НАРЯД] where [FK_ID_клиента] = @Клиент;
execute as user = @Имя;
select @Ошибка = case when count(*) = @Число and min([FK_ID_клиента]) = @Клиент and max([FK_ID_клиента]) = @Клиент
    and isnull(has_perms_by_name(N'dbo.V_ЗАКАЗ_НАРЯДЫ','OBJECT','SELECT'),0) = 0 then 0 else 1 end
from dbo.[V_МОИ_НАРЯДЫ];
revert;
if @Ошибка = 1 throw 53200, N'Ошибка доступа заказчика.', 1;

select top (1) @Механик = p.[ID_пользователя] from dbo.[V_ПОЛЬЗОВАТЕЛИ] p
join dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ] r on r.[FK_ID_пользователя_исполнителя] = p.[ID_пользователя]
where p.[Категория] = N'Механик' and p.[Статус_учётной_записи] = N'Активна';
set @Имя = concat(N'sto_id_', @Механик);
select @Число = count(*) from dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ] where [FK_ID_пользователя_исполнителя] = @Механик;
execute as user = @Имя;
select @Ошибка = case when count(*) = @Число and has_perms_by_name(N'dbo.P_МОЯ_РАБОТА','OBJECT','EXECUTE') = 1
    and isnull(has_perms_by_name(N'dbo.P_ОПЛАТИТЬ_ЗАКАЗ','OBJECT','EXECUTE'),0) = 0 then 0 else 1 end
from dbo.[V_МОИ_РАБОТЫ];
revert;
if @Ошибка = 1 throw 53201, N'Ошибка доступа механика.', 1;

execute as user = N'sto_Приёмщик заказов';
set @Ошибка = case when has_perms_by_name(N'dbo.P_СОЗДАТЬ_ЗАКАЗ_НАРЯД','OBJECT','EXECUTE') = 1
    and isnull(has_perms_by_name(N'dbo.P_ПРИНЯТЬ_ЗАЯВКУ','OBJECT','EXECUTE'),0) = 0
    and isnull(has_perms_by_name(N'dbo.P_ЗАКРЫТЬ_ЗАКАЗ','OBJECT','EXECUTE'),0) = 0 then 0 else 1 end;
revert;
if @Ошибка = 1 throw 53202, N'Ошибка прав для роли «Приёмщик заказов».', 1;

execute as user = N'sto_Бухгалтер';
set @Ошибка = case when has_perms_by_name(N'dbo.P_ЗАКРЫТЬ_ЗАКАЗ','OBJECT','EXECUTE') = 1
    and isnull(has_perms_by_name(N'dbo.ЗАЯВКА_ПОСТАВЩИКУ','OBJECT','DELETE'),0) = 0 then 0 else 1 end;
revert;
if @Ошибка = 1 throw 53203, N'Ошибка прав для роли «Бухгалтер».', 1;

execute as user = N'sto_Кладовщик';
set @Ошибка = case when has_perms_by_name(N'dbo.P_ВЫДАЧА_СО_СКЛАДА','OBJECT','EXECUTE') = 1
    and isnull(has_perms_by_name(N'dbo.P_ДОБАВИТЬ_ЗАПЧАСТЬ','OBJECT','EXECUTE'),0) = 0
    and has_perms_by_name(N'dbo.ЗАЯВКА_ПОСТАВЩИКУ','OBJECT','DELETE') = 1
    and isnull(has_perms_by_name(N'dbo.P_ОПЛАТИТЬ_ЗАКАЗ','OBJECT','EXECUTE'),0) = 0 then 0 else 1 end;
revert;
if @Ошибка = 1 throw 53204, N'Ошибка прав для роли «Кладовщик».', 1;

execute as user = N'sto_Начальник СТО';
set @Ошибка = case when has_perms_by_name(N'dbo.P_ОТЧЁТ_ВЫРУЧКА','OBJECT','EXECUTE') = 1
    and isnull(has_perms_by_name(N'dbo.ЗАКАЗ_НАРЯД','OBJECT','UPDATE'),0) = 0 then 0 else 1 end;
revert;
if @Ошибка = 1 throw 53205, N'Ошибка прав для роли «Начальник СТО».', 1;

execute as user = N'sto_Администратор системы';
set @Ошибка = case when has_perms_by_name(N'dbo.V_ПОЛЬЗОВАТЕЛИ','OBJECT','SELECT') = 1
    and isnull(has_perms_by_name(N'dbo.ЗАКАЗ_НАРЯД','OBJECT','UPDATE'),0) = 0 then 0 else 1 end;
revert;
if @Ошибка = 1 throw 53206, N'Ошибка прав для роли «Администратор системы».', 1;
select N'Проверены семь категорий' as [Результат];
go

use [BD-2026-KR];
go
-- Для персонального доступа имя пользователя БД имеет формат sto_id_<ID пользователя>.
create or alter view dbo.[V_МОИ_НАРЯДЫ] as
select z.* from dbo.[V_ЗАКАЗ_НАРЯДЫ] z
join dbo.[КЛИЕНТ] k on k.[ID_клиента] = z.[FK_ID_клиента]
join dbo.[V_ПОЛЬЗОВАТЕЛИ] p on p.[ID_пользователя] = k.[FK_ID_пользователя]
where user_name() = concat(N'sto_id_', p.[ID_пользователя])
    and p.[Категория] = N'Заказчик' and p.[Статус_учётной_записи] = N'Активна';
go
create or alter view dbo.[V_РАБОТЫ_ЗАКАЗЧИКА] as
select r.* from dbo.[V_РАБОТЫ_В_ЗАКАЗАХ] r join dbo.[V_МОИ_НАРЯДЫ] z
on z.[ID_заказ_наряда] = r.[FK_ID_заказ_наряда];
go
create or alter view dbo.[V_ДЕТАЛИ_ЗАКАЗЧИКА] as
select r.* from dbo.[V_ЗАПЧАСТИ_В_ЗАКАЗАХ] r join dbo.[V_МОИ_НАРЯДЫ] z
on z.[ID_заказ_наряда] = r.[FK_ID_заказ_наряда];
go
create or alter view dbo.[V_МОИ_РАБОТЫ] as
select r.[ID_строки], r.[FK_ID_заказ_наряда], r.[Артикул], r.[Наименование_работы],
    r.[Исполнитель], r.[Количество_нормо_часов], f.[Фактические_часы] from dbo.[V_РАБОТЫ_В_ЗАКАЗАХ] r
join dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ] w on w.[ID_строки] = r.[ID_строки]
join dbo.[V_ПОЛЬЗОВАТЕЛИ] p on p.[ID_пользователя] = w.[FK_ID_пользователя_исполнителя]
left join dbo.[ВЫПОЛНЕНИЕ_РАБОТЫ] f on f.[FK_ID_строки] = r.[ID_строки]
where user_name() = concat(N'sto_id_', p.[ID_пользователя])
    and p.[Категория] = N'Механик' and p.[Статус_учётной_записи] = N'Активна';
go
create or alter procedure dbo.[P_МОЯ_РАБОТА] @Заказ int, @Строка int, @Часы decimal(8,2)
as
begin
    if not exists (select 1 from dbo.[V_МОИ_РАБОТЫ] where [ID_строки] = @Строка and [FK_ID_заказ_наряда] = @Заказ)
        throw 53107, N'Работа не назначена.', 1;
    declare @id int = convert(int, substring(user_name(), 8, 10));
    exec dbo.[P_ОТМЕТИТЬ_ВЫПОЛНЕНИЕ] @Заказ, @Строка, @id, @Часы;
end;
go
create or alter procedure dbo.[P_МОЯ_ДЕТАЛЬ] @Заказ int, @Артикул int, @Количество int
as
begin
    if not exists (select 1 from dbo.[V_МОИ_РАБОТЫ] where [FK_ID_заказ_наряда] = @Заказ)
        throw 53108, N'Наряд не назначен.', 1;
    declare @id int = convert(int, substring(user_name(), 8, 10));
    exec dbo.[P_ДОБАВИТЬ_ЗАПЧАСТЬ] @Заказ, @Артикул, @Количество, @id;
end;
go

if database_principal_id(N'Приёмщик заказов') is null create role [Приёмщик заказов] authorization dbo;
grant select on dbo.[V_ЗАКАЗ_НАРЯДЫ] to [Приёмщик заказов];
grant select on dbo.[V_РАБОТЫ_В_ЗАКАЗАХ] to [Приёмщик заказов];
grant select on dbo.[V_ЗАПЧАСТИ_В_ЗАКАЗАХ] to [Приёмщик заказов];
grant select on dbo.[V_КЛИЕНТЫ] to [Приёмщик заказов];
grant select on dbo.[V_ТРАНСПОРТНЫЕ_СРЕДСТВА] to [Приёмщик заказов];
grant select on dbo.[V_АКТУАЛЬНЫЕ_ЦЕНЫ_РАБОТ] to [Приёмщик заказов];
grant execute on dbo.[P_СОЗДАТЬ_ЗАКАЗ_НАРЯД] to [Приёмщик заказов];
grant execute on dbo.[P_ДОБАВИТЬ_РАБОТУ] to [Приёмщик заказов];
grant execute on dbo.[P_ОТМЕНИТЬ_ЗАКАЗ] to [Приёмщик заказов];
revoke execute on dbo.[P_ПРИНЯТЬ_ЗАЯВКУ] from [Приёмщик заказов];
grant execute on dbo.[P_ОТЧЁТ_НЕАКТИВНЫЕ_КЛИЕНТЫ] to [Приёмщик заказов];
grant execute on dbo.[P_ОТЧЁТ_ПРИЧИНЫ_ОБРАЩЕНИЙ] to [Приёмщик заказов];
if database_principal_id(N'sto_Приёмщик заказов') is null create user [sto_Приёмщик заказов] without login;
if is_rolemember(N'Приёмщик заказов', N'sto_Приёмщик заказов') = 0 alter role [Приёмщик заказов] add member [sto_Приёмщик заказов];
go

if database_principal_id(N'Механик') is null create role [Механик] authorization dbo;
grant select on dbo.[V_МОИ_РАБОТЫ] to [Механик];
grant select on dbo.[V_СКЛАД] to [Механик];
grant execute on dbo.[P_МОЯ_РАБОТА] to [Механик];
grant execute on dbo.[P_МОЯ_ДЕТАЛЬ] to [Механик];
go

if database_principal_id(N'Бухгалтер') is null create role [Бухгалтер] authorization dbo;
grant select on dbo.[V_ЗАКАЗ_НАРЯДЫ] to [Бухгалтер];
grant select on dbo.[V_РАБОТЫ_В_ЗАКАЗАХ] to [Бухгалтер];
grant select on dbo.[V_ЗАПЧАСТИ_В_ЗАКАЗАХ] to [Бухгалтер];
grant select on dbo.[V_ОПЛАТЫ] to [Бухгалтер];
grant select on dbo.[V_ЗАДОЛЖЕННОСТЬ] to [Бухгалтер];
grant execute on dbo.[P_ОФОРМИТЬ_ЗАКАЗ_НАРЯД] to [Бухгалтер];
grant execute on dbo.[P_ОПЛАТИТЬ_ЗАКАЗ] to [Бухгалтер];
grant execute on dbo.[P_ЗАВЕРШИТЬ_РАБОТЫ] to [Бухгалтер];
grant execute on dbo.[P_ЗАКРЫТЬ_ЗАКАЗ] to [Бухгалтер];
grant execute on dbo.[P_ОТЧЁТ_ВЫРУЧКА] to [Бухгалтер];
grant execute on dbo.[P_ОТЧЁТ_ПРОСРОЧЕННАЯ_ЗАДОЛЖЕННОСТЬ] to [Бухгалтер];
if database_principal_id(N'sto_Бухгалтер') is null create user [sto_Бухгалтер] without login;
if is_rolemember(N'Бухгалтер', N'sto_Бухгалтер') = 0 alter role [Бухгалтер] add member [sto_Бухгалтер];
go

if database_principal_id(N'Начальник СТО') is null create role [Начальник СТО] authorization dbo;
grant select on dbo.[V_ЗАКАЗ_НАРЯДЫ] to [Начальник СТО];
grant select on dbo.[V_РАБОТЫ_В_ЗАКАЗАХ] to [Начальник СТО];
grant select on dbo.[V_ЗАПЧАСТИ_В_ЗАКАЗАХ] to [Начальник СТО];
grant execute on dbo.[P_ОТЧЁТ_ВЫРУЧКА] to [Начальник СТО];
grant execute on dbo.[P_ОТЧЁТ_ВЫРАБОТКА_МЕХАНИКОВ] to [Начальник СТО];
grant execute on dbo.[P_ОТЧЁТ_ТОП_РАБОТ] to [Начальник СТО];
grant execute on dbo.[P_ОТЧЁТ_ПРОСРОЧЕННАЯ_ЗАДОЛЖЕННОСТЬ] to [Начальник СТО];
grant execute on dbo.[P_ОТЧЁТ_СТАТИСТИКА_МАРОК] to [Начальник СТО];
grant execute on dbo.[P_ОТЧЁТ_МИНИМАЛЬНЫЕ_ОСТАТКИ] to [Начальник СТО];
grant execute on dbo.[P_ОТЧЁТ_НЕАКТИВНЫЕ_КЛИЕНТЫ] to [Начальник СТО];
grant execute on dbo.[P_ОТЧЁТ_СРОКИ_РЕМОНТА] to [Начальник СТО];
grant execute on dbo.[P_ОТЧЁТ_ПОВТОРНЫЕ_ОБРАЩЕНИЯ] to [Начальник СТО];
grant execute on dbo.[P_ОТЧЁТ_ПРИЧИНЫ_ОБРАЩЕНИЙ] to [Начальник СТО];
if database_principal_id(N'sto_Начальник СТО') is null create user [sto_Начальник СТО] without login;
if is_rolemember(N'Начальник СТО', N'sto_Начальник СТО') = 0 alter role [Начальник СТО] add member [sto_Начальник СТО];
go

if database_principal_id(N'Заказчик') is null create role [Заказчик] authorization dbo;
grant select on dbo.[V_МОИ_НАРЯДЫ] to [Заказчик];
grant select on dbo.[V_РАБОТЫ_ЗАКАЗЧИКА] to [Заказчик];
grant select on dbo.[V_ДЕТАЛИ_ЗАКАЗЧИКА] to [Заказчик];
go

if database_principal_id(N'Кладовщик') is null create role [Кладовщик] authorization dbo;
grant select on dbo.[V_ЗАКАЗ_НАРЯДЫ] to [Кладовщик];
grant select on dbo.[V_РАБОТЫ_В_ЗАКАЗАХ] to [Кладовщик];
grant select on dbo.[V_ЗАПЧАСТИ_В_ЗАКАЗАХ] to [Кладовщик];
grant select on dbo.[V_СКЛАД] to [Кладовщик];
grant select on dbo.[V_ДВИЖЕНИЕ_СКЛАДА] to [Кладовщик];
grant select on dbo.[V_АКТУАЛЬНЫЕ_ЦЕНЫ_ЗАПЧАСТЕЙ] to [Кладовщик];
grant execute on dbo.[P_ПОСТУПЛЕНИЕ_НА_СКЛАД] to [Кладовщик];
grant execute on dbo.[P_КОРРЕКТИРОВКА_СКЛАДА] to [Кладовщик];
grant execute on dbo.[P_ИЗМЕНИТЬ_ЦЕНУ_ЗАПЧАСТИ] to [Кладовщик];
revoke execute on dbo.[P_ДОБАВИТЬ_ЗАПЧАСТЬ] from [Кладовщик];
grant execute on dbo.[P_ВЫДАЧА_СО_СКЛАДА] to [Кладовщик];
grant execute on dbo.[P_ОТЧЁТ_МИНИМАЛЬНЫЕ_ОСТАТКИ] to [Кладовщик];
if database_principal_id(N'sto_Кладовщик') is null create user [sto_Кладовщик] without login;
if is_rolemember(N'Кладовщик', N'sto_Кладовщик') = 0 alter role [Кладовщик] add member [sto_Кладовщик];
go

if database_principal_id(N'Администратор системы') is null create role [Администратор системы] authorization dbo;
grant select on dbo.[V_ЗАКАЗ_НАРЯДЫ] to [Администратор системы];
grant select on dbo.[V_РАБОТЫ_В_ЗАКАЗАХ] to [Администратор системы];
grant select on dbo.[V_ЗАПЧАСТИ_В_ЗАКАЗАХ] to [Администратор системы];
grant select on dbo.[V_ПОЛЬЗОВАТЕЛИ] to [Администратор системы];
if database_principal_id(N'sto_Администратор системы') is null create user [sto_Администратор системы] without login;
if is_rolemember(N'Администратор системы', N'sto_Администратор системы') = 0 alter role [Администратор системы] add member [sto_Администратор системы];
go

grant select, insert, update, delete on dbo.[ЗАЯВКА_ПОСТАВЩИКУ] to [Кладовщик];
grant insert on dbo.[ТРАНСПОРТНОЕ_СРЕДСТВО] to [Приёмщик заказов];
grant insert on dbo.[КЛИЕНТ] to [Приёмщик заказов];
grant update ([Статус_учётной_записи], [FK_ID_категории]) on dbo.[ПОЛЬЗОВАТЕЛЬ] to [Администратор системы];
grant insert on dbo.[ПОЛЬЗОВАТЕЛЬ] to [Администратор системы];
go
-- Участники для проверки через execute as user в SSMS. Внешних логинов нет.
declare @sql nvarchar(max) = N'';
select @sql += N'create user ' + quotename(concat(N'sto_id_', [ID_пользователя])) + N' without login;
alter role ' + quotename([Категория]) + N' add member ' + quotename(concat(N'sto_id_', [ID_пользователя])) + N';'
from dbo.[V_ПОЛЬЗОВАТЕЛИ]
where [Категория] in (N'Механик',N'Заказчик') and [Статус_учётной_записи] = N'Активна'
and database_principal_id(concat(N'sto_id_', [ID_пользователя])) is null;
exec sys.sp_executesql @sql;
go

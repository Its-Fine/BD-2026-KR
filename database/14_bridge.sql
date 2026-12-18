-- Запускается только локально из back/provision.js с параметрами @password и @known.
if db_name() <> N'BD-2026-KR' or database_principal_id(N'sto_api') is null
    throw 53320, N'Сначала установите процедуры API.', 1;
if suser_id(N'sto_bridge') is null
begin
    declare @command nvarchar(500) = N'create login [sto_bridge] with password = '
        + quotename(@password, '''') + N', check_policy = on, default_database = [BD-2026-KR]';
    exec sys.sp_executesql @command;
end
else if @known = 0 or not exists (select 1 from sys.database_principals where name = N'sto_bridge' and sid = suser_sid(N'sto_bridge'))
    throw 53321, N'Логин уже занят или отсутствует локальная конфигурация.', 1;
if database_principal_id(N'sto_bridge') is null create user [sto_bridge] for login [sto_bridge];
if is_rolemember(N'sto_api', N'sto_bridge') = 0 alter role [sto_api] add member [sto_bridge];

use [BD-2026-KR];
go
if schema_id(N'api') is null exec(N'create schema api authorization dbo');
go

-- Идентификатор берётся из серверного сеанса, роль и клиент определяются в БД.
create or alter view dbo.[V_ПРОФИЛЬ_API] as
select p.[ID_пользователя] as id, p.[Имя] as name, p.[Категория] as role,
    c.[ID_клиента] as clientId, r.rights, r.reports
from dbo.[V_ПОЛЬЗОВАТЕЛИ] p
join (values
    (N'Приёмщик заказов', 'orders,clients,vehicles,intake,work,works,editOrder,cancel,reports', 'inactive,reasons'),
    (N'Механик', 'orders,complete,stock,part', ''),
    (N'Бухгалтер', 'orders,payments,finalize,pay,finish,close,reports', 'revenue,overdue'),
    (N'Начальник СТО', 'orders,reports', '*'),
    (N'Заказчик', 'orders', ''),
    (N'Кладовщик', 'orders,stock,movements,inventory,part,reports', 'shortage'),
    (N'Администратор системы', 'accounts,orders', '')
) r(category, rights, reports) on r.category = p.[Категория]
left join dbo.[КЛИЕНТ] c on p.[ID_пользователя] = c.[FK_ID_пользователя]
where p.[Статус_учётной_записи] = N'Активна'
    and ((p.[Категория] = N'Заказчик' and c.[ID_клиента] is not null)
        or (p.[Категория] <> N'Заказчик' and c.[ID_клиента] is null));
go

create or alter procedure dbo.[P_ДОСТУП_API] @actor int, @permission varchar(40)
as
begin
    set nocount on;
    if not exists (
        select 1 from dbo.[V_ПРОФИЛЬ_API] p
        cross apply string_split(p.rights, ',') r
        where p.id = @actor and r.value = @permission
    ) throw 53300, N'Нет доступа к операции.', 1;
end;
go

create or alter procedure api.[ВХОД]
    @login nvarchar(100)
as
begin
    set nocount on;
    select [ID_пользователя] as id, [Пароль_хэш] as digest from dbo.[ПОЛЬЗОВАТЕЛЬ]
    where [Логин] = @login and [Статус_учётной_записи] = N'Активна';
end;
go

create or alter procedure api.[ПРОФИЛЬ]
    @id int
as
begin
    set nocount on;
    select * from dbo.[V_ПРОФИЛЬ_API] where id = @id;
end;
go

create or alter procedure api.[СОСТОЯНИЕ]
as
begin
    set nocount on;
    select
      db_name() as [databaseName],
      cast(serverproperty('ProductVersion') as nvarchar(128)) as [serverVersion],
      cast(serverproperty('Edition') as nvarchar(128)) as [serverEdition];
end;
go

create or alter procedure api.[КЛИЕНТЫ]
    @actor int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'clients';
    select [ID_клиента] as [Код],
      coalesce(nullif([Наименование_организации], N''), concat_ws(N' ', [Фамилия], [Имя], [Отчество])) as [Клиент],
      [Телефон], [Тип_клиента]
    from dbo.[V_КЛИЕНТЫ]
    order by [Клиент], [ID_клиента];
end;
go

create or alter procedure api.[ТРАНСПОРТНЫЕ_СРЕДСТВА]
    @actor int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'vehicles';
    select [Гос_номер], concat_ws(N' ', [Марка], [Модель]) as [Автомобиль],
      [Год_выпуска] as [Год], [Владелец], [Пробег_последний] as [Пробег_км], [Цвет]
    from dbo.[V_ТРАНСПОРТНЫЕ_СРЕДСТВА]

    order by [Марка], [Модель], [Гос_номер];
end;
go

create or alter procedure api.[СКЛАД]
    @actor int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'stock';
    if exists (select 1 from dbo.[V_ПРОФИЛЬ_API] where id = @actor and role = N'Механик')
    begin
        select [Артикул], [Наименование] as [Запчасть], [Количество_в_наличии] as [Остаток],
            [Единица_измерения] as [Ед.], [Статус_наличия] as [Наличие]
        from dbo.[V_СКЛАД] order by [Наименование], [Артикул];
        return;
    end;
    select s.[Артикул], s.[Наименование] as [Запчасть], s.[Количество_в_наличии] as [Остаток], b.[Минимальный_остаток],
      s.[Единица_измерения] as [Ед.], p.[Цена_без_НДС], s.[Статус_наличия] as [Наличие]
    from dbo.[V_СКЛАД] s
    join dbo.[ОСТАТОК_НА_СКЛАДЕ] b on b.[FK_Артикул] = s.[Артикул]
    left join dbo.[V_АКТУАЛЬНЫЕ_ЦЕНЫ_ЗАПЧАСТЕЙ] p on p.[Артикул] = s.[Артикул]
    order by s.[Наименование], s.[Артикул];
end;
go

create or alter procedure api.[ДВИЖЕНИЕ_СКЛАДА]
    @actor int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'movements';
    select [Дата_время], [Тип_движения], [Артикул], [Запчасть], [Количество],
      [Единица_измерения] as [Ед.], [FK_ID_заказ_наряда] as [Заказ], [Ответственный]
    from dbo.[V_ДВИЖЕНИЕ_СКЛАДА]
    order by [Дата_время] desc, [ID_движения] desc;
end;
go

create or alter procedure api.[АКТУАЛЬНЫЕ_ЦЕНЫ_РАБОТ]
    @actor int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'works';
    select [Артикул], [Наименование_работы] as [Работа], [Цена_нормо_часа_без_НДС],
      [Дата_начала_действия] as [Действует_с]
    from dbo.[V_АКТУАЛЬНЫЕ_ЦЕНЫ_РАБОТ]
    order by [Наименование_работы], [Артикул];
end;
go

create or alter procedure api.[ОПЛАТЫ]
    @actor int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'payments';
    select [FK_ID_заказ_наряда] as [Заказ], [Дата_оплаты], [Клиент], [Гос_номер],
      [Способ_оплаты], [Сумма_оплаты], [Статус_оплаты]
    from dbo.[V_ОПЛАТЫ]
    order by [Дата_оплаты] desc, [ID_оплаты] desc;
end;
go

create or alter procedure api.[ЗАДОЛЖЕННОСТЬ]
    @actor int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'payments';
    select [ID_заказ_наряда] as [Заказ], [Клиент], [Гос_номер], [Срок_оплаты],
      [Задолженность], [Статус_задолженности]
    from dbo.[V_ЗАДОЛЖЕННОСТЬ]
    order by [Дней_просрочки] desc, [ID_заказ_наряда] desc;
end;
go

create or alter procedure api.[ЖУРНАЛ]
    @actor int, @limit int, @offset int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'orders';
    declare @owner int, @mechanic int;
    select @owner = clientId, @mechanic = case when role = N'Механик' then id end
    from dbo.[V_ПРОФИЛЬ_API] where id = @actor;
    if @@rowcount = 0 throw 53300, N'Нет доступа.', 1;

      select
  [ID_заказ_наряда] as [id],
  convert(char(10), [Дата_оформления], 23) as [createdDate],
  case when @mechanic is null then [Клиент] end as [customer],
  [Гос_номер] as [plateNumber],
  [Марка] as [make],
  [Модель] as [model],
  [Вид_ремонта] as [repairType],
  [Статус] as [status],
  case when @mechanic is null then [Общая_сумма_с_НДС] end as [totalWithVat]
      from dbo.[V_ЗАКАЗ_НАРЯДЫ] z
      where (@owner is null or [FK_ID_клиента] = @owner)
        and (@mechanic is null or exists (select 1 from dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ] r
          where r.[FK_ID_заказ_наряда] = z.[ID_заказ_наряда] and r.[FK_ID_пользователя_исполнителя] = @mechanic))
      order by [Дата_оформления] desc, [ID_заказ_наряда] desc
      offset @offset rows fetch next @limit rows only;
end;
go

create or alter procedure api.[НАРЯД]
    @actor int, @id int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'orders';
    declare @owner int, @mechanic int;
    select @owner = clientId, @mechanic = case when role = N'Механик' then id end
    from dbo.[V_ПРОФИЛЬ_API] where id = @actor;
    if @@rowcount = 0 throw 53300, N'Нет доступа.', 1;

    -- Для механика возвращаем только технические данные назначенного наряда.
    if @mechanic is not null
    begin
        if not exists (select 1 from dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ]
            where [FK_ID_заказ_наряда] = @id and [FK_ID_пользователя_исполнителя] = @mechanic) return;
        select [ID_заказ_наряда] as id, [Статус] as status,
            convert(char(10), [Дата_оформления], 23) as createdDate,
            convert(char(10), [Дата_закрытия], 23) as closedDate,
            [Гос_номер] as plateNumber, [Марка] as make, [Модель] as model,
            [Пробег_на_дату_приёма] as mileage, [Вид_ремонта] as repairType,
            [Причина_обращения] as reason, [Мастер_приёмщик] as advisor, [Организация] as organization
        from dbo.[V_ЗАКАЗ_НАРЯДЫ] where [ID_заказ_наряда] = @id;

        select w.[ID_строки] as lineId, w.[Артикул] as code, w.[Наименование_работы] as name,
            w.[Исполнитель] as mechanic, w.[Количество_нормо_часов] as hours, f.[Фактические_часы] as actualHours
        from dbo.[V_РАБОТЫ_В_ЗАКАЗАХ] w
        join dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ] r on r.[ID_строки] = w.[ID_строки]
        left join dbo.[ВЫПОЛНЕНИЕ_РАБОТЫ] f on f.[FK_ID_строки] = w.[ID_строки]
        where r.[FK_ID_заказ_наряда] = @id and r.[FK_ID_пользователя_исполнителя] = @mechanic
        order by w.[ID_строки];

        select [ID_строки] as lineId, [Артикул] as code, [Запчасть] as name,
            [Единица_измерения] as unit, [Количество] as quantity, [Источник_детали] as source
        from dbo.[V_ЗАПЧАСТИ_В_ЗАКАЗАХ] where [FK_ID_заказ_наряда] = @id order by [ID_строки];
        return;
    end;
    if @owner is not null and not exists (select 1 from dbo.[V_ЗАКАЗ_НАРЯДЫ]
      where [ID_заказ_наряда] = @id and [FK_ID_клиента] = @owner) return;
    select
  [ID_заказ_наряда] as [id],
  convert(char(10), [Дата_оформления], 23) as [createdDate],
  [Клиент] as [customer],
  [Гос_номер] as [plateNumber],
  [Марка] as [make],
  [Модель] as [model],
  [Вид_ремонта] as [repairType],
  [Статус] as [status],
  [Общая_сумма_с_НДС] as [totalWithVat],
      [FK_ID_клиента] as [customerId],
      [Мастер_приёмщик] as [advisor],
      [Организация] as [organization],
      [Причина_обращения] as [reason],
      [Пробег_на_дату_приёма] as [mileage],
      [Способ_оплаты] as [paymentMethod],
      convert(char(10), [Срок_оплаты], 23) as [paymentDueDate],
      convert(char(10), [Дата_закрытия], 23) as [closedDate],
      [Признак_начисления_НДС] as [vatApplied],
      [Сумма_без_НДС] as [totalBeforeVat],
      [НДС] as [vat]
    from dbo.[V_ЗАКАЗ_НАРЯДЫ]
    where [ID_заказ_наряда] = @id;

    select [ID_строки] as [lineId], [Артикул] as [code], f.[Фактические_часы] as [actualHours],
      [Наименование_работы] as [name], [Исполнитель] as [mechanic],
      [Количество_нормо_часов] as [hours],
      [Цена_нормо_часа_на_момент_оформления] as [hourlyRate],
      [Скидка_процент_снимок] as [discountPercent],
      [Сумма_скидки] as [discountAmount],
      [Надбавка_процент_снимок] as [surchargePercent],
      [Итоговая_сумма_без_НДС] as [totalBeforeVat]
    from dbo.[V_РАБОТЫ_В_ЗАКАЗАХ] w
    left join dbo.[ВЫПОЛНЕНИЕ_РАБОТЫ] f on f.[FK_ID_строки] = w.[ID_строки]
    where [FK_ID_заказ_наряда] = @id
    order by [ID_строки];

    select [ID_строки] as [lineId], [Артикул] as [code],
      [Запчасть] as [name], [Единица_измерения] as [unit],
      [Количество] as [quantity], [Источник_детали] as [source],
      [Цена_за_единицу_на_момент_оформления] as [unitPrice],
      [Скидка_процент_снимок] as [discountPercent],
      [Сумма_скидки] as [discountAmount],
      [Сумма_без_НДС] as [totalBeforeVat]
    from dbo.[V_ЗАПЧАСТИ_В_ЗАКАЗАХ]
    where [FK_ID_заказ_наряда] = @id
    order by [ID_строки];

    select [ID_оплаты] as [id], [Способ_оплаты] as [method],
      [Сумма_оплаты] as [amount], [Статус_оплаты] as [status],
      convert(varchar(27), [Дата_оплаты], 126) as [paidAt]
    from dbo.[V_ОПЛАТЫ]
    where [FK_ID_заказ_наряда] = @id;
end;
go

create or alter procedure api.[УЧЁТНЫЕ_ЗАПИСИ]
    @actor int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'accounts';
    select p.[ID_пользователя] as id, p.[Логин] as login, p.[Статус_учётной_записи] as status,
      concat_ws(N' ', p.[Фамилия], p.[Имя], p.[Отчество]) as name, k.[Наименование] as role
    from dbo.[ПОЛЬЗОВАТЕЛЬ] p join dbo.[КАТЕГОРИЯ_ПОЛЬЗОВАТЕЛЯ] k on p.[FK_ID_категории] = k.[ID_категории]
    order by p.[ID_пользователя] desc;
    select [Наименование] as label from dbo.[КАТЕГОРИЯ_ПОЛЬЗОВАТЕЛЯ] order by [Наименование];
end;
go

create or alter procedure api.[НОВЫЙ_СОТРУДНИК]
    @actor int, @role nvarchar(50), @surname nvarchar(30), @name nvarchar(30), @middle nvarchar(30),
    @phone nvarchar(11), @login nvarchar(100), @hash nvarchar(255)
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'accounts';
    insert dbo.[ПОЛЬЗОВАТЕЛЬ] ([FK_ID_категории], [Фамилия], [Имя], [Отчество],
        [Телефон], [Логин], [Пароль_хэш], [Статус_учётной_записи], [Дата_регистрации])
      output inserted.[ID_пользователя] as id
      select [ID_категории], @surname, @name, @middle, @phone, @login, @hash, N'Активна', cast(getdate() as date)
      from dbo.[КАТЕГОРИЯ_ПОЛЬЗОВАТЕЛЯ] where [Наименование] = @role and [Наименование] <> N'Заказчик';
end;
go

create or alter procedure api.[ИЗМЕНИТЬ_ПОЛЬЗОВАТЕЛЯ]
    @actor int, @id int, @role nvarchar(50), @status nvarchar(20)
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'accounts';
    if @id = @actor throw 53300, N'Нельзя изменить свою роль или статус.', 1;

    update p set [FK_ID_категории] = k.[ID_категории], [Статус_учётной_записи] = @status
    output inserted.[ID_пользователя] as id
    from dbo.[ПОЛЬЗОВАТЕЛЬ] p
    join dbo.[КАТЕГОРИЯ_ПОЛЬЗОВАТЕЛЯ] k on k.[Наименование] = @role
    left join dbo.[КЛИЕНТ] c on p.[ID_пользователя] = c.[FK_ID_пользователя]
    where p.[ID_пользователя] = @id and (
      (c.[ID_клиента] is null and k.[Наименование] <> N'Заказчик') or
      (c.[ID_клиента] is not null and k.[Наименование] = N'Заказчик'));
end;
go

create or alter procedure api.[СПРАВОЧНИКИ]
    @actor int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'intake';
    select [ID_клиента] as id, concat([ID_клиента], N' · ', coalesce([Наименование_организации],
      concat_ws(N' ', [Фамилия], [Имя], [Отчество]))) as label
    from dbo.[V_КЛИЕНТЫ] order by [ID_клиента] desc;
    select m.[ID_модели] as id, concat(b.[Наименование], N' ', m.[Наименование]) as label
    from dbo.[МОДЕЛЬ_ТС] m join dbo.[МАРКА_ТС] b on b.[ID_марки] = m.[FK_ID_марки] order by label;
    select [ID_класса] as id, [Наименование] as label from dbo.[КЛАСС_ТС] order by label;
    select [ID_типа_кузова] as id, [Наименование] as label from dbo.[ТИП_КУЗОВА] order by label;
    select [Гос_номер] as id, [Гос_номер] as label, [FK_ID_клиента] as owner,
      [Пробег_последний] as mileage from dbo.[ТРАНСПОРТНОЕ_СРЕДСТВО]
    order by id;
    select p.[ID_пользователя] as id, concat_ws(N' ', p.[Фамилия], p.[Имя], p.[Отчество]) as label
    from dbo.[ПОЛЬЗОВАТЕЛЬ] p join dbo.[КАТЕГОРИЯ_ПОЛЬЗОВАТЕЛЯ] k
      on p.[FK_ID_категории] = k.[ID_категории]
    where k.[Наименование] = N'Приёмщик заказов' and p.[Статус_учётной_записи] = N'Активна';
    select [ID_организации] as id, concat([Название], N' · ', [Адрес]) as label from dbo.[ОРГАНИЗАЦИЯ_СТО];
    select [ID_вида_ремонта] as id, [Наименование] as label from dbo.[ВИД_РЕМОНТА];
    select [ID_причины] as id, [Наименование_причины] as label from dbo.[ПРИЧИНА_ОБРАЩЕНИЯ];
    select [ID_способа_оплаты] as id, [Наименование] as label from dbo.[СПОСОБ_ОПЛАТЫ];
end;
go

create or alter procedure api.[НОВЫЙ_КЛИЕНТ]
    @actor int, @surname nvarchar(30), @firstName nvarchar(30), @middleName nvarchar(30),
    @phone nvarchar(11), @login nvarchar(100), @hash nvarchar(255), @kind nvarchar(30),
    @company nvarchar(200), @taxId nvarchar(10), @address nvarchar(250)
as
begin
    set nocount on;
    if not exists (select 1 from dbo.[V_ПРОФИЛЬ_API] where id = @actor and role in (N'Приёмщик заказов', N'Администратор системы'))
        throw 53300, N'Нет доступа.', 1;

    set xact_abort on;
    begin try
      begin transaction;
      insert dbo.[ПОЛЬЗОВАТЕЛЬ] ([FK_ID_категории], [Фамилия], [Имя], [Отчество],
        [Телефон], [Логин], [Пароль_хэш], [Статус_учётной_записи], [Дата_регистрации])
      values ((select [ID_категории] from dbo.[КАТЕГОРИЯ_ПОЛЬЗОВАТЕЛЯ] where [Наименование] = N'Заказчик'),
        @surname, @firstName, @middleName, @phone, @login, @hash, N'Активна', cast(getdate() as date));
      declare @uid int = scope_identity();
      insert dbo.[КЛИЕНТ] ([FK_ID_пользователя], [Тип_клиента], [Наименование_организации],
        [ИНН_ЕДРПОУ], [Адрес]) values (@uid, @kind, @company, @taxId, @address);
      select cast(scope_identity() as int) as id, @uid as userId;
      commit transaction;
    end try
    begin catch
      if xact_state() <> 0 rollback transaction;
      throw;
    end catch;
end;
go

create or alter procedure api.[НОВОЕ_ТС]
    @actor int, @client int, @plate nvarchar(9), @vin nvarchar(17), @year int, @mileage int,
    @color nvarchar(20), @model int, @classId int, @body int,
    @bodyNumber nvarchar(30), @engine nvarchar(30), @passport nvarchar(30)
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'intake';
    insert dbo.[ТРАНСПОРТНОЕ_СРЕДСТВО] ([Гос_номер], [VIN], [Год_выпуска], [Пробег_последний],
      [Цвет], [FK_ID_клиента], [FK_ID_модели], [FK_ID_класса], [FK_ID_типа_кузова],
      [Номер_кузова], [Номер_двигателя], [Номер_техпаспорта])
    values (@plate, @vin, @year, @mileage, @color, @client, @model, @classId, @body, @bodyNumber, @engine, @passport);
end;
go

create or alter procedure api.[СОЗДАТЬ_ЗАКАЗ]
    @actor int, @Клиент int, @Гос_номер nvarchar(9), @Организация int, @Вид_ремонта int,
    @Причина int, @Способ_оплаты int, @Пробег int, @Срок_оплаты date,
    @ID_заказа int output, @Плановая_дата_закрытия date
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'intake';
    exec dbo.[P_СОЗДАТЬ_ЗАКАЗ_НАРЯД] @Клиент, @Гос_номер, @actor, @Организация,
        @Вид_ремонта, @Причина, @Способ_оплаты, @Пробег, @Срок_оплаты, @ID_заказа output, @Плановая_дата_закрытия;
end;
go

create or alter procedure api.[ЗАЯВКИ]
    @actor int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'requests';
    select r.[ID_заявки] as id, r.[Статус] as status, r.[Описание] as description,
      convert(char(10), r.[Создана], 23) as created, convert(char(10), r.[Желаемая_дата], 23) as preferred,
      r.[Причина_отказа] as rejection, r.[FK_ID_заказ_наряда] as orderId, z.[Статус] as orderStatus,
      v.[Гос_номер] as plate, concat(v.[Марка], N' ', v.[Модель]) as car,
      v.[Пробег_последний] as mileage, coalesce(c.[Наименование_организации],
        concat_ws(N' ', c.[Фамилия], c.[Имя], c.[Отчество])) as customer, c.[Телефон] as phone,
      s.[Название] as shop, s.[Адрес] as address, s.[Телефон] as contact,
      p.[Наименование_причины] as reason, m.[Наименование] as payment
    from dbo.[ЗАЯВКА_НА_РЕМОНТ] r
    join dbo.[V_ТРАНСПОРТНЫЕ_СРЕДСТВА] v on v.[Гос_номер] = r.[FK_Гос_номер]
    join dbo.[V_КЛИЕНТЫ] c on c.[ID_клиента] = r.[FK_ID_клиента]
    join dbo.[ОРГАНИЗАЦИЯ_СТО] s on s.[ID_организации] = r.[FK_ID_организации]
    join dbo.[ПРИЧИНА_ОБРАЩЕНИЯ] p on p.[ID_причины] = r.[FK_ID_причины]
    join dbo.[СПОСОБ_ОПЛАТЫ] m on m.[ID_способа_оплаты] = r.[FK_ID_способа_оплаты]
    left join dbo.[ЗАКАЗ_НАРЯД] z on z.[ID_заказ_наряда] = r.[FK_ID_заказ_наряда]
    order by case when r.[Статус] = N'Новая' then 0 else 1 end, r.[ID_заявки] desc;
end;
go

create or alter procedure api.[ОТКЛОНИТЬ_ЗАЯВКУ]
    @actor int, @id int, @note nvarchar(500)
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'requests';
    update dbo.[ЗАЯВКА_НА_РЕМОНТ] set [Статус] = N'Отклонена', [Причина_отказа] = @note
        output inserted.[ID_заявки] as id
        where [ID_заявки] = @id and [Статус] = N'Новая';
end;
go

create or alter procedure api.[ПРИНЯТЬ_ЗАЯВКУ]
    @actor int, @Заявка int, @Вид_ремонта int, @Пробег int, @Плановая_дата_закрытия date, @Срок_оплаты date, @ID_заказа int output
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'requests';
    exec dbo.[P_ПРИНЯТЬ_ЗАЯВКУ] @Заявка, @actor, @Вид_ремонта, @Пробег, @Плановая_дата_закрытия, @Срок_оплаты, @ID_заказа output;
end;
go

create or alter procedure api.[ВЫБОР_РАБОТ]
    @actor int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'work';
    select [Артикул] as id, [Наименование_работы] as label from dbo.[V_АКТУАЛЬНЫЕ_ЦЕНЫ_РАБОТ] order by label;
    select [ID_акции] as id, [Название] as label from dbo.[АКЦИЯ_НА_РАБОТЫ] where [Активна] = 1;
    select p.[ID_пользователя] as id, concat_ws(N' ', p.[Фамилия], p.[Имя], p.[Отчество]) as label
    from dbo.[ПОЛЬЗОВАТЕЛЬ] p join dbo.[КАТЕГОРИЯ_ПОЛЬЗОВАТЕЛЯ] k on p.[FK_ID_категории] = k.[ID_категории]
    where k.[Наименование] = N'Механик' and p.[Статус_учётной_записи] = N'Активна';
    select [ID_надбавки] as id, [Наименование] as label from dbo.[НАДБАВКА];
end;
go

create or alter procedure api.[ВЫБОР_ДЕТАЛЕЙ]
    @actor int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'part';
    select [Артикул] as id, concat([Наименование], N' · остаток ', [Количество_в_наличии]) as label
    from dbo.[V_СКЛАД] order by label;
end;
go

create or alter procedure api.[ИЗМЕНИТЬ_НАРЯД]
    @actor int, @id int, @reason int, @repair int, @method int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'editOrder';
    update dbo.[ЗАКАЗ_НАРЯД] set [FK_ID_причины] = @reason,
          [FK_ID_вида_ремонта] = @repair, [FK_ID_способа_оплаты] = @method
        where [ID_заказ_наряда] = @id and [Статус] = N'Открыт';
        select @@rowcount as changed;
end;
go

create or alter procedure api.[P_ОТМЕНИТЬ_ЗАКАЗ]
    @actor int, @Заказ int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'cancel';
    exec dbo.[P_ОТМЕНИТЬ_ЗАКАЗ] @Заказ;
end;
go

create or alter procedure api.[P_ЗАВЕРШИТЬ_РАБОТЫ]
    @actor int, @Заказ int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'finish';
    exec dbo.[P_ЗАВЕРШИТЬ_РАБОТЫ] @Заказ;
end;
go

create or alter procedure api.[P_ОТМЕТИТЬ_ВЫПОЛНЕНИЕ]
    @actor int, @Заказ int, @Строка int, @Часы decimal(8,2)
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'complete';
    exec dbo.[P_ОТМЕТИТЬ_ВЫПОЛНЕНИЕ] @Заказ, @Строка, @actor, @Часы;
end;
go

create or alter procedure api.[P_ДОБАВИТЬ_РАБОТУ]
    @actor int, @Заказ int, @Артикул int, @Исполнитель int, @Часы decimal(8,2), @Акция int = null, @Надбавка int = null
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'work';
    exec dbo.[P_ДОБАВИТЬ_РАБОТУ] @Заказ, @Артикул, @Исполнитель, @Часы, @Акция, @Надбавка;
end;
go

create or alter procedure api.[P_ДОБАВИТЬ_ЗАПЧАСТЬ]
    @actor int, @Заказ int, @Артикул int, @Количество int, @Источник nvarchar(50), @Акция int = null
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'part';
    if @Акция is not null throw 53300, N'Назначение скидки недоступно.', 1;
    if exists (select 1 from dbo.[V_ПРОФИЛЬ_API] where id = @actor and role = N'Кладовщик')
    begin
        if @Источник is null or @Источник <> N'СТО' throw 53300, N'Доступна только выдача со склада.', 1;
        exec dbo.[P_ВЫДАЧА_СО_СКЛАДА] @Заказ, @Артикул, @Количество, @actor;
        return;
    end;
    if exists (select 1 from dbo.[V_ПРОФИЛЬ_API] where id = @actor and role = N'Механик')
        and not exists (select 1 from dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ]
            where [FK_ID_заказ_наряда] = @Заказ and [FK_ID_пользователя_исполнителя] = @actor)
        throw 53300, N'Заказ не назначен.', 1;
    exec dbo.[P_ДОБАВИТЬ_ЗАПЧАСТЬ] @Заказ, @Артикул, @Количество, @actor, @Источник, @Акция;
end;
go

create or alter procedure api.[P_ОФОРМИТЬ_ЗАКАЗ_НАРЯД]
    @actor int, @Заказ int, @Ставка_НДС decimal(5,2)
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'finalize';
    exec dbo.[P_ОФОРМИТЬ_ЗАКАЗ_НАРЯД] @Заказ, @Ставка_НДС;
end;
go

create or alter procedure api.[P_ОПЛАТИТЬ_ЗАКАЗ]
    @actor int, @Заказ int, @Сумма decimal(12,2)
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'pay';
    exec dbo.[P_ОПЛАТИТЬ_ЗАКАЗ] @Заказ, @Сумма;
end;
go

create or alter procedure api.[P_ЗАКРЫТЬ_ЗАКАЗ]
    @actor int, @Заказ int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'close';
    exec dbo.[P_ЗАКРЫТЬ_ЗАКАЗ] @Заказ;
end;
go

create or alter procedure api.[ЧЕРНОВИКИ]
    @actor int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'inventory';
    select [ID_заявки] as id, [Поставщик] as supplier, [FK_Артикул] as code, [Количество] as quantity
    from dbo.[ЗАЯВКА_ПОСТАВЩИКУ] order by [ID_заявки] desc;
end;
go

create or alter procedure api.[ДОБАВИТЬ_ЧЕРНОВИК]
    @actor int, @supplier nvarchar(100), @code int, @quantity int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'inventory';
    insert dbo.[ЗАЯВКА_ПОСТАВЩИКУ] ([Поставщик], [FK_Артикул], [Количество])
      output inserted.[ID_заявки] as id values (@supplier, @code, @quantity);
end;
go

create or alter procedure api.[ИЗМЕНИТЬ_ЧЕРНОВИК]
    @actor int, @supplier nvarchar(100), @code int, @quantity int, @id int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'inventory';
    update dbo.[ЗАЯВКА_ПОСТАВЩИКУ] set [Поставщик] = @supplier, [FK_Артикул] = @code,
      [Количество] = @quantity output inserted.[ID_заявки] as id where [ID_заявки] = @id;
end;
go

create or alter procedure api.[УДАЛИТЬ_ЧЕРНОВИК]
    @actor int, @id int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'inventory';
    delete from dbo.[ЗАЯВКА_ПОСТАВЩИКУ] output deleted.[ID_заявки] as id where [ID_заявки] = @id;
end;
go

create or alter procedure api.[ЕДИНИЦЫ]
    @actor int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'inventory';
    select [ID_ед_измерения] as id, [Наименование] as label
    from dbo.[ЕДИНИЦА_ИЗМЕРЕНИЯ] order by label;
end;
go

create or alter procedure api.[НОВАЯ_ДЕТАЛЬ]
    @actor int, @minimum int, @Цена decimal(12,2), @name nvarchar(100), @unit int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'inventory';
    set xact_abort on;
        begin transaction;
        insert dbo.[НОМЕНКЛАТУРА_ЗАПЧАСТЕЙ] ([Наименование], [FK_ID_ед_измерения]) values (@name, @unit);
        declare @code int = scope_identity();
        insert dbo.[ОСТАТОК_НА_СКЛАДЕ] ([FK_Артикул], [Минимальный_остаток]) values (@code, @minimum);
        exec dbo.[P_ИЗМЕНИТЬ_ЦЕНУ_ЗАПЧАСТИ] @Артикул = @code, @Цена = @Цена;
        commit transaction;
end;
go

create or alter procedure api.[МИНИМУМ]
    @actor int, @Артикул int, @minimum int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'inventory';
    update dbo.[ОСТАТОК_НА_СКЛАДЕ] set [Минимальный_остаток] = @minimum
        where [FK_Артикул] = @Артикул;
        select @@rowcount as changed;
end;
go

create or alter procedure api.[ЦЕНА]
    @actor int, @Артикул int, @Цена decimal(12,2)
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'inventory';
    exec dbo.[P_ИЗМЕНИТЬ_ЦЕНУ_ЗАПЧАСТИ] @Артикул, @Цена;
end;
go

create or alter procedure api.[ПРИХОД]
    @actor int, @Артикул int, @Количество int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'inventory';
    exec dbo.[P_ПОСТУПЛЕНИЕ_НА_СКЛАД] @Артикул, @Количество, @actor;
end;
go

create or alter procedure api.[КОРРЕКТИРОВКА]
    @actor int, @Артикул int, @Количество int, @Уменьшение bit
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'inventory';
    exec dbo.[P_КОРРЕКТИРОВКА_СКЛАДА] @Артикул, @Количество, @actor, @Уменьшение;
end;
go

create or alter procedure api.[P_ОТЧЁТ_ВЫРУЧКА]
    @actor int, @Год int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'reports';
    if not exists (select 1 from dbo.[V_ПРОФИЛЬ_API] p
        cross apply string_split(p.reports, ',') r where p.id = @actor and r.value in ('*', 'revenue'))
        throw 53300, N'Нет доступа к отчёту.', 1;
    exec dbo.[P_ОТЧЁТ_ВЫРУЧКА] @Год;
end;
go

create or alter procedure api.[P_ОТЧЁТ_ВЫРАБОТКА_МЕХАНИКОВ]
    @actor int, @Дата_начала date, @Дата_окончания date
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'reports';
    if not exists (select 1 from dbo.[V_ПРОФИЛЬ_API] p
        cross apply string_split(p.reports, ',') r where p.id = @actor and r.value in ('*', 'mechanics'))
        throw 53300, N'Нет доступа к отчёту.', 1;
    exec dbo.[P_ОТЧЁТ_ВЫРАБОТКА_МЕХАНИКОВ] @Дата_начала, @Дата_окончания;
end;
go

create or alter procedure api.[P_ОТЧЁТ_ТОП_РАБОТ]
    @actor int, @Сортировка nvarchar(20)
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'reports';
    if not exists (select 1 from dbo.[V_ПРОФИЛЬ_API] p
        cross apply string_split(p.reports, ',') r where p.id = @actor and r.value in ('*', 'popular'))
        throw 53300, N'Нет доступа к отчёту.', 1;
    exec dbo.[P_ОТЧЁТ_ТОП_РАБОТ] @Сортировка;
end;
go

create or alter procedure api.[P_ОТЧЁТ_ПРОСРОЧЕННАЯ_ЗАДОЛЖЕННОСТЬ]
    @actor int, @Дней int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'reports';
    if not exists (select 1 from dbo.[V_ПРОФИЛЬ_API] p
        cross apply string_split(p.reports, ',') r where p.id = @actor and r.value in ('*', 'overdue'))
        throw 53300, N'Нет доступа к отчёту.', 1;
    exec dbo.[P_ОТЧЁТ_ПРОСРОЧЕННАЯ_ЗАДОЛЖЕННОСТЬ] @Дней;
end;
go

create or alter procedure api.[P_ОТЧЁТ_СТАТИСТИКА_МАРОК]
    @actor int, @Дата_начала date, @Дата_окончания date
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'reports';
    if not exists (select 1 from dbo.[V_ПРОФИЛЬ_API] p
        cross apply string_split(p.reports, ',') r where p.id = @actor and r.value in ('*', 'brands'))
        throw 53300, N'Нет доступа к отчёту.', 1;
    exec dbo.[P_ОТЧЁТ_СТАТИСТИКА_МАРОК] @Дата_начала, @Дата_окончания;
end;
go

create or alter procedure api.[P_ОТЧЁТ_МИНИМАЛЬНЫЕ_ОСТАТКИ]
    @actor int, @Дефицит int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'reports';
    if not exists (select 1 from dbo.[V_ПРОФИЛЬ_API] p
        cross apply string_split(p.reports, ',') r where p.id = @actor and r.value in ('*', 'shortage'))
        throw 53300, N'Нет доступа к отчёту.', 1;
    exec dbo.[P_ОТЧЁТ_МИНИМАЛЬНЫЕ_ОСТАТКИ] @Дефицит;
end;
go

create or alter procedure api.[P_ОТЧЁТ_НЕАКТИВНЫЕ_КЛИЕНТЫ]
    @actor int, @Месяцев int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'reports';
    if not exists (select 1 from dbo.[V_ПРОФИЛЬ_API] p
        cross apply string_split(p.reports, ',') r where p.id = @actor and r.value in ('*', 'inactive'))
        throw 53300, N'Нет доступа к отчёту.', 1;
    exec dbo.[P_ОТЧЁТ_НЕАКТИВНЫЕ_КЛИЕНТЫ] @Месяцев;
end;
go

create or alter procedure api.[P_ОТЧЁТ_СРОКИ_РЕМОНТА]
    @actor int, @Год int
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'reports';
    if not exists (select 1 from dbo.[V_ПРОФИЛЬ_API] p
        cross apply string_split(p.reports, ',') r where p.id = @actor and r.value in ('*', 'deadlines'))
        throw 53300, N'Нет доступа к отчёту.', 1;
    exec dbo.[P_ОТЧЁТ_СРОКИ_РЕМОНТА] @Год;
end;
go

create or alter procedure api.[P_ОТЧЁТ_ПОВТОРНЫЕ_ОБРАЩЕНИЯ]
    @actor int, @Дата_начала date, @Дата_окончания date
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'reports';
    if not exists (select 1 from dbo.[V_ПРОФИЛЬ_API] p
        cross apply string_split(p.reports, ',') r where p.id = @actor and r.value in ('*', 'repeat'))
        throw 53300, N'Нет доступа к отчёту.', 1;
    exec dbo.[P_ОТЧЁТ_ПОВТОРНЫЕ_ОБРАЩЕНИЯ] @Дата_начала, @Дата_окончания;
end;
go

create or alter procedure api.[P_ОТЧЁТ_ПРИЧИНЫ_ОБРАЩЕНИЙ]
    @actor int, @Дата_начала date, @Дата_окончания date
as
begin
    set nocount on;
    exec dbo.[P_ДОСТУП_API] @actor, N'reports';
    if not exists (select 1 from dbo.[V_ПРОФИЛЬ_API] p
        cross apply string_split(p.reports, ',') r where p.id = @actor and r.value in ('*', 'reasons'))
        throw 53300, N'Нет доступа к отчёту.', 1;
    exec dbo.[P_ОТЧЁТ_ПРИЧИНЫ_ОБРАЩЕНИЙ] @Дата_начала, @Дата_окончания;
end;
go

create or alter procedure api.[ПРОВЕРКА_АКТИВНОСТИ]
as
begin
    set nocount on;
    exec dbo.[P_ДЕАКТИВИРОВАТЬ_КЛИЕНТОВ];
end;
go

create or alter procedure dbo.[P_УЧЕБНЫЕ_ЗАПИСИ]
as
begin
    select p.[Логин] as login, k.[Наименование] as role
    from dbo.[ПОЛЬЗОВАТЕЛЬ] p join dbo.[КАТЕГОРИЯ_ПОЛЬЗОВАТЕЛЯ] k on p.[FK_ID_категории] = k.[ID_категории]
    where p.[Пароль_хэш] = N'SEED_DISABLED' and p.[Статус_учётной_записи] = N'Активна'
    order by k.[Наименование], p.[Логин];
end;
go

create or alter procedure dbo.[P_ПАРОЛЬ_УЧЕБНОЙ_ЗАПИСИ] @login nvarchar(100), @hash nvarchar(255)
as
begin
    update dbo.[ПОЛЬЗОВАТЕЛЬ] set [Пароль_хэш] = @hash
        where [Логин] = @login and [Пароль_хэш] = N'SEED_DISABLED' and [Статус_учётной_записи] = N'Активна';
end;
go

-- Пул сайта получает только execute на процедуры схемы api.
if database_principal_id(N'sto_api') is null create role [sto_api] authorization dbo;
grant execute on schema::api to [sto_api];
deny select, insert, update, delete on schema::dbo to [sto_api];
go

import sql from 'mssql';
import { getDatabasePool } from '../config/database.js';

export async function options(owner = null) {
  const pool = await getDatabasePool();
  const { recordsets } = await pool.request().input('owner', sql.Int, owner).query(`
    select [ID_клиента] as id, concat([ID_клиента], N' · ', coalesce([Наименование_организации],
      concat_ws(N' ', [Фамилия], [Имя], [Отчество]))) as label
    from dbo.[V_КЛИЕНТЫ] where @owner is null order by [ID_клиента] desc;
    select m.[ID_модели] as id, concat(b.[Наименование], N' ', m.[Наименование]) as label
    from dbo.[МОДЕЛЬ_ТС] m join dbo.[МАРКА_ТС] b on b.[ID_марки] = m.[FK_ID_марки] order by label;
    select [ID_класса] as id, [Наименование] as label from dbo.[КЛАСС_ТС] order by label;
    select [ID_типа_кузова] as id, [Наименование] as label from dbo.[ТИП_КУЗОВА] order by label;
    select [Гос_номер] as id, [Гос_номер] as label, [FK_ID_клиента] as owner,
      [Пробег_последний] as mileage from dbo.[ТРАНСПОРТНОЕ_СРЕДСТВО]
    where @owner is null or [FK_ID_клиента] = @owner order by id;
    select p.[ID_пользователя] as id, concat_ws(N' ', p.[Фамилия], p.[Имя], p.[Отчество]) as label
    from dbo.[ПОЛЬЗОВАТЕЛЬ] p join dbo.[КАТЕГОРИЯ_ПОЛЬЗОВАТЕЛЯ] k
      on p.[FK_ID_категории] = k.[ID_категории]
    where @owner is null and k.[Наименование] = N'Приёмщик заказов' and p.[Статус_учётной_записи] = N'Активна';
    select [ID_организации] as id, concat([Название], N' · ', [Адрес]) as label from dbo.[ОРГАНИЗАЦИЯ_СТО];
    select [ID_вида_ремонта] as id, [Наименование] as label from dbo.[ВИД_РЕМОНТА];
    select [ID_причины] as id, [Наименование_причины] as label from dbo.[ПРИЧИНА_ОБРАЩЕНИЯ];
    select [ID_способа_оплаты] as id, [Наименование] as label from dbo.[СПОСОБ_ОПЛАТЫ];
  `);
  const [clients, models, classes, bodies, vehicles, advisors, shops, repairs, reasons, payments] = recordsets;
  if (owner != null) return { models, classes, bodies, vehicles, shops, reasons, payments };
  return { clients, models, classes, bodies, vehicles, advisors, shops, repairs, reasons, payments };
}

export async function registerClient(client) {
  const pool = await getDatabasePool();
  const request = pool.request();
  for (const [name, value] of Object.entries(client)) request.input(name, sql.NVarChar, value);
  const result = await request.query(`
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
  `);
  return result.recordset[0];
}

export async function addVehicle(car) {
  const pool = await getDatabasePool();
  const request = pool.request();
  for (const [name, value] of Object.entries(car)) {
    request.input(name, typeof value === 'number' ? sql.Int : sql.NVarChar, value);
  }
  await request.query(`
    insert dbo.[ТРАНСПОРТНОЕ_СРЕДСТВО] ([Гос_номер], [VIN], [Год_выпуска], [Пробег_последний],
      [Цвет], [FK_ID_клиента], [FK_ID_модели], [FK_ID_класса], [FK_ID_типа_кузова],
      [Номер_кузова], [Номер_двигателя], [Номер_техпаспорта])
    values (@plate, @vin, @year, @mileage, @color, @client, @model, @classId, @body, @bodyNumber, @engine, @passport);
  `);
  return { id: car.plate };
}

export async function openOrder(order) {
  const pool = await getDatabasePool();
  const result = await pool.request()
    .input('Клиент', sql.Int, order.client)
    .input('Гос_номер', sql.NVarChar(9), order.plate)
    .input('Принимающий', sql.Int, order.advisor)
    .input('Организация', sql.Int, order.shop)
    .input('Вид_ремонта', sql.Int, order.repair)
    .input('Причина', sql.Int, order.reason)
    .input('Способ_оплаты', sql.Int, order.payment)
    .input('Пробег', sql.Int, order.mileage)
    .input('Срок_оплаты', sql.Date, order.due)
    .input('Плановая_дата_закрытия', sql.Date, order.planned)
    .output('ID_заказа', sql.Int)
    .execute('dbo.P_СОЗДАТЬ_ЗАКАЗ_НАРЯД');
  return { id: result.output.ID_заказа };
}

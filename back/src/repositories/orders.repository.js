import sql from 'mssql';
import { getDatabasePool } from '../config/database.js';

// Одинаковые поля в журнале и карточке. Даты без времени передаём как YYYY-MM-DD.
const orderColumns = `
  [ID_заказ_наряда] as [id],
  convert(char(10), [Дата_оформления], 23) as [createdDate],
  [Клиент] as [customer],
  [Гос_номер] as [plateNumber],
  [Марка] as [make],
  [Модель] as [model],
  [Вид_ремонта] as [repairType],
  [Статус] as [status],
  [Общая_сумма_с_НДС] as [totalWithVat]`;

export async function findOrders(limit, offset, clientId) {
  const pool = await getDatabasePool();
  const result = await pool.request()
    .input('owner', sql.Int, clientId)
    .input('limit', sql.Int, limit)
    .input('offset', sql.Int, offset)
    .query(`
      select ${orderColumns}
      from dbo.[V_ЗАКАЗ_НАРЯДЫ]
      where (@owner is null or [FK_ID_клиента] = @owner)
      order by [Дата_оформления] desc, [ID_заказ_наряда] desc
      offset @offset rows fetch next @limit rows only;
    `);

  return result.recordset;
}

export async function findOrderById(id, clientId) {
  const pool = await getDatabasePool();
  // Отдельные выборки не дублируют строки работ при наличии нескольких запчастей.
  const result = await pool.request().input('owner', sql.Int, clientId).input('id', sql.Int, id).query(`
    if @owner is not null and not exists (select 1 from dbo.[V_ЗАКАЗ_НАРЯДЫ]
      where [ID_заказ_наряда] = @id and [FK_ID_клиента] = @owner) return;
    select ${orderColumns},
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

    select [ID_строки] as [lineId], [Артикул] as [code],
      [Наименование_работы] as [name], [Исполнитель] as [mechanic],
      [Количество_нормо_часов] as [hours],
      [Цена_нормо_часа_на_момент_оформления] as [hourlyRate],
      [Скидка_процент_снимок] as [discountPercent],
      [Сумма_скидки] as [discountAmount],
      [Надбавка_процент_снимок] as [surchargePercent],
      [Итоговая_сумма_без_НДС] as [totalBeforeVat]
    from dbo.[V_РАБОТЫ_В_ЗАКАЗАХ]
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
  `);

  const [orders, works, parts, payments] = result.recordsets;
  if (!orders?.length) return null;

  return { ...orders[0], works, parts, payment: payments[0] ?? null };
}

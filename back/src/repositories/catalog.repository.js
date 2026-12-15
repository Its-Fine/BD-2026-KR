import { getDatabasePool } from '../config/database.js';

// Только нужные интерфейсу колонки. Русские заголовки используются в таблицах и при печати.
const queries = {
  clients: `
    select [ID_клиента] as [Код],
      coalesce(nullif([Наименование_организации], N''), concat_ws(N' ', [Фамилия], [Имя], [Отчество])) as [Клиент],
      [Телефон], [Тип_клиента]
    from dbo.[V_КЛИЕНТЫ]
    order by [Клиент], [ID_клиента]`,
  vehicles: `
    select [Гос_номер], concat_ws(N' ', [Марка], [Модель]) as [Автомобиль],
      [Год_выпуска] as [Год], [Владелец], [Пробег_последний] as [Пробег_км], [Цвет]
    from dbo.[V_ТРАНСПОРТНЫЕ_СРЕДСТВА]
    where (@owner is null or [FK_ID_клиента] = @owner)
    order by [Марка], [Модель], [Гос_номер]`,
  stock: `
    select s.[Артикул], s.[Наименование] as [Запчасть], s.[Количество_в_наличии] as [Остаток], b.[Минимальный_остаток],
      s.[Единица_измерения] as [Ед.], p.[Цена_без_НДС], s.[Статус_наличия] as [Наличие]
    from dbo.[V_СКЛАД] s
    join dbo.[ОСТАТОК_НА_СКЛАДЕ] b on b.[FK_Артикул] = s.[Артикул]
    left join dbo.[V_АКТУАЛЬНЫЕ_ЦЕНЫ_ЗАПЧАСТЕЙ] p on p.[Артикул] = s.[Артикул]
    order by s.[Наименование], s.[Артикул]`,
  movements: `
    select [Дата_время], [Тип_движения], [Артикул], [Запчасть], [Количество],
      [Единица_измерения] as [Ед.], [FK_ID_заказ_наряда] as [Заказ], [Ответственный]
    from dbo.[V_ДВИЖЕНИЕ_СКЛАДА]
    order by [Дата_время] desc, [ID_движения] desc`,
  works: `
    select [Артикул], [Наименование_работы] as [Работа], [Цена_нормо_часа_без_НДС],
      [Дата_начала_действия] as [Действует_с]
    from dbo.[V_АКТУАЛЬНЫЕ_ЦЕНЫ_РАБОТ]
    order by [Наименование_работы], [Артикул]`,
  payments: `
    select [FK_ID_заказ_наряда] as [Заказ], [Дата_оплаты], [Клиент], [Гос_номер],
      [Способ_оплаты], [Сумма_оплаты], [Статус_оплаты]
    from dbo.[V_ОПЛАТЫ]
    order by [Дата_оплаты] desc, [ID_оплаты] desc`,
  debts: `
    select [ID_заказ_наряда] as [Заказ], [Клиент], [Гос_номер], [Срок_оплаты],
      [Задолженность], [Статус_задолженности]
    from dbo.[V_ЗАДОЛЖЕННОСТЬ]
    order by [Дней_просрочки] desc, [ID_заказ_наряда] desc`,
};

export const catalogs = Object.keys(queries);

export async function findCatalog(name, owner) {
  const pool = await getDatabasePool();
  const request = pool.request();
  if (name === 'vehicles') request.input('owner', owner ?? null);
  const result = await request.query(queries[name]);
  return result.recordset;
}

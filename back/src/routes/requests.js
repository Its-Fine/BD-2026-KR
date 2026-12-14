import { Router } from 'express';
import sql from 'mssql';
import { allow } from '../auth.js';
import { getDatabasePool } from '../config/database.js';
import { field } from '../services/clients.js';
import { number, date } from './intake.routes.js';

export const requests = Router();

requests.get('/', async (req, res) => {
  const pool = await getDatabasePool();
  const result = await pool.request().input('owner', sql.Int, req.user.clientId).query(`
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
    where @owner is null or r.[FK_ID_клиента] = @owner
    order by case when r.[Статус] = N'Новая' then 0 else 1 end, r.[ID_заявки] desc;
  `);
  res.json({ items: result.recordset });
});

requests.post('/', allow('apply'), async (req, res) => {
  const data = req.body ?? {};
  const pool = await getDatabasePool();
  const result = await pool.request()
    .input('owner', sql.Int, req.user.clientId)
    .input('plate', sql.NVarChar(9), field(data.plate, 9))
    .input('shop', sql.Int, number(data.shop))
    .input('reason', sql.Int, number(data.reason))
    .input('payment', sql.Int, number(data.payment))
    .input('preferred', sql.Date, date(data.preferred))
    .input('description', sql.NVarChar(1000), field(data.description, 1000))
    .query(`
      insert dbo.[ЗАЯВКА_НА_РЕМОНТ] ([FK_ID_клиента], [FK_Гос_номер], [FK_ID_организации],
        [FK_ID_причины], [FK_ID_способа_оплаты], [Желаемая_дата], [Описание])
      output inserted.[ID_заявки] as id
      select @owner, [Гос_номер], @shop, @reason, @payment, @preferred, @description
      from dbo.[ТРАНСПОРТНОЕ_СРЕДСТВО] where [Гос_номер] = @plate and [FK_ID_клиента] = @owner;
    `);
  if (!result.recordset.length) return res.status(404).json({ error: 'Автомобиль не найден.' });
  res.status(201).json(result.recordset[0]);
});

for (const action of ['cancel', 'reject']) {
  const cancel = action === 'cancel';
  requests.post('/:id/' + action, allow(cancel ? 'apply' : 'intake'), async (req, res) => {
    const pool = await getDatabasePool();
    const result = await pool.request()
      .input('id', sql.Int, number(req.params.id))
      .input('owner', sql.Int, cancel ? req.user.clientId : null)
      .input('status', sql.NVarChar(20), cancel ? 'Отменена' : 'Отклонена')
      .input('note', sql.NVarChar(500), cancel ? null : field(req.body?.note, 500))
      .query(`
        update dbo.[ЗАЯВКА_НА_РЕМОНТ] set [Статус] = @status, [Причина_отказа] = @note
        output inserted.[ID_заявки] as id
        where [ID_заявки] = @id and [Статус] = N'Новая' and (@owner is null or [FK_ID_клиента] = @owner);
      `);
    if (!result.recordset.length) return res.status(409).json({ error: 'Заявка уже обработана или не найдена.' });
    res.sendStatus(204);
  });
}

requests.post('/:id/accept', allow('intake'), async (req, res) => {
  const data = req.body ?? {};
  const pool = await getDatabasePool();
  const result = await pool.request()
    .input('Заявка', sql.Int, number(req.params.id))
    .input('Принимающий', sql.Int, req.user.role === 'Мастер-приёмщик' ? req.user.id : number(data.advisor))
    .input('Вид_ремонта', sql.Int, number(data.repair))
    .input('Пробег', sql.Int, number(data.mileage))
    .input('Плановая_дата_закрытия', sql.Date, date(data.planned))
    .input('Срок_оплаты', sql.Date, date(data.due))
    .output('ID_заказа', sql.Int)
    .execute('dbo.P_ПРИНЯТЬ_ЗАЯВКУ');
  res.status(201).json({ id: result.output.ID_заказа });
});

requests.use((error, _req, res, next) => {
  if (error.number === 547) return res.status(400).json({ error: 'Проверьте даты и выбранные справочники.' });
  if (error.number >= 50000 && error.number < 60000) {
    return res.status(error.number === 53001 ? 409 : 400).json({ error: error.message });
  }
  next(error);
});

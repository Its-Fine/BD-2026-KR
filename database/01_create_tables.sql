use [BD-2026-KR];
go

create table dbo.[КАТЕГОРИЯ_ПОЛЬЗОВАТЕЛЯ] (
    [ID_категории] TINYINT identity(1,1) primary key,
    [Наименование] NVARCHAR(50) not null unique
);

-----------------------------------------------------------

create table dbo.[МАРКА_ТС] (
    [ID_марки] INT identity(1,1) primary key,
    [Наименование] NVARCHAR(50) not null unique
);

create table dbo.[МОДЕЛЬ_ТС] (
    [ID_модели] INT identity(1,1) primary key,
    [Наименование] NVARCHAR(50) not null,
    [FK_ID_марки] INT not null
        references dbo.[МАРКА_ТС] ([ID_марки]),
    unique ([FK_ID_марки], [Наименование])
);

create table dbo.[КЛАСС_ТС] (
    [ID_класса] TINYINT identity(1,1) primary key,
    [Наименование] NVARCHAR(50) not null unique
);

create table dbo.[ТИП_КУЗОВА] (
    [ID_типа_кузова] TINYINT identity(1,1) primary key,
    [Наименование] NVARCHAR(50) not null unique
);

-----------------------------------------------------------

create table dbo.[ОРГАНИЗАЦИЯ_СТО] (
    [ID_организации] INT identity(1,1) primary key,
    [Название] NVARCHAR(100) not null,
    [Адрес] NVARCHAR(100) unique not null,
    [Телефон] NVARCHAR(11) unique not null,
    [Плательщик_НДС] BIT not null
);
create table dbo.[ВИД_РЕМОНТА] (
    [ID_вида_ремонта] INT identity(1,1) primary key,
    [Наименование] NVARCHAR(100) not null unique
);
create table dbo.[ПРИЧИНА_ОБРАЩЕНИЯ] (
    [ID_причины] INT identity(1,1) primary key,
    [Наименование_причины] NVARCHAR(100) not null unique,
    [Описание] NVARCHAR(1000) null
);
create table dbo.[СПОСОБ_ОПЛАТЫ] (
    [ID_способа_оплаты] INT identity(1,1) primary key,
    [Наименование] NVARCHAR(100) unique not null
    check ([Наименование] in
        (N'Наличные', N'Банковская карта'))
);

-----------------------------------------------------------

create table dbo.[СПРАВОЧНИК_РАБОТ] (
    [Артикул] INT identity(1,1) primary key,
    [Наименование_работы] NVARCHAR(100) not null
);

create table dbo.[АКЦИЯ_НА_РАБОТЫ] (
    [ID_акции] INT identity(1,1) primary key,
    [Название] NVARCHAR(100) not null,
    [Процент_скидки] INT not null
        check ([Процент_скидки] between 0 and 100),
    [Дата_начала] DATE not null,
    [Дата_окончания] DATE null,
    [Активна] BIT not null,

    check ([Дата_окончания] is null or [Дата_окончания] >= [Дата_начала])
);

create table dbo.[НАДБАВКА] (
    [ID_надбавки] INT identity(1,1) primary key,
    [Наименование] NVARCHAR(100) not null unique,
    [Процент_надбавки] INT not null
        check ([Процент_надбавки] >= 0)
);


-----------------------------------------------------------


create table dbo.[ЕДИНИЦА_ИЗМЕРЕНИЯ] (
    [ID_ед_измерения] INT identity(1,1) primary key,
    [Наименование] NVARCHAR(100) not null unique
);

create table dbo.[НОМЕНКЛАТУРА_ЗАПЧАСТЕЙ] (
    [Артикул] INT identity(1,1) primary key,
    [Наименование] NVARCHAR(100) not null,
    [FK_ID_ед_измерения] INT not null
        references dbo.[ЕДИНИЦА_ИЗМЕРЕНИЯ] ([ID_ед_измерения])
);

create table dbo.[АКЦИЯ_НА_ЗАПЧАСТИ] (
    [ID_акции] INT identity(1,1) primary key,
    [Название] NVARCHAR(100) not null,
    [Процент_скидки] INT not null
        check ([Процент_скидки] between 0 and 100),
    [Дата_начала] DATE not null,
    [Дата_окончания] DATE null,
    [Активна] BIT not null,

    check ([Дата_окончания] is null or [Дата_окончания] >= [Дата_начала])
);


go


create table dbo.[ПОЛЬЗОВАТЕЛЬ] (
    [ID_пользователя] INT identity(1,1) primary key,
    [FK_ID_категории] TINYINT not null
        references dbo.[КАТЕГОРИЯ_ПОЛЬЗОВАТЕЛЯ] ([ID_категории]),
    [Фамилия] NVARCHAR(30) not null, 
    [Имя] NVARCHAR(30) not null, 
    [Отчество] NVARCHAR(30) null, 
    [Телефон] NVARCHAR(11) unique not null, 
    [Логин] NVARCHAR(100) unique not null, 
    [Пароль_хэш] NVARCHAR(255) not null, 
    [Статус_учётной_записи] NVARCHAR(20) not null
    check ([Статус_учётной_записи] in
        (N'Активна', N'Неактивна', N'Заблокирована')), 
    [Дата_регистрации] DATE not null
);
go


create table dbo.[КЛИЕНТ] (
    [ID_клиента] INT identity(1,1) primary key,
    [FK_ID_пользователя] INT not null unique
        references dbo.[ПОЛЬЗОВАТЕЛЬ] ([ID_пользователя]),
    [Тип_клиента] NVARCHAR(30) not null
        check ([Тип_клиента] in (N'Физическое лицо', N'Юридическое лицо')),
    [Наименование_организации] NVARCHAR(200) null,
    [ИНН_ЕДРПОУ] NVARCHAR(10) null,
    [Адрес] NVARCHAR(250) null,
    [FK_ID_клиента_плательщика] INT null
        references dbo.[КЛИЕНТ] ([ID_клиента]),
    check ([FK_ID_клиента_плательщика] is null or [FK_ID_клиента_плательщика] <> [ID_клиента]),
    check (
        [Тип_клиента] = N'Физическое лицо'
        or (
            [Тип_клиента] = N'Юридическое лицо'
            and len([ИНН_ЕДРПОУ]) in (8, 10)
            and [ИНН_ЕДРПОУ] collate Latin1_General_100_BIN2 not like N'%[^0-9]%'
            and [Наименование_организации] is not null
            and len(ltrim(rtrim([Наименование_организации]))) > 0
            and [ИНН_ЕДРПОУ] is not null
        )
    )
);

go

create table dbo.[ТРАНСПОРТНОЕ_СРЕДСТВО] (
    [Гос_номер] NVARCHAR(9) not null primary key
        check (
        (
            len([Гос_номер]) = 8
            and [Гос_номер] like N'[АВЕКМНОРСТУХ][0-9][0-9][0-9][АВЕКМНОРСТУХ][АВЕКМНОРСТУХ][0-9][0-9]'
        )
        or
        (
            len([Гос_номер]) = 9
            and [Гос_номер] like N'[АВЕКМНОРСТУХ][0-9][0-9][0-9][АВЕКМНОРСТУХ][АВЕКМНОРСТУХ][0-9][0-9][0-9]'
        )
    ),
    [VIN] NVARCHAR(17) unique not null
        check (len([VIN]) = 17 and [VIN] collate Latin1_General_100_BIN2 not like N'%[^A-HJ-NPR-Z0-9]%'), 
    [Год_выпуска] INT not null
        check ([Год_выпуска] between 1886 and year(getdate())),
    [Пробег_последний] INT not null
        check ([Пробег_последний] >= 0),
    [Цвет] NVARCHAR(20) null, 
    [Номер_кузова] NVARCHAR(30) null,
    [Номер_двигателя] NVARCHAR(30) null,
    [Номер_техпаспорта] NVARCHAR(30) null,
    [FK_ID_клиента] INT not null
        references dbo.[КЛИЕНТ] ([ID_клиента]),
    [FK_ID_модели] INT not null
        references dbo.[МОДЕЛЬ_ТС] ([ID_модели]),
    [FK_ID_класса] TINYINT not null
        references dbo.[КЛАСС_ТС] ([ID_класса]),
    [FK_ID_типа_кузова] TINYINT not null
        references dbo.[ТИП_КУЗОВА] ([ID_типа_кузова])
);

go

create table dbo.[ЗАКАЗ_НАРЯД] (
    [ID_заказ_наряда] INT identity(1,1) primary key,
    [FK_ID_клиента] INT not null
        references dbo.[КЛИЕНТ] ([ID_клиента]),
    [FK_Гос_номер] NVARCHAR(9) not null
        references dbo.[ТРАНСПОРТНОЕ_СРЕДСТВО] ([Гос_номер]),
    [FK_ID_пользователя_принимающего] INT not null
        references dbo.[ПОЛЬЗОВАТЕЛЬ] ([ID_пользователя]),
    [FK_ID_организации] INT not null
        references dbo.[ОРГАНИЗАЦИЯ_СТО] ([ID_организации]),
    [FK_ID_вида_ремонта] INT not null
        references dbo.[ВИД_РЕМОНТА] ([ID_вида_ремонта]),
    [FK_ID_причины] INT not null
        references dbo.[ПРИЧИНА_ОБРАЩЕНИЯ] ([ID_причины]),
    [FK_ID_способа_оплаты] INT not null
        references dbo.[СПОСОБ_ОПЛАТЫ] ([ID_способа_оплаты]),
    [Дата_оформления] DATE not null,
    [Срок_оплаты] DATE null,
    [Дата_закрытия] DATE null,
    [Статус] NVARCHAR(20) not null
        check ([Статус] in (
            N'Открыт', N'В работе', N'Закрыт', N'Отменён'
        )),
    [Пробег_на_дату_приёма] INT not null
        check ([Пробег_на_дату_приёма] >= 0),
    [Признак_начисления_НДС] BIT not null,
    [Сумма_без_НДС] DECIMAL(12,2) not null default 0
        check ([Сумма_без_НДС] >= 0),
    [НДС] DECIMAL(12,2) not null default 0
        check ([НДС] >= 0),
    [Общая_сумма_с_НДС] DECIMAL(12,2) not null default 0
        check ([Общая_сумма_с_НДС] >= 0),
    [Плановая_дата_закрытия] DATE null,

    check ([Плановая_дата_закрытия] is null or [Плановая_дата_закрытия] >= [Дата_оформления]),
    check ([Срок_оплаты] is null or [Срок_оплаты] >= [Дата_оформления]),
    check ([Дата_закрытия] is null or [Дата_закрытия] >= [Дата_оформления]),
    check ([Общая_сумма_с_НДС] = [Сумма_без_НДС] + [НДС]),
    check ([Признак_начисления_НДС] = 1 or [НДС] = 0)
);

go

create table dbo.[РАБОТА_В_ЗАКАЗ_НАРЯДЕ] (
    [ID_строки] INT identity(1,1) primary key,
    [FK_ID_заказ_наряда] INT not null
        references dbo.[ЗАКАЗ_НАРЯД] ([ID_заказ_наряда]),
    [FK_Артикул] INT not null
        references dbo.[СПРАВОЧНИК_РАБОТ] ([Артикул]),
    [FK_ID_пользователя_исполнителя] INT not null
        references dbo.[ПОЛЬЗОВАТЕЛЬ] ([ID_пользователя]),
    [Количество_нормо_часов] DECIMAL(8,2) not null
        check ([Количество_нормо_часов] > 0),
    [Цена_нормо_часа_на_момент_оформления] DECIMAL(12,2) not null
        check ([Цена_нормо_часа_на_момент_оформления] >= 0),
    [FK_ID_акции] INT null
        references dbo.[АКЦИЯ_НА_РАБОТЫ] ([ID_акции]),
    [Скидка_процент_снимок] DECIMAL(5,2) not null default 0
        check ([Скидка_процент_снимок] between 0 and 100),
    [Сумма_скидки] DECIMAL(12,2) not null default 0
        check ([Сумма_скидки] >= 0),
    [FK_ID_надбавки] INT null
        references dbo.[НАДБАВКА] ([ID_надбавки]),
    [Надбавка_процент_снимок] DECIMAL(5,2) not null default 0
        check ([Надбавка_процент_снимок] >= 0),
    [Итоговая_сумма_без_НДС] DECIMAL(12,2) not null
        check ([Итоговая_сумма_без_НДС] >= 0),
    check ([Сумма_скидки] <= round([Количество_нормо_часов] * [Цена_нормо_часа_на_момент_оформления] * (1 + [Надбавка_процент_снимок] / 100.0), 2))
);

go

create table dbo.[ЗАПЧАСТЬ_В_ЗАКАЗ_НАРЯДЕ] (
    [ID_строки] INT identity(1,1) primary key,
    [FK_ID_заказ_наряда] INT not null
        references dbo.[ЗАКАЗ_НАРЯД] ([ID_заказ_наряда]),
    [FK_Артикул] INT not null
        references dbo.[НОМЕНКЛАТУРА_ЗАПЧАСТЕЙ] ([Артикул]),
    [Количество] INT not null
        check ([Количество] > 0),
    [Цена_за_единицу_на_момент_оформления] DECIMAL(12,2) not null
        check ([Цена_за_единицу_на_момент_оформления] >= 0),
    [Источник_детали] NVARCHAR(50) not null
        check ([Источник_детали] in (N'СТО', N'Клиент')),
    [Скидка_процент_снимок] INT not null default 0
        check ([Скидка_процент_снимок] between 0 and 100),
    [Сумма_скидки] DECIMAL(12,2) not null default 0
        check ([Сумма_скидки] >= 0),
    [Сумма_без_НДС] DECIMAL(12,2) not null
        check ([Сумма_без_НДС] >= 0),
    [FK_ID_акции] INT null
        references dbo.[АКЦИЯ_НА_ЗАПЧАСТИ] ([ID_акции]),
    check ([Сумма_скидки] = round([Количество] * [Цена_за_единицу_на_момент_оформления] * [Скидка_процент_снимок] / 100.0, 2)),
    check ([Сумма_без_НДС] = [Количество] * [Цена_за_единицу_на_момент_оформления] - [Сумма_скидки])
);

go

create table dbo.[ОСТАТОК_НА_СКЛАДЕ] (
    [ID_остатка] INT identity(1,1) primary key,
    [FK_Артикул] INT not null unique
        references dbo.[НОМЕНКЛАТУРА_ЗАПЧАСТЕЙ] ([Артикул]),
    [Количество_в_наличии] INT not null default 0
        check ([Количество_в_наличии] >= 0),
    [Дата_обновления] DATETIME2 not null default sysdatetime(),
    [Минимальный_остаток] DECIMAL(10,2) not null default 5
        check ([Минимальный_остаток] >= 0)
);

go

create table dbo.[ОПЛАТА] (
    [ID_оплаты] INT identity(1,1) primary key,
    [FK_ID_заказ_наряда] INT not null unique
        references dbo.[ЗАКАЗ_НАРЯД] ([ID_заказ_наряда]),
    [FK_ID_способа_оплаты] INT not null
        references dbo.[СПОСОБ_ОПЛАТЫ] ([ID_способа_оплаты]),
    [Дата_оплаты] DATETIME2 null,
    [Сумма] DECIMAL(12,2) not null
        check ([Сумма] >= 0),
    [Статус_оплаты] NVARCHAR(30) not null
        check ([Статус_оплаты] in (
            N'Ожидает оплаты',
            N'Оплачено',
            N'Отменено'
        )),
    check ([Статус_оплаты] <> N'Оплачено' or [Дата_оплаты] is not null)
);

go

create table dbo.[ЦЕНА_РАБОТЫ_ИСТОРИЯ] (
    [ID_цены] INT identity(1,1) primary key,
    [FK_Артикул_работы] INT not null
        references dbo.[СПРАВОЧНИК_РАБОТ] ([Артикул]),
    [Цена_нормо_часа_без_НДС] DECIMAL(12,2) not null
        check ([Цена_нормо_часа_без_НДС] >= 0),
    [Дата_начала_действия] DATE not null,
    [Дата_окончания_действия] DATE null,

    check (
        [Дата_окончания_действия] is null
        or [Дата_окончания_действия] >= [Дата_начала_действия]
    ),

    unique ([FK_Артикул_работы], [Дата_начала_действия])
);

go

create table dbo.[ЦЕНА_ЗАПЧАСТИ_ИСТОРИЯ] (
    [ID_цены] INT identity(1,1) primary key,
    [FK_Артикул_запчасти] INT not null
        references dbo.[НОМЕНКЛАТУРА_ЗАПЧАСТЕЙ] ([Артикул]),
    [Цена_без_НДС] DECIMAL(12,2) not null
        check ([Цена_без_НДС] >= 0),
    [Дата_начала_действия] DATE not null,
    [Дата_окончания_действия] DATE null,

    check (
        [Дата_окончания_действия] is null
        or [Дата_окончания_действия] >= [Дата_начала_действия]
    ),

    unique ([FK_Артикул_запчасти], [Дата_начала_действия])
);

go

create table dbo.[ДВИЖЕНИЕ_СКЛАДА] (
    [ID_движения] INT identity(1,1) primary key,
    [FK_Артикул] INT not null
        references dbo.[НОМЕНКЛАТУРА_ЗАПЧАСТЕЙ] ([Артикул]),
    [Тип_движения] NVARCHAR(30) not null
        check ([Тип_движения] in (N'Поступление', N'Выдача', N'Корректировка', N'Корректировка расход')),
    [Количество] INT not null
        check ([Количество] > 0),
    [Дата_время] DATETIME2 not null default sysdatetime(),
    [FK_ID_заказ_наряда] INT null
        references dbo.[ЗАКАЗ_НАРЯД] ([ID_заказ_наряда]),
    [FK_ID_пользователя] INT not null
        references dbo.[ПОЛЬЗОВАТЕЛЬ] ([ID_пользователя]),
    [Примечание] NVARCHAR(500) null,

    check (
        [Тип_движения] <> N'Выдача'
        or [FK_ID_заказ_наряда] is not null
    )
);

go


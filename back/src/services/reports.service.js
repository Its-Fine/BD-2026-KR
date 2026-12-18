import { executeReport } from '../repositories/reports.repository.js';

// Только разрешённые отчёты из 08_analytics.sql. Из URL не берём имена процедур.
const reports = {
  revenue: ['P_ОТЧЁТ_ВЫРУЧКА', 'year'],
  mechanics: ['P_ОТЧЁТ_ВЫРАБОТКА_МЕХАНИКОВ', 'period'],
  popular: ['P_ОТЧЁТ_ТОП_РАБОТ', 'sort'],
  overdue: ['P_ОТЧЁТ_ПРОСРОЧЕННАЯ_ЗАДОЛЖЕННОСТЬ', 'minimum'],
  brands: ['P_ОТЧЁТ_СТАТИСТИКА_МАРОК', 'period'],
  shortage: ['P_ОТЧЁТ_МИНИМАЛЬНЫЕ_ОСТАТКИ', 'minimum'],
  inactive: ['P_ОТЧЁТ_НЕАКТИВНЫЕ_КЛИЕНТЫ', 'minimum'],
  deadlines: ['P_ОТЧЁТ_СРОКИ_РЕМОНТА', 'year'],
  repeat: ['P_ОТЧЁТ_ПОВТОРНЫЕ_ОБРАЩЕНИЯ', 'period'],
  reasons: ['P_ОТЧЁТ_ПРИЧИНЫ_ОБРАЩЕНИЙ', 'period'],
};

function invalid(message) {
  throw Object.assign(new Error(message), { statusCode: 400 });
}

function parseDate(value) {
  if (typeof value !== 'string' || !/^[1-9]\d{3}-\d{2}-\d{2}$/.test(value)) {
    invalid('Укажите даты в формате ГГГГ-ММ-ДД.');
  }
  const date = new Date(value + 'T00:00:00Z');
  if (Number.isNaN(date.getTime()) || date.toISOString().slice(0, 10) !== value) {
    invalid('Проверьте дату в выбранном периоде.');
  }
  return date;
}

export async function readReport(name, query, actor) {
  if (!Object.hasOwn(reports, name)) {
    throw Object.assign(new Error('Отчёт не найден.'), { statusCode: 404 });
  }

  const [procedure, filter] = reports[name];
  const params = {};
  if (filter === 'year') {
    // Процедуры используют первое января следующего года как верхнюю границу.
    if (typeof query.year !== 'string' || !/^[1-9]\d{3}$/.test(query.year) || query.year === '9999') {
      invalid('Укажите год от 1000 до 9998.');
    }
    params.year = Number(query.year);
  } else if (filter === 'period') {
    params.from = parseDate(query.from);
    params.to = parseDate(query.to);
    if (params.from > params.to) invalid('Дата начала позже даты окончания.');
  } else if (filter === 'minimum') {
    const value = query.minimum ?? { overdue: '1', shortage: '0', inactive: '12' }[name];
    if (typeof value !== 'string' || !/^\d{1,6}$/.test(value) ||
        (name !== 'shortage' && +value < 1) || (name === 'inactive' && +value > 1200)) {
      invalid('Проверьте порог отчёта.');
    }
    params.threshold = { overdue: 'Дней', shortage: 'Дефицит', inactive: 'Месяцев' }[name];
    params.minimum = Number(value);
  } else if (filter === 'sort') {
    params.sort = query.sort ?? 'Выручка';
    if (!['Выручка', 'Частота'].includes(params.sort)) invalid('Неизвестный вид сортировки.');
  }

  return executeReport(procedure, params, actor);
}

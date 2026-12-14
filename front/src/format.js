const prices = new Intl.NumberFormat('ru-RU', {
  minimumFractionDigits: 2, maximumFractionDigits: 2,
})

export function money(value) {
  return value == null ? '—' : prices.format(value)
}

export function date(value) {
  if (!value) return '—'
  return value.slice(0, 10).split('-').reverse().join('.')
}

export function formatValue(key, value) {
  if (value == null || value === '') return '—'
  if (key === 'Месяц') {
    return new Date(2000, value - 1, 1).toLocaleString('ru-RU', { month: 'long' })
  }
  if (typeof value === 'string' && /^\d{4}-\d{2}-\d{2}(T|$)/.test(value)) {
    const showTime = key === 'Дата_оплаты' || key === 'Дата_время'
    return date(value) + (showTime ? ' ' + value.slice(11, 16) : '')
  }
  if (/сумма|цена|выручка|задолженность$|^оплачено$|чек$|стоимость/i.test(key)) return money(value)
  if (key.startsWith('Процент_')) return value + ' %'
  return String(value)
}

import { useState } from 'react'
import { Orders } from './Orders'
import { date, formatValue } from './format'

const titles = {
  ID_заказ_наряда: 'Заказ', FK_ID_клиента: 'Код клиента', ID_клиента: 'Код клиента',
  ID_марки: 'Код марки', ID_причины: 'Код причины', ID_пользователя: 'Код сотрудника',
  Гос_номер: 'Госномер', Наименование_причины: 'Причина', Дата_время: 'Дата и время',
  Процент_закрытых_в_срок: 'В срок, %', Средняя_длительность_ремонта: 'Средний срок, дней',
  Средняя_длительность_обслуживания: 'Средний срок, дней', Пробег_км: 'Пробег, км',
  Нормо_часы: 'Нормо-часы', Цена_нормо_часа_без_НДС: 'Цена нормо-часа без НДС',
}

export function DataTable({ items, onOrder }) {
  const keys = Object.keys(items[0])
  return (
    <div className="sheet table-wrap" tabIndex={0} aria-label="Таблица данных">
      <table>
        <thead><tr>{keys.map(key =>
          <th key={key} scope="col">{titles[key] ?? key.replaceAll('_', ' ')}</th>
        )}</tr></thead>
        <tbody>
          {items.map((item, index) => (
            <tr key={index}>
              {keys.map(key => {
                const value = item[key]
                const link = (key === 'Заказ' || key === 'ID_заказ_наряда') && value != null
                return (
                  <td key={key} className={typeof value === 'number' ? 'number' : ''}>
                    {link ? <button className="text-button" onClick={() => onOrder(value)}>№ {value}</button>
                      : formatValue(key, value)}
                  </td>
                )
              })}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  )
}

const size = 10

export function Registry({ items, orders, onOrder, technical }) {
  const [search, setSearch] = useState('')
  const [status, setStatus] = useState('')
  const [page, setPage] = useState(0)
  const filter = search.trim().toLowerCase()
  const orderNumber = filter.match(/^№\s*(\d+)$/)?.[1]
  const matches = items.filter(item => {
    if (status && status !== item.status) return false
    if (!filter) return true
    if (orderNumber) {
      const id = orders ? item.id : item.Заказ
      return String(id) === orderNumber
    }
    const text = orders ? [item.id, date(item.createdDate), item.make, item.model, item.plateNumber,
      item.customer, item.repairType, item.status, item.totalWithVat].join(' ')
      : Object.entries(item).map(([key, value]) => formatValue(key, value)).join(' ')
    return text.toLowerCase().includes(filter)
  })
  const last = Math.max(0, Math.ceil(matches.length / size) - 1)
  const current = Math.min(page, last)
  const start = current * size
  const rows = matches.slice(start, start + size)
  return (
    <>
      <div className="toolbar">
        <input type="search" aria-label="Поиск" placeholder={orders && technical ? 'Заказ, автомобиль или вид ремонта' : orders ? 'Заказ, клиент или автомобиль' : 'Поиск по таблице'}
          value={search} onChange={event => { setSearch(event.target.value); setPage(0) }} />
        {orders && <select aria-label="Статус заказа" value={status}
          onChange={event => { setStatus(event.target.value); setPage(0) }}>
          <option value="">Все статусы</option>
          {[...new Set(items.map(item => item.status))].map(value =>
            <option key={value}>{value}</option>)}
        </select>}
      </div>
      {!rows.length ? <p className="notice">{items.length ? 'Ничего не найдено.' : 'Записей пока нет.'}</p>
        : orders ? <Orders technical={technical} rows={rows} onOrder={onOrder} /> : <DataTable items={rows} onOrder={onOrder} />}
      <div className="pagination">
        <span>{matches.length ? `${start + 1}–${start + rows.length} из ${matches.length}` : '0 записей'}</span>
        {last > 0 && <>
          <button className="secondary" disabled={!current} onClick={() => setPage(current - 1)}>Назад</button>
          <button className="secondary" disabled={current === last} onClick={() => setPage(current + 1)}>Далее</button>
        </>}
      </div>
    </>
  )
}

import { useState } from 'react'
import { DataTable } from './Registry'
import { date } from './format'
import { useData } from './api'

const reports = [
  ['revenue', 'Выручка по месяцам и видам ремонта', 'year'],
  ['mechanics', 'Выработка механиков', 'period'],
  ['popular', 'Топ-10 работ за последние 12 месяцев', 'sort'],
  ['overdue', 'Просроченная задолженность', 'minimum'],
  ['brands', 'Статистика по маркам', 'period'],
  ['shortage', 'Запчасти ниже минимального остатка', 'minimum'],
  ['inactive', 'Клиенты без визитов', 'minimum'],
  ['deadlines', 'Сроки ремонта', 'year'],
  ['repeat', 'Повторные обращения', 'period'],
  ['reasons', 'Причины обращений', 'period'],
]

function Report({ report, revision, onOrder }) {
  const [name, title, type] = report
  const [year] = useState(() => new Date().getFullYear())
  const [params, setParams] = useState(() => {
    if (type === 'year') return { year }
    if (type === 'period') return { from: year + '-01-01', to: year + '-12-31' }
    if (type === 'sort') return { sort: 'Выручка' }
    if (type === 'minimum') return { minimum: { overdue: 1, shortage: 0, inactive: 12 }[name] }
    return {}
  })
  const [run, setRun] = useState(0)
  const path = 'reports/' + name + '?' + new URLSearchParams(params)
  const { data, loading, error } = useData(path, revision + ':' + run)
  const threshold = { overdue: 'Дней просрочки от', shortage: 'Дефицит от', inactive: 'Без визитов более (мес.)' }[name]
  const caption = threshold ? threshold + ' ' + params.minimum : params.year ? params.year + ' г.' : params.from
    ? date(params.from) + ' — ' + date(params.to) : params.sort ? 'Сортировка по полю «' + params.sort + '»' : ''

  function submit(event) {
    event.preventDefault()
    setParams(Object.fromEntries(new FormData(event.currentTarget)))
    setRun(run + 1)
  }

  return (
    <>
      {type && <form className="toolbar" onSubmit={submit}>
        {type === 'minimum' && <label>{threshold}<input type="number" name="minimum" required
          min={name === 'shortage' ? 0 : 1} max={name === 'inactive' ? 1200 : 999999} defaultValue={params.minimum} /></label>}
        {type === 'year' && <label>Год<input type="number" name="year" required min="1000" max="9998" defaultValue={params.year} /></label>}
        {type === 'period' && <>
          <label>С<input type="date" name="from" required defaultValue={params.from} /></label>
          <label>По<input type="date" name="to" required defaultValue={params.to} /></label>
        </>}
        {type === 'sort' && <label>Сортировка<select name="sort" defaultValue={params.sort}>
          <option>Выручка</option><option>Частота</option>
        </select></label>}
        <button className="primary" disabled={loading}>Сформировать</button>
      </form>}
      <div className="heading">
        <div><h2><strong>{title}</strong></h2>{caption && <small>{caption}</small>}</div>
        {!loading && data?.items.length > 0 && <button className="secondary" onClick={() => window.print()}>Печать</button>}
      </div>
      {loading && <p role="status">Формируем отчёт…</p>}
      {error && <p role="alert">{error}</p>}
      {!loading && data && (data.items.length ? <DataTable items={data.items} onOrder={onOrder} />
        : <p className="notice">По условиям отчёта записей нет.</p>)}
    </>
  )
}

export function Reports({ revision, onOrder, allowed }) {
  const available = reports.filter(([name]) => allowed.includes('*') || allowed.includes(name))
  const [selected, setSelected] = useState(available[0][0])
  const report = available.find(([name]) => name === selected)
  return (
    <section className="reports">
      <label>Вид отчёта
        <select value={selected} onChange={event => setSelected(event.target.value)}>
          {available.map(([name, title]) => <option value={name} key={name}>{title}</option>)}
        </select>
      </label>
      <Report key={selected} report={report} revision={revision} onOrder={onOrder} />
    </section>
  )
}

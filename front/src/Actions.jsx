import { useState } from 'react'
import { apiFetch, useData } from './api'
import { money } from './format'

function Choice({ label, name, items, optional = false }) {
  return <label>{label}<select name={name} defaultValue="" required={!optional}>
    <option value="">{optional ? 'Нет' : 'Выберите…'}</option>
    {items.map(item => <option key={item.id} value={item.id}>{item.label}</option>)}
  </select></label>
}

function LineFields({ action, user }) {
  const { data, error } = useData('orders/options/' + action, 0)
  const [source, setSource] = useState('СТО')
  if (!data) return <p role="status">{error ?? 'Загрузка…'}</p>
  const work = action === 'work'
  return <>
    <Choice label={work ? 'Работа' : 'Запчасть'} name="code" items={data.items} />
    {work ? <>
      {user.role !== 'Автомеханик' && <Choice label="Исполнитель" name="mechanic" items={data.mechanics} />}
      <label>Нормо-часы<input type="number" step="0.01" min="0.01" max="999999.99" required name="hours" /></label>
      <Choice label="Надбавка" name="extra" items={data.extras} optional />
    </> : <>
      <label>Источник<select name="source" onChange={event => setSource(event.target.value)}>
        <option>СТО</option><option>Клиент</option>
      </select></label>
      <label>Количество<input name="quantity" required type="number" min="1" defaultValue="1" /></label>
    </>}
    {source === 'СТО' && <Choice label="Акция" name="discount" items={data.discounts} optional />}
  </>
}

const labels = {
  work: 'Добавить работу', part: 'Добавить запчасть', finalize: 'Оформить заказ',
  pay: 'Записать оплату', close: 'Закрыть заказ',
}

export function Actions({ order, user, onChanged }) {
  const [action, setAction] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  const available = []
  if (order.status === 'Открыт') available.push('work', 'part', 'finalize')
  if (['В работе', 'Закрыт'].includes(order.status) && order.payment?.status !== 'Оплачено') available.push('pay')
  if (order.status === 'В работе') available.push('close')
  const allowed = available.filter(key => user.rights.includes(key))
  if (!allowed.length) return null

  async function submit(event) {
    event.preventDefault()
    if (busy) return
    const values = Object.fromEntries(new FormData(event.currentTarget))
    if (action === 'pay') values.amount = order.totalWithVat
    if (action === 'finalize' && !order.vatApplied) values.vat = 0
    setBusy(true)
    setError('')
    try {
      const result = await apiFetch('/api/orders/' + order.id + '/' + action, {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(values),
      })
      if (!result.ok) return setError((await result.json()).error)
      setAction('')
      onChanged()
    } catch {
      setError('Нет ответа. Проверьте карточку перед повтором.')
    } finally { setBusy(false) }
  }

  return action ? <form className="intake order-action" onSubmit={submit}>
    <strong className="wide">{labels[action]}</strong>
    {['work', 'part'].includes(action) && <LineFields action={action} user={user} />}
    {action === 'finalize' && <>
      {order.vatApplied && <label>Ставка НДС, %<input type="number" name="vat" min="0" max="100" step="0.01" required /></label>}
      <span className="wide">Суммы зафиксируются. Добавить работы и детали после оформления будет нельзя.</span>
    </>}
    {action === 'pay' && <span className="wide">Подтвердите получение {money(order.totalWithVat)}. Способ оплаты — {order.paymentMethod}.</span>}
    {action === 'close' && <span className="wide">Подтвердите завершение ремонта по заказу № {order.id}.</span>}
    {error && <div className="wide" role="alert">{error}</div>}
    <button className="secondary" type="button" disabled={busy} onClick={() => { setError(''); setAction('') }}>Отмена</button>
    <button className="primary" disabled={busy}>{busy ? 'Сохранение…' : 'Подтвердить'}</button>
  </form> : <div className="order-buttons">{allowed.map(key =>
    <button key={key} className="secondary" onClick={() => setAction(key)}>{labels[key]}</button>)}</div>
}

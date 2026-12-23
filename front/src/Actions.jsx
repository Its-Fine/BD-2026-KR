import { useState } from 'react'
import { apiFetch, useData } from './api'
import { money } from './format'

function Choice({ label, name, items, optional = false, initial = "" }) {
  return <label>{label}<select name={name} defaultValue={initial} required={!optional}>
    <option value="">{optional ? 'Нет' : 'Выберите…'}</option>
    {items.map(item => <option key={item.id} value={item.id}>{item.label}</option>)}
  </select></label>
}

function EditFields({ order }) {
  const { data, error } = useData('intake/options', 0)
  if (!data) return <p role="status">{error ?? 'Загрузка…'}</p>
  return [['reason', 'Причина обращения', data.reasons, order.reason],
    ['repair', 'Вид ремонта', data.repairs, order.repairType],
    ['payment', 'Способ оплаты', data.payments, order.paymentMethod]].map(([name, label, items, value]) =>
    <Choice key={name} name={name} label={label} items={items} initial={items.find(i => i.label === value)?.id} />)
}

function LineFields({ action, warehouse }) {
  const { data, error } = useData('orders/options/' + action, 0)
  if (!data) return <p role="status">{error ?? 'Загрузка…'}</p>
  const work = action === 'work'
  return <>
    <Choice label={work ? 'Работа' : 'Запчасть'} name="code" items={data.items} />
    {work ? <>
      <Choice label="Исполнитель" name="mechanic" items={data.mechanics} />
      <label>Нормо-часы<input type="number" step="0.01" min="0.01" max="999999.99" required name="hours" /></label>
      <Choice label="Надбавка" name="extra" items={data.extras} optional />
    </> : <>
      {warehouse ? <input type="hidden" name="source" value="СТО" /> :
        <label>Источник<select name="source">
          <option>СТО</option><option>Клиент</option><option>Поставщик</option>
        </select></label>}
      <label>Количество<input name="quantity" required type="number" min="1" defaultValue="1" /></label>
    </>}
    {work && <Choice label="Акция" name="discount" items={data.discounts} optional />}
  </>
}

const labels = {
  cancel: 'Отменить заказ', finish: 'Подтвердить выполнение',
  complete: 'Отметить выполнение', editOrder: 'Изменить заказ',
  work: 'Добавить работу', part: 'Добавить запчасть', finalize: 'Оформить заказ',
  pay: 'Записать оплату', close: 'Закрыть заказ',
}

export function Actions({ order, user, onChanged }) {
  const [action, setAction] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  const warehouse = user.role === 'Кладовщик'
  const label = key => warehouse && key === 'part' ? 'Выдать со склада' : labels[key]
  const available = []
  if (order.status === 'Открыт') {
    available.push('editOrder', 'work', 'part')
    if (order.works.length || order.parts.length) available.push('finalize')
  }
  if (['В работе', 'Выполнен'].includes(order.status) && order.payment?.status !== 'Оплачено') available.push('pay')
  if (order.status === 'Открыт' && !order.parts.length && !order.works.some(w => w.actualHours)) available.push('cancel')
  if (order.status === 'В работе' && order.works.every(w => w.actualHours)) available.push('finish')
  if (order.status === 'Выполнен' && order.payment?.status === 'Оплачено') available.push('close')
  if (['Открыт', 'В работе'].includes(order.status) && order.works.length) available.push('complete')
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
      const result = await apiFetch('/api/orders/' + order.id + '/' + (action === 'editOrder' ? 'edit' : action), {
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
    <strong className="wide">{label(action)}</strong>
    {['work', 'part'].includes(action) && <LineFields action={action} warehouse={warehouse} />}
    {action === 'editOrder' && <EditFields order={order} />}
    {action === 'complete' && <>
      <Choice label="Назначенная работа" name="line" items={order.works.map(w => ({
        id: w.lineId, label: '№ ' + w.lineId + ' · ' + w.name + (w.actualHours ? ' · выполнено' : ''),
      }))} />
      <label>Фактические часы<input name="hours" type="number" step="0.01" min="0.01" max="999999.99" required /></label>
    </>}
    {action === 'finalize' && <>
      {order.vatApplied && <label>Ставка НДС, %<input type="number" name="vat" min="0" max="100" step="0.01" required /></label>}
      <span className="wide">Суммы зафиксируются. Добавить работы и детали после оформления будет нельзя.</span>
    </>}
    {action === 'pay' && <span className="wide">Подтвердите получение {money(order.totalWithVat)}. Способ оплаты — {order.paymentMethod}.</span>}
    {action === 'cancel' && <span className="wide">Отменить наряд № {order.id}? Он останется в журнале.</span>}
    {action === 'finish' && <span className="wide">Все работы приняты. Изменить фактические часы после подтверждения будет нельзя.</span>}
    {action === 'close' && <span className="wide">Подтвердите завершение ремонта по заказу № {order.id}.</span>}
    {error && <div className="wide" role="alert">{error}</div>}
    <button className="secondary" type="button" disabled={busy} onClick={() => { setError(''); setAction('') }}>Отмена</button>
    <button className="primary" disabled={busy}>{busy ? 'Сохранение…' : 'Подтвердить'}</button>
  </form> : <div className="order-buttons">{allowed.map(key =>
    <button key={key} className="secondary" onClick={() => setAction(key)}>{label(key)}</button>)}</div>
}

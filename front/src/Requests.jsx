import { useState } from 'react'
import { apiFetch, useData } from './api'
import { Choice } from './Intake'
import { date } from './format'

function Application({ options }) {
  return <>
    <Choice name="plate" label="Автомобиль" items={options.vehicles} />
    <Choice name="shop" label="Сервис" items={options.shops} />
    <Choice name="reason" label="Причина обращения" items={options.reasons} />
    <Choice name="payment" label="Способ оплаты" items={options.payments} />
    <label className="wide">Что случилось?
      <textarea name="description" rows={3} maxLength={1000} required placeholder="Опишите неисправность или нужные работы" />
    </label>
    <label>Желаемая дата (необязательно)<input type="date" name="preferred" /></label>
    <small>Дату визита нужно согласовать с СТО. Отправка заявки не бронирует время.</small>
  </>
}

function Acceptance({ options, item, user }) {
  return <>
    {user.role === 'Администратор' && <Choice name="advisor" label="Мастер-приёмщик" items={options.advisors} />}
    <Choice name="repair" label="Вид ремонта" items={options.repairs} />
    <label>Пробег при приёме, км<input name="mileage" type="number" min="0" required defaultValue={item.mileage} /></label>
    <label>Плановое закрытие (необязательно)<input name="planned" type="date" /></label>
    <label>Срок оплаты (необязательно)<input name="due" type="date" /></label>
    <small className="wide">Подтвердите приём автомобиля. Будет создан заказ-наряд.</small>
  </>
}

const buttons = {
  create: 'Отправить заявку', cancel: 'Подтвердить отмену', accept: 'Создать заказ-наряд', reject: 'Отправить отказ',
}

function RequestForm({ action, item, options, user, finish, back }) {
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  async function submit(event) {
    event.preventDefault()
    if (busy) return
    const values = Object.fromEntries(new FormData(event.currentTarget))
    setBusy(true)
    setError('')
    try {
      const suffix = item ? '/' + item.id + '/' + action : ''
      const response = await apiFetch('/api/requests' + suffix, {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(values),
      })
      const result = response.status === 204 ? {} : await response.json()
      if (!response.ok) return setError(result.error)
      finish(action, result.id)
    } catch {
      setError('Нет ответа сервера. Обновите список перед повтором.')
    } finally { setBusy(false) }
  }
  return <form className="intake request-form" onSubmit={submit}>
    {action === 'create' && <Application options={options} />}
    {action === 'accept' && <Acceptance options={options} item={item} user={user} />}
    {action === 'cancel' && <strong className="wide">Отменить заявку № {item.id}?</strong>}
    {action === 'reject' && <label className="wide">Причина отказа для клиента
      <textarea name="note" rows={2} maxLength={500} required />
    </label>}
    {error && <div role="alert" className="wide">{error}</div>}
    <button className="secondary" disabled={busy} type="button" onClick={back}>Назад</button>
    <button className="primary" disabled={busy}>{busy ? 'Сохранение…' : buttons[action]}</button>
  </form>
}

export function Requests({ user, revision, onOrder }) {
  const personal = user.rights.includes('apply')
  const [edit, setEdit] = useState(null)
  const [notice, setNotice] = useState('')
  const [version, setVersion] = useState(0)
  const [pending, setPending] = useState(false)
  const list = useData('requests', revision + ':' + version)
  const options = useData(personal ? 'requests/options' : 'intake/options', revision)
  const items = list.data?.items ?? []
  const rows = pending ? items.filter(row => row.status === 'Новая') : items
  function finish(action, id) {
    setEdit(null)
    setVersion(n => n + 1)
    setNotice({ create: 'Заявка № ' + id + ' отправлена', cancel: 'Заявка отменена',
      accept: 'Создан заказ-наряд № ' + id, reject: 'Заявка отклонена' }[action])
    if (action !== 'create') setPending(false)
    if (action === 'accept') onOrder(id)
  }
  function change(action, item) {
    setNotice('')
    setEdit(action ? { action, id: item?.id } : null)
  }
  const form = item => <RequestForm key={edit.action} action={edit.action} item={item}
    options={options.data} user={user} finish={finish} back={() => change(null)} />

  return <section className="requests">
    {list.loading && <p role="status">Загружаем заявки…</p>}
    {(options.error || list.error) && <p role="alert">{options.error || list.error}</p>}
    {notice && <p className="success" role="status">{notice}</p>}
    {personal && options.data && (options.data.vehicles.length
      ? edit?.action === 'create' ? <div className="notice"><h2>Заявка на ремонт</h2>{form()}</div>
        : <button className="primary create" onClick={() => change('create')}>+ Подать заявку</button>
      : <div className="notice">Для заявки сначала <a className="text-button" href="#vehicles">добавьте автомобиль</a>.</div>)}
    {items.length > 0 && <>
      <div className="tabs">
        <button aria-pressed={!pending} onClick={() => setPending(false)}>Все ({items.length})</button>
        <button aria-pressed={pending} onClick={() => setPending(true)}>Новые ({items.filter(r => r.status === 'Новая').length})</button>
      </div>
      {rows.map(item => <article className="notice" key={item.id}>
        <header><strong>№ {item.id} · {date(item.created)}</strong><span className="status" data-state={item.status}>{item.status}</span></header>
        <h3>{item.car} · {item.plate}</h3>
        {!personal && <p>{item.customer} · {item.phone}</p>}
        <p><strong>{item.reason}</strong></p>
        <p className="description">{item.description}</p>
        <small>{item.shop} · {item.address}{personal && ' · ' + item.contact}</small>
        <small>Оплата — {item.payment}{item.preferred && ' · Желаемая дата ' + date(item.preferred)}</small>
        {item.rejection && <p>Причина отказа — {item.rejection}</p>}
        {item.orderId && <button className="text-button" onClick={() => onOrder(item.orderId)}>
          Заказ-наряд № {item.orderId} · {item.orderStatus}
        </button>}
        {item.status === 'Новая' && (edit?.id === item.id && options.data ? form(item) :
          <div className="order-buttons">
            {personal ? <button className="secondary" onClick={() => change('cancel', item)}>Отменить заявку</button>
              : <>
                <button className="primary" disabled={!options.data} onClick={() => change('accept', item)}>Принять автомобиль</button>
                <button className="secondary" onClick={() => change('reject', item)}>Отклонить</button>
              </>}
          </div>)}
      </article>)}
    </>}
    {list.data && !rows.length && (items.length > 0 || !personal || options.data?.vehicles.length > 0) &&
      <p>{pending ? 'Новых заявок нет.' : 'Пока нет заявок.'}</p>}
  </section>
}

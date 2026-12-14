import { useEffect, useRef, useState } from 'react'
import { apiFetch, useData } from './api'

const actions = {
  clients: ['Добавить клиента', 'Регистрация клиента', 'Зарегистрировать'],
  vehicles: ['Добавить автомобиль', 'Новый автомобиль', 'Добавить'],
  orders: ['Создать заказ-наряд', 'Новый заказ-наряд', 'Создать'],
}

function Field({ name, label, optional, ...props }) {
  return <label>{label}<input required={!optional} name={name} {...props} /></label>
}

export function Choice({ name, label, items, ...props }) {
  return (
    <label>{label}
      <select required name={name} defaultValue="" {...props}>
        <option value="" disabled>Выберите…</option>
        {items.map(item => <option key={item.id} value={item.id}>{item.label}</option>)}
      </select>
    </label>
  )
}

export function Client({ self = false }) {
  const [legal, setLegal] = useState(false)
  return <>
    <label className="wide">Тип клиента
      <select name="kind" onChange={event => setLegal(event.target.value === 'Юридическое лицо')}>
        <option>Физическое лицо</option><option>Юридическое лицо</option>
      </select>
    </label>
    {legal && <>
      <Field name="company" label="Название организации" maxLength={200} />
      <Field name="taxId" label="ИНН / ЕДРПОУ" placeholder="8 или 10 цифр" maxLength={10} />
      <strong className="wide">Представитель организации</strong>
    </>}
    <Field name="surname" label="Фамилия" maxLength={30} />
    <Field name="firstName" label="Имя" maxLength={30} />
    <Field name="middleName" label="Отчество (если есть)" optional maxLength={30} />
    <Field name="phone" label="Телефон" type="tel" placeholder="10 или 11 цифр" maxLength={25} />
    <Field name="address" label="Адрес (необязательно)" optional maxLength={250} />
    <strong className="wide">Учётная запись клиента</strong>
    <Field name="login" label="Логин" autoComplete="username" maxLength={100} />
    <Field name="password" label="Пароль" type="password" autoComplete="new-password"
      minLength={12} maxLength={128} placeholder="От 12 символов" />
    {self ? <Field name="confirm" label="Повторите пароль" type="password" autoComplete="new-password" maxLength={128} />
      : <small className="wide">Клиент сможет войти и увидеть свои заказы.</small>}
  </>
}

function Vehicle({ data }) {
  return <>
    {data.clients && <Choice name="client" label="Владелец" items={data.clients} />}
    <Choice name="model" label="Марка и модель" items={data.models} />
    <Field name="plate" label="Госномер (кириллица)" placeholder="А123ВС77" maxLength={9} />
    <Field name="vin" label="VIN" minLength={17} maxLength={17} placeholder="17 символов" />
    <Choice name="classId" label="Класс" items={data.classes} />
    <Choice name="body" label="Тип кузова" items={data.bodies} />
    <Field name="year" type="number" label="Год выпуска" />
    <Field name="mileage" type="number" label="Пробег, км" min="0" />
    <Field name="color" label="Цвет (необязательно)" optional maxLength={20} />
  </>
}

function Order({ data, user }) {
  const [owner, setOwner] = useState('')
  const [plate, setPlate] = useState('')
  const vehicles = data.vehicles.filter(item => String(item.owner) === owner)
  const car = vehicles.find(item => item.id === plate)
  return <>
    <Choice name="client" label="Клиент" items={data.clients}
      onChange={event => { setOwner(event.target.value); setPlate('') }} />
    <Choice key={'owner-' + owner} name="plate" label="Автомобиль" items={vehicles}
      onChange={event => setPlate(event.target.value)} />
    {owner && !vehicles.length && <small className="wide">Сначала добавьте автомобиль в разделе «Автомобили».</small>}
    <Field key={'car-' + owner + plate} name="mileage" type="number" label="Пробег при приёме, км" defaultValue={car?.mileage} min="0" />
    <Choice name="advisor" label="Мастер-приёмщик" items={user.role === 'Мастер-приёмщик' ? data.advisors.filter(item => item.id === user.id) : data.advisors} />
    <Choice name="shop" label="СТО" items={data.shops} />
    <Choice name="repair" label="Вид ремонта" items={data.repairs} />
    <Choice name="reason" label="Причина обращения" items={data.reasons} />
    <Choice name="payment" label="Способ оплаты" items={data.payments} />
    <Field name="planned" type="date" label="Плановое закрытие (необязательно)" optional />
    <Field name="due" type="date" label="Срок оплаты (необязательно)" optional />
  </>
}

function VehicleOrOrder({ path, user }) {
  const { data, error } = useData(user.rights.includes('apply') ? 'requests/options' : 'intake/options', 0)
  if (error) return <p role="alert">{error}</p>
  if (!data) return <p role="status">Загружаем справочники…</p>
  return path === 'vehicles' ? <Vehicle data={data} /> : <Order user={user} data={data} />
}

export function Intake({ path, onSaved, user }) {
  const dialog = useRef(null)
  const [open, setOpen] = useState(false)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  useEffect(() => {
    if (open) dialog.current.showModal()
  }, [open])
  if (!Object.hasOwn(actions, path)) return null
  const [action, title, submit] = actions[path]

  async function save(event) {
    event.preventDefault()
    if (busy) return
    const values = Object.fromEntries(new FormData(event.currentTarget))
    if (path !== 'clients' && !values.client && !values.model) return
    setBusy(true)
    setError('')
    try {
      const response = await apiFetch('/api/' + path, {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(values),
      })
      const result = await response.json()
      if (!response.ok) return setError(result.error)
      setOpen(false)
      onSaved(result.id)
    } catch {
      setError('Нет ответа сервера. Перед повтором проверьте список записей.')
    } finally {
      setBusy(false)
    }
  }

  return <>
    <button className="primary create" onClick={() => { setError(''); setOpen(true) }}>+ {action}</button>
    {open && <dialog ref={dialog} aria-labelledby="create-title"
      onCancel={event => busy ? event.preventDefault() : setOpen(false)}>
      <div className="heading">
        <h2 id="create-title"><strong>{title}</strong></h2>
        <button className="secondary" disabled={busy} onClick={() => setOpen(false)}>Отмена</button>
      </div>
      <form className="intake" onSubmit={save}>
        {path === 'clients' ? <Client /> : <VehicleOrOrder user={user} path={path} />}
        {error && <div role="alert" className="wide">{error}</div>}
        <button className="primary wide" disabled={busy}>{busy ? 'Сохранение…' : submit}</button>
      </form>
    </dialog>}
  </>
}

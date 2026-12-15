import { useState } from 'react'
import { apiFetch, useData } from './api'
import { Choice, Client } from './Intake'

function SaveForm({ path, onSaved, children }) {
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  async function submit(event) {
    event.preventDefault()
    if (busy) return
    const values = Object.fromEntries(new FormData(event.currentTarget))
    setError('')
    setBusy(true)
    try {
      const result = await apiFetch('/api/' + path, {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(values),
      })
      if (!result.ok) return setError((await result.json()).error)
      onSaved()
    } catch {
      setError('Нет ответа сервера. Проверьте данные перед повтором.')
    } finally { setBusy(false) }
  }
  return <form className="intake notice" onSubmit={submit}>
    {children}
    {error && <div role="alert" className="wide">{error}</div>}
    <button className="primary" disabled={busy}>{busy ? 'Сохранение…' : 'Сохранить'}</button>
  </form>
}

function AccountForm({ roles, item, onSaved }) {
  const [role, setRole] = useState(item?.role ?? '')
  const choices = item ? roles.filter(r => (r === 'Заказчик') === (item.role === 'Заказчик')) : roles
  return <SaveForm path={item ? 'accounts/' + item.id : 'accounts'} onSaved={onSaved}>
    <strong className="wide">{item ? item.name + ' · ' + item.login : 'Новая учётная запись'}</strong>
    <Choice name="role" label="Роль" items={choices.map(id => ({ id, label: id }))}
      defaultValue={role} onChange={event => setRole(event.target.value)} />
    {item ? <label>Статус<select name="status" defaultValue={item.status}>
      <option>Активна</option><option>Неактивна</option><option>Заблокирована</option>
    </select></label> : role === 'Заказчик' ? <Client /> : <>
      <label>Фамилия<input name="surname" required maxLength={30} /></label>
      <label>Имя<input name="firstName" required maxLength={30} /></label>
      <label>Отчество<input name="middleName" maxLength={30} /></label>
      <label>Телефон<input name="phone" type="tel" placeholder="10 или 11 цифр" required maxLength={25} /></label>
      <label>Логин<input name="login" required maxLength={100} /></label>
      <label>Пароль<input name="password" autoComplete="new-password" type="password" required minLength={12} maxLength={128} /></label>
    </>}
  </SaveForm>
}

export function Accounts({ user, revision }) {
  const [version, setVersion] = useState(0)
  const [edit, setEdit] = useState(null)
  const [search, setSearch] = useState('')
  const { data, error } = useData('accounts', revision + ':' + version)
  if (!data) return <p role="status">{error ?? 'Загрузка…'}</p>
  function saved() {
    setVersion(n => n + 1)
    setEdit(null)
  }
  return <section className="requests">
    <div className="heading">
      <input type="search" aria-label="Поиск пользователей" placeholder="Имя, логин или роль" value={search}
        onChange={event => setSearch(event.target.value)} />
      <button className="primary" onClick={() => setEdit(edit ? null : 'new')}>{edit ? 'Отмена' : '+ Создать'}</button>
    </div>
    {edit === 'new' && <AccountForm roles={data.roles} onSaved={saved} />}
    {version > 0 && !edit && <p className="success" role="status">Изменения сохранены.</p>}
    {data.items.filter(row => [row.name, row.login, row.role].join(' ').toLowerCase().includes(search.trim().toLowerCase()))
      .map(row => edit === row.id ? <div key={row.id}>
        <button className="secondary" onClick={() => setEdit(null)}>Отмена</button>
        <AccountForm roles={data.roles} item={row} onSaved={saved} />
      </div> : <article className="notice" key={row.id}>
        <header><strong>{row.name} · {row.login}</strong>
          {row.id !== user.id && <button className="secondary" onClick={() => setEdit(row.id)}>Изменить</button>}
        </header>
        <small>{row.role} · {row.status}</small>
      </article>)}
  </section>
}

export function Inventory({ items, onSaved }) {
  const [action, setAction] = useState('')
  const [saved, setSaved] = useState(false)
  const { data, error } = useData('inventory/units', 0)
  return <section className="requests">
    <button className="primary create" onClick={() => { setSaved(false); setAction(action ? '' : 'receive') }}>
      {action ? 'Отмена' : 'Складская операция'}
    </button>
    {saved && <p className="success" role="status">Операция проведена.</p>}
    {action && <SaveForm path="inventory" onSaved={() => { setSaved(true); setAction(''); onSaved() }}>
      <label>Операция<select name="action" value={action} onChange={event => setAction(event.target.value)}>
        <option value="receive">Поступление</option><option value="new">Новая запчасть</option>
        <option value="increase">Корректировка в плюс</option><option value="decrease">Корректировка в минус</option>
        <option value="minimum">Минимальный остаток</option><option value="price">Изменение цены</option>
      </select></label>
      {action === 'new' ? <>
        <label>Наименование<input name="name" required maxLength={100} /></label>
        {data ? <Choice name="unit" label="Единица измерения" items={data} /> : <p role="status">{error ?? 'Загрузка…'}</p>}
      </> : <Choice label="Запчасть" name="code" items={items.map(row => ({
        id: row.Артикул, label: row.Артикул + ' · ' + row.Запчасть + ' · остаток ' + row.Остаток,
      }))} />}
      {['price','new'].includes(action) && <label>Цена без НДС<input type="number" name="price" required step="0.01" min="0.01" /></label>}
      {['minimum','new'].includes(action) && <label>Минимальный остаток<input type="number" name="minimum" required min="0" /></label>}
      {['increase','decrease','receive'].includes(action) && <label>Количество<input type="number" name="quantity" required min="1" /></label>}
    </SaveForm>}
  </section>
}

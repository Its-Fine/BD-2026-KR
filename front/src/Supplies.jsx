import { useState } from 'react'
import { apiFetch, useData } from './api'
import { Choice } from './Intake'

export function Supplies({ items, revision }) {
  const [version, setVersion] = useState(0)
  const { data, error } = useData('inventory/supplies', revision + ':' + version)
  const [selected, setSelected] = useState('')
  const [message, setMessage] = useState('')
  const [busy, setBusy] = useState(false)
  const draft = data?.find(item => String(item.id) === selected)
  const parts = items.map(row => ({ id: row.Артикул, label: row.Артикул + ' · ' + row.Запчасть }))
  async function submit(event) {
    event.preventDefault()
    if (busy) return
    const action = event.nativeEvent.submitter?.value || (selected ? 'update' : 'create')
    if (action === 'delete' && !window.confirm('Удалить черновик № ' + selected + '?')) return
    const values = Object.fromEntries(new FormData(event.currentTarget))
    setBusy(true)
    setMessage('')
    try {
      const response = await apiFetch('/api/inventory/supplies', {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ ...values, action, id: selected }),
      })
      const result = await response.json()
      if (!response.ok) return setMessage(result.error)
      setMessage('Черновик № ' + result.id + (action === 'delete' ? ' удалён' : ' сохранён'))
      setSelected('')
      setVersion(n => n + 1)
    } catch { setMessage('Сервер не подтвердил операцию.') }
    finally { setBusy(false) }
  }
  return <details className="notice supplies">
    <summary>Заявки поставщикам · черновики ({data?.length ?? 0})</summary>
    {error && <p role="alert">{error}</p>}
    {data && <form className="intake" onSubmit={submit}>
      <label className="wide">Заявка<select value={selected} disabled={busy}
        onChange={event => { setSelected(event.target.value); setMessage('') }}>
        <option value="">Новая заявка</option>
        {data.map(row => <option key={row.id} value={row.id}>№ {row.id} · {row.supplier} · арт. {row.code} × {row.quantity}</option>)}
      </select></label>
      <div className="intake wide" key={selected + ':' + version}>
        <Choice name="code" label="Запчасть" items={parts} defaultValue={draft?.code ?? ''} />
        <label>Поставщик<input name="supplier" required maxLength={100} defaultValue={draft?.supplier} /></label>
        <label>Количество<input name="quantity" type="number" min="1" required defaultValue={draft?.quantity ?? 1} /></label>
      </div>
      <button className="primary" disabled={busy || (selected !== '' && !draft)} value={selected ? 'update' : 'create'}>
        {selected ? 'Сохранить изменения' : 'Добавить заявку'}
      </button>
      {draft && <button className="secondary" disabled={busy} value="delete" formNoValidate>Удалить черновик</button>}
    </form>}
    {message && <p role="status">{message}</p>}
  </details>
}

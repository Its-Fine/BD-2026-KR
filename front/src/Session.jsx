import { useState, useEffect } from 'react'

export function Session({ children }) {
  const [user, setUser] = useState()
  const [message, setMessage] = useState('')
  const [busy, setBusy] = useState(false)
  useEffect(() => {
    let active = true
    const reset = () => setUser(null)
    window.addEventListener('session-end', reset)
    fetch('/api/me').then(async response => {
      const account = response.ok ? await response.json() : null
      if (active) setUser(account)
    }).catch(reset)
    return () => {
      active = false
      window.removeEventListener('session-end', reset)
    }
  }, [])

  async function submit(event) {
    event.preventDefault()
    if (busy) return
    const values = user ? {} : Object.fromEntries(new FormData(event.currentTarget))
    const body = JSON.stringify(values)
    setBusy(true)
    setMessage('')
    try {
      const response = await fetch(user ? '/api/logout' : '/api/login', {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body,
      })
      if (!response.ok) return setMessage((await response.json()).error)
      if (user) return setUser(null)
      const me = await fetch('/api/me')
      if (!me.ok) throw new Error()
      setUser(await me.json())
    } catch {
      setMessage('Нет подтверждения от сервера.')
    } finally {
      setBusy(false)
    }
  }
  if (user === undefined) return null
  if (user) return <>{message && <p role="alert">{message}</p>}{children(user, submit)}</>
  return <main className="login">
    <form onSubmit={submit}>
      <div className="brand"><strong>СТО</strong> Автосервис</div>
      <h1><strong>Вход</strong> в систему</h1>
      <label>Логин<input name="login" autoComplete="username" required maxLength={100} /></label>
      <label>Пароль<input name="password" type="password" autoComplete="current-password" required maxLength={128} /></label>
      {message && <div role="alert">{message}</div>}
      <button className="primary" disabled={busy}>{busy ? 'Входим…' : 'Войти'}</button>
    </form>
  </main>
}

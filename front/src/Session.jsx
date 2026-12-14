import { Client } from './Intake'
import { useState, useEffect } from 'react'

export function Session({ children }) {
  const [user, setUser] = useState()
  const [message, setMessage] = useState('')
  const [register, setRegister] = useState(window.location.hash === '#register')
  const [busy, setBusy] = useState(false)
  useEffect(() => {
    let active = true
    function navigate() {
      setRegister(window.location.hash === '#register')
      setMessage('')
    }
    window.addEventListener('hashchange', navigate)
    const reset = () => setUser(null)
    window.addEventListener('session-end', reset)
    fetch('/api/me').then(async response => {
      const account = response.ok ? await response.json() : null
      if (active) setUser(account)
    }).catch(reset)
    return () => {
      active = false
      window.removeEventListener('session-end', reset)
      window.removeEventListener('hashchange', navigate)
    }
  }, [])

  async function submit(event) {
    event.preventDefault()
    if (busy) return
    const values = user ? {} : Object.fromEntries(new FormData(event.currentTarget))
    if (register && !user && values.password !== values.confirm) return setMessage('Пароли не совпадают.')
    delete values.confirm
    const body = JSON.stringify(values)
    let created = false
    setBusy(true)
    setMessage('')
    try {
      const response = await fetch(user ? '/api/logout' : register ? '/api/register' : '/api/login', {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body,
      })
      if (!response.ok) return setMessage((await response.json()).error)
      if (user) return setUser(null)
      created = register
      if (register) {
        window.history.replaceState(null, '', '#overview')
        setRegister(false)
      }
      const me = await fetch('/api/me')
      if (!me.ok) throw new Error()
      setUser(await me.json())
    } catch {
      setMessage(created ? 'Клиент зарегистрирован. Войдите с новым логином и паролем.'
        : 'Сервер не подтвердил операцию. Проверьте подключение.')
    } finally {
      setBusy(false)
    }
  }
  if (user === undefined) return null
  if (user) return <>{message && <p role="alert">{message}</p>}{children(user, submit)}</>
  if (register) return <main className="login signup">
    <form key="signup" onSubmit={submit}>
      <div className="brand"><strong>СТО</strong> Автосервис</div>
      <h1><strong>Регистрация</strong> клиента</h1>
      <div className="intake"><Client self /></div>
      {message && <div role="alert">{message}</div>}
      <button className="primary" disabled={busy}>{busy ? 'Создаём кабинет…' : 'Зарегистрироваться'}</button>
      <a className="switch" href="#login">Уже есть аккаунт? <b>Войти</b></a>
    </form>
  </main>
  return <main className="login">
    <form onSubmit={submit}>
      <div className="brand"><strong>СТО</strong> Автосервис</div>
      <h1><strong>Вход</strong> в систему</h1>
      <label>Логин<input name="login" autoComplete="username" required maxLength={100} /></label>
      <label>Пароль<input name="password" type="password" autoComplete="current-password" required maxLength={128} /></label>
      {message && <div role="alert">{message}</div>}
      <button className="primary" disabled={busy}>{busy ? 'Входим…' : 'Войти'}</button>
      <a className="switch" href="#register">Новый клиент? <b>Зарегистрироваться</b></a>
      <details><summary>Первый вход в учебную базу</summary>
        <p>Для тестовой записи задай пароль командой <code>npm run setup</code> в папке <code>back</code>.
          Зарегистрированные клиенты используют пароль, заданный при регистрации.</p>
      </details>
    </form>
  </main>
}

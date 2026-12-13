import { useEffect, useRef, useState } from 'react'
import repair from './assets/repair.webp'
import car from './assets/car.webp'
import parts from './assets/parts.webp'
import './App.css'

const sections = [
  { title: 'Заказ-наряды', icon: 'orders', image: repair, message: 'Список заказ-нарядов пока не подключён к серверу.' },
  { title: 'Клиенты', icon: 'clients', message: 'Справочник клиентов пока не подключён к серверу.' },
  { title: 'Автомобили', icon: 'car', image: car, message: 'Список автомобилей пока не подключён к серверу.' },
  { title: 'Склад', icon: 'parts', image: parts, message: 'Данные об остатках запчастей пока недоступны.' },
  { title: 'Оплаты', icon: 'payments', message: 'Журнал оплат пока не подключён к серверу.' },
]

const icons = {
  overview: <path d="M3 3h7v7H3zM14 3h7v7h-7zM3 14h7v7H3zM14 14h7v7h-7z" />,
  orders: <><rect x="8" y="2" width="8" height="4" rx="1"/><path d="M8 4H4v18h16V4h-4M8 11h8m-8 5h6"/></>,
  clients: <><circle cx="9" cy="8" r="4"/><path d="M2 20a7 6 0 0 1 14 0m0-16a4 4 0 0 1 0 8m2 3q4 1 4 5"/></>,
  car: <path d="M2 18v-6l3-7h14l3 7v6H2Zm2 0v2m16-2v2M3 11h18M6 14.5h2m8 0h2"/>,
  parts: <path d="M12 2 3 7v10l9 5 9-5V7ZM3 7l9 5 9-5m-9 5v10M7.5 4.5l9 5"/>,
  payments: <><rect x="2" y="5" width="20" height="14" rx="2"/><path d="M2 10h20M6 15h4"/></>,
  user: <><circle cx="12" cy="7.5" r="4.5"/><path d="M3 21a9 7 0 0 1 18 0Z"/></>,
  refresh: <path d="M20 10a8.3 8.3 0 1 0-.7 6M20 4v6h-6" />,
  close: <path d="M5 5l14 14M5 19 19 5"/>,
  menu: <path d="M2 5h20M2 12h20M2 19h20"/>,
}

function Icon({ name, size = 20 }) {
  return (
    <svg aria-hidden="true" width={size} height={size} viewBox="0 0 24 24"
      fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round">
      {icons[name]}
    </svg>
  )
}

async function checkService(url, signal) {
  try {
    const response = await fetch(url, { signal, cache: 'no-store' })
    if (!response.ok) return null
    const data = await response.json()
    return data.status === 'ok' ? data : null
  } catch {
    return null
  }
}

function useHealth() {
  const [results, setResults] = useState(null)
  const [request, setRequest] = useState(0)

  useEffect(() => {
    const controller = new AbortController()
    const signal = AbortSignal.any([controller.signal, AbortSignal.timeout(10000)])

    Promise.all([
      checkService('/api/health', signal),
      checkService('/api/health/database', signal),
    ]).then(([api, sql]) => {
      if (!controller.signal.aborted) {
        setResults({ api, database: sql?.database })
      }
    })

    return () => controller.abort()
  }, [request])

  function refresh() {
    setResults(null)
    setRequest(value => value + 1)
  }

  return { results, refresh }
}

function App() {
  const { results, refresh } = useHealth()
  const [menuOpen, setMenuOpen] = useState(false)
  const [section, setSection] = useState(null)
  const dialog = useRef(null)

  let message = 'Журнал заказ-нарядов пока не подключён к серверу.'
  if (results && !results.api) {
    message = 'Нет связи с сервером. Попробуйте обновить данные позже.'
  } else if (results && results.database?.status !== 'connected') {
    message = 'База данных недоступна. Попробуйте обновить данные позже.'
  }

  function openSection(item) {
    setSection(item)
    setMenuOpen(false)
    dialog.current.showModal()
  }

  return (
    <>
      <aside className="sidebar">
        <a className="brand" href="./" aria-label="СТО Автосервис">
          <strong>СТО</strong> Автосервис
        </a>
        <button className="menu-toggle" type="button" aria-controls="sections"
          aria-expanded={menuOpen} onClick={() => setMenuOpen(!menuOpen)}>
          <Icon name={menuOpen ? 'close' : 'menu'} />Меню
        </button>
        <nav id="sections" className={menuOpen ? 'open' : ''} aria-label="Разделы">
          <a href="./" aria-current="page"><Icon name="overview" />Обзор</a>
          {sections.map(item => (
            <button type="button" key={item.title} onClick={() => openSection(item)}>
              <Icon name={item.icon} />{item.title}
            </button>
          ))}
        </nav>
        <div className="profile"><Icon name="user" size={23} />Администратор</div>
      </aside>

      <main>
        <header className="topbar">
          <h1><strong>Обзор</strong> автосервиса</h1>
          <button type="button" onClick={refresh} disabled={!results} aria-label="Обновить данные">
            <Icon name="refresh" />
            <span>{results ? 'Обновить данные' : 'Обновляем…'}</span>
          </button>
        </header>

        <section aria-labelledby="orders-title">
          <h2 id="orders-title">Последние <strong>заказ-наряды</strong></h2>
          <div className="orders-empty" role="status">
            <Icon name="orders" size={28} />
            <span>{message}</span>
          </div>
        </section>
      </main>

      <dialog ref={dialog} aria-labelledby="section-name">
        <button type="button" aria-label="Закрыть" onClick={() => dialog.current.close()}>
          <Icon name="close" size={24} />
        </button>
        {section?.image && <img src={section.image} alt="" />}
        <h2 id="section-name">{section?.title}</h2>
        <p>{section?.message}</p>
      </dialog>
    </>
  )
}

export default App

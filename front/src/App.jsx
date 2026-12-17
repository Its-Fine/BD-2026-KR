import { Supplies } from './Supplies'
import { Accounts, Inventory } from './Management'
import { Requests } from './Requests'
import { Session } from './Session'
import { useEffect, useState } from 'react'
import { useData } from './api'
import { OrderDialog, Overview } from './Orders'
import { Registry } from './Registry'
import { Intake } from './Intake'
import { Reports } from './Reports'
import './App.css'

const sections = [
  { id: 'overview', icon: 'overview', title: 'Обзор' },
  { id: 'accounts', icon: 'user', title: 'Учётные записи' },
  { id: 'requests', icon: 'requests', title: 'Заявки' },
  { id: 'orders', icon: 'orders', title: 'Заказ-наряды' },
  { id: 'clients', icon: 'clients', title: 'Клиенты' },
  { id: 'vehicles', icon: 'car', title: 'Автомобили' },
  { id: 'works', icon: 'works', title: 'Работы' },
  { id: 'stock', icon: 'parts', title: 'Склад', tabs: [['stock', 'Остатки'], ['movements', 'Движения']] },
  { id: 'payments', icon: 'payments', title: 'Оплаты', tabs: [['payments', 'Платежи'], ['debts', 'Задолженность']] },
  { id: 'reports', icon: 'reports', title: 'Отчёты' },
]

const icons = {
  requests: <path d="M3 5h18v15H3zM7 3v4m10-4v4M3 10h18M8 15h8m-4-3v6" />,
  works: <path d="M14 4a6 6 0 0 0-3 7l-8 8a2 2 0 0 0 3 3l8-8a6 6 0 0 0 7-8l-4 4-3-3 4-4a6 6 0 0 0-4 1Z"/>,
  reports: <path d="M3 3v18h18M8 16v-5m5 5V5m5 11V8"/>,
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

function Page({ section, revision, onOrder, user }) {
  const overview = section.id === 'overview'
  const [path, setPath] = useState(overview ? 'orders' : section.id)
  const [saved, setSaved] = useState(null)
  const { data, loading, error } = useData(path, revision + ':' + saved)
  function created(id) {
    setSaved(id)
    if (path === 'orders') onOrder(id)
  }
  return (
    <section aria-label={section.title}>
      {!overview && user.rights.includes('intake') && <Intake path={path} onSaved={created} />}
      {saved && path !== 'stock' && path !== 'movements' && <p className="success" role="status">
        {{ clients: 'Клиент зарегистрирован. Код', vehicles: 'Добавлен автомобиль', orders: 'Создан заказ-наряд №' }[path]} {saved}
      </p>}
      {path === 'stock' && data && user.rights.includes('inventory') &&
        <><Inventory items={data.items} onSaved={() => setSaved(n => n + 1)} />
          <Supplies items={data.items} revision={revision} /></>}
      {section.tabs && user.rights.includes(section.tabs[1][0] === 'debts' ? 'payments' : section.tabs[1][0]) && <div className="tabs">
        {section.tabs.map(([key, title]) =>
          <button key={key} aria-pressed={path === key} onClick={() => setPath(key)}>{title}</button>)}
      </div>}
      {loading && <p role="status">Загружаем данные…</p>}
      {error && <p role="alert">{error}</p>}
      {data && (overview ? <Overview items={data.items} onOrder={onOrder} />
        : <Registry key={path + saved} items={data.items} orders={path === 'orders'} onOrder={onOrder} />)}
    </section>
  )
}

function currentSection() {
  return sections.find(item => '#' + item.id === window.location.hash) ?? sections[0]
}

function Workspace({ user, logout }) {
  const visible = sections.filter(item => (item.id === 'overview' && user.role !== 'Заказчик') || user.rights.includes(item.id))
  const [requested, setSection] = useState(currentSection)
  const section = visible.includes(requested) ? requested : visible[0]
  const [menuOpen, setMenuOpen] = useState(false)
  const [orderId, setOrderId] = useState(null)
  const [revision, setRevision] = useState(0)

  useEffect(() => {
    function navigate() {
      setSection(currentSection())
      setOrderId(null)
      setMenuOpen(false)
      window.scrollTo(0, 0)
    }
    window.addEventListener('hashchange', navigate)
    return () => window.removeEventListener('hashchange', navigate)
  }, [])

  return (
    <>
      <aside className="sidebar">
        <a className="brand" href="#overview" onClick={() => setMenuOpen(false)}>
          <strong>СТО</strong> Автосервис
        </a>
        <button className="menu-toggle" type="button" aria-controls="sections"
          aria-expanded={menuOpen} onClick={() => setMenuOpen(!menuOpen)}>
          <Icon name={menuOpen ? 'close' : 'menu'} />Меню
        </button>
        <nav id="sections" className={menuOpen ? 'open' : ''} aria-label="Разделы">
          {visible.map(item => (
            <a key={item.id} href={'#' + item.id} onClick={() => setMenuOpen(false)}
              aria-current={section.id === item.id ? 'page' : undefined}>
              <Icon name={item.icon} />{item.title}
            </a>
          ))}
        </nav>
        <div className="profile">
          <strong>{user.name}</strong><span>{user.role}</span>
          <button onClick={logout}>Выйти</button>
        </div>
      </aside>

      <main>
        <header className="topbar">
          <h1><strong>{user.role === 'Заказчик' ? 'Мои заказ-наряды' : section.title}</strong>{section.id === 'overview' && ' автосервиса'}</h1>
          <button type="button" onClick={() => setRevision(value => value + 1)} aria-label="Обновить данные">
            <Icon name="refresh" /><span>Обновить данные</span>
          </button>
        </header>
        {section.id === 'accounts' ? <Accounts user={user} revision={revision} />
          : section.id === 'requests' ? <Requests revision={revision} onOrder={setOrderId} />
          : section.id === 'reports' ? <Reports allowed={user.reports} revision={revision} onOrder={setOrderId} />
          : <Page user={user} key={section.id} section={section} revision={revision} onOrder={setOrderId} />}
      </main>

      {orderId && <OrderDialog user={user} revision={revision} onChanged={() => setRevision(n => n + 1)} id={orderId} onClose={() => setOrderId(null)} />}
    </>
  )
}

export default function App() {
  return <Session>{(user, logout) => <Workspace user={user} logout={logout} />}</Session>
}

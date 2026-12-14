import { Actions } from './Actions'
import { useEffect, useRef } from 'react'
import { useData } from './api'
import { date, money } from './format'

function Status({ value }) {
  return <span className="status" data-state={value}>{value}</span>
}

export function Orders({ rows, onOrder }) {
  return (
    <div className="sheet order-list">
      <div className="order-row captions" aria-hidden="true">
        <span>Заказ</span><span>Автомобиль / клиент</span><span>Статус</span><span>Сумма с НДС</span>
      </div>
      {rows.map(order => (
        <button type="button" className="order-row" key={order.id} onClick={() => onOrder(order.id)}>
          <span><b>№ {order.id}</b><small>{date(order.createdDate)}</small></span>
          <span>
            <b>{order.make} {order.model}</b>
            <small>{order.plateNumber} · {order.customer}</small>
          </span>
          <Status value={order.status} />
          <span className="amount">{money(order.totalWithVat)}</span>
        </button>
      ))}
    </div>
  )
}

export function Overview({ items, onOrder, personal }) {
  if (personal && !items.length) return <div className="notice">
    <h2>Мои <strong>заказ-наряды</strong></h2>
    <p>Добавьте автомобиль и отправьте заявку. Когда мастер примет машину, здесь появится заказ с работами, запчастями и оплатой.</p>
    <div className="order-buttons">
      <a className="primary" href="#vehicles">Мои автомобили</a>
      <a className="secondary" href="#requests">Заявки на ремонт</a>
    </div>
  </div>
  const counts = Object.groupBy(items, item => item.status)
  return (
    <>
      {items.length > 0 && (
        <div className="summary">
          {Object.entries(counts).map(([status, orders]) => (
            <div key={status}><strong>{orders.length}</strong><Status value={status} /></div>
          ))}
        </div>
      )}
      <div className="heading">
        <h2>Последние <strong>заказ-наряды</strong></h2>
        <a href="#orders">Все заказы ({items.length})</a>
      </div>
      {items.length ? <Orders rows={items.slice(0, 5)} onOrder={onOrder} />
        : <p className="notice">В журнале пока нет заказов.</p>}
    </>
  )
}

function Lines({ title, rows }) {
  return (
    <section>
      <h3>{title}</h3>
      {!rows.length && <p>Нет записей</p>}
      {rows.map(line => (
        <div className="line" key={line.lineId}>
          <div>
            <b>{line.name}</b>
            <small>{line.mechanic ?? line.source} · {line.hours != null
              ? `${line.hours} нормо-ч × ${money(line.hourlyRate)}`
              : `${line.quantity} ${line.unit} × ${money(line.unitPrice)}`}</small>
            {line.discountPercent > 0 && <small>Скидка {line.discountPercent}%</small>}
            {line.surchargePercent > 0 && <small>Надбавка {line.surchargePercent}%</small>}
          </div>
          <span className="amount">{money(line.totalBeforeVat)}</span>
        </div>
      ))}
    </section>
  )
}

function Details({ order }) {
  const fields = [
    ['Клиент', order.customer],
    ['Автомобиль', [order.make, order.model, order.plateNumber].join(' ')],
    ['Пробег при приёме', order.mileage.toLocaleString('ru-RU') + ' км'],
    ['Организация', order.organization],
    ['Мастер-приёмщик', order.advisor],
    ['Вид ремонта', order.repairType],
    ['Причина обращения', order.reason],
    ['Оформлен', date(order.createdDate)],
    ['Закрыт', date(order.closedDate)],
    ['Срок оплаты', date(order.paymentDueDate)],
  ]
  return (
    <>
      <Status value={order.status} />
      <dl>
        {fields.map(([name, value]) => <div key={name}><dt>{name}</dt><dd>{value}</dd></div>)}
      </dl>
      <Lines title="Работы без НДС" rows={order.works} />
      <Lines title="Запчасти без НДС" rows={order.parts} />
      <dl className="totals">
        <div><dt>Сумма без НДС</dt><dd>{money(order.totalBeforeVat)}</dd></div>
        <div><dt>НДС</dt><dd>{money(order.vat)}</dd></div>
        <div><dt>Итого с НДС</dt><dd><b>{money(order.totalWithVat)}</b></dd></div>
        <div><dt>Способ оплаты</dt><dd>{order.payment?.method ?? order.paymentMethod}</dd></div>
        <div><dt>Оплата</dt><dd>{order.payment?.status ?? 'Нет записи об оплате'}</dd></div>
        {order.payment && <div><dt>Сумма оплаты</dt><dd>{money(order.payment.amount)}</dd></div>}
        {order.payment?.paidAt && <div><dt>Дата оплаты</dt><dd>{date(order.payment.paidAt)}</dd></div>}
      </dl>
    </>
  )
}

export function OrderDialog({ id, onClose, user, revision, onChanged }) {
  const dialog = useRef(null)
  const { data, error, loading } = useData('orders/' + id, revision)
  useEffect(() => {
    const element = dialog.current
    element.showModal()
    return () => element.close()
  }, [])
  return (
    <dialog ref={dialog} aria-labelledby="order-title" onCancel={onClose}>
      <div className="heading">
        <h2 id="order-title">Заказ-наряд <strong>№ {id}</strong></h2>
        <button className="secondary" type="button" onClick={onClose}>Закрыть</button>
      </div>
      {loading && <p role="status">Загружаем заказ…</p>}
      {error && <p role="alert">{error}</p>}
      {data && <Details order={data} />}
      {data && !loading && <Actions order={data} user={user} onChanged={onChanged} />}
    </dialog>
  )
}

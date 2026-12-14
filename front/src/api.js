import { useEffect, useState } from 'react'

export async function apiFetch(...args) {
  const response = await fetch(...args)
  if (response.status === 401) window.dispatchEvent(new Event('session-end'))
  return response
}

async function request(path, signal) {
  const response = await apiFetch('/api/' + path, { signal, cache: 'no-store' })
  if (!response.ok) {
    if (response.status === 403 || response.status === 400 || response.status === 404) {
      const body = await response.json()
      throw new Error(body.error)
    }
    throw new Error('Не удалось получить данные. Проверьте подключение к серверу и БД.')
  }
  return response.json()
}

async function load(path, signal) {
  if (path !== 'orders') return request(path, signal)

  // Журнал API разбит на страницы. Поиск в интерфейсе охватывает все заказы учебной базы.
  const items = []
  const limit = 100
  while (true) {
    const page = await request(`orders?limit=${limit}&offset=${items.length}`, signal)
    items.push(...page.items)
    if (page.items.length < limit) return { items }
  }
}

export function useData(path, revision) {
  const [result, setResult] = useState(null)

  useEffect(() => {
    const controller = new AbortController()
    const signal = AbortSignal.any([controller.signal, AbortSignal.timeout(20000)])
    load(path, signal).then(data => {
      if (!controller.signal.aborted) setResult({ path, revision, data })
    }).catch(error => {
      if (controller.signal.aborted) return
      const message = error.name === 'TimeoutError' ? 'Сервер не ответил вовремя.'
        : error instanceof TypeError ? 'Нет связи с сервером.' : error.message
      setResult({ path, revision, error: message })
    })
    return () => controller.abort()
  }, [path, revision])

  if (result?.path !== path) return { loading: true }
  // При обновлении того же списка сохраняем строку поиска, статус и страницу.
  if (result.revision !== revision) return { loading: true, data: result.data }
  return result
}

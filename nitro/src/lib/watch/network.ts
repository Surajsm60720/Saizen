export function shouldSaveNext(state: {
  enabled: boolean
  wifi: boolean
  freeBytes: number
  episode: number
  blocked: Set<number>
}) {
  return state.enabled && state.wifi && state.freeBytes >= 1_000_000_000 &&
    state.episode > 0 && !state.blocked.has(state.episode)
}

export function networkCache<T>(store: Pick<Storage, 'getItem' | 'setItem'>) {
  const key = 'saizen:offline-titles'
  function entries(): [number, T][] {
    try {
      const raw = JSON.parse(store.getItem(key) ?? '[]')
      return Array.isArray(raw) ? raw.filter(entry => Array.isArray(entry) && Number.isSafeInteger(entry[0])) : []
    } catch {
      return []
    }
  }
  return {
    read(id: number): T | null {
      return entries().find(([key]) => key === id)?.[1] ?? null
    },
    write(id: number, data: T) {
      const next = entries().filter(([key]) => key !== id)
      try {
        store.setItem(key, JSON.stringify([[id, data], ...next].slice(0, 12)))
      } catch { /* Storage unavailable or full. */ }
    }
  }
}

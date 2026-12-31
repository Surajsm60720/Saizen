import { useCallback, useEffect, useState } from 'react'
import { isAniListOutageError, isCatalogFallback } from '@/lib/catalog/status'

type State<T> = { key: string; data: T | null; failed: boolean; outage: boolean }

export function profileFailureMessage(id: number, outage: boolean): { title: string; message: string } {
  if (id > 0 && outage) {
    return {
      title: 'AniList is unavailable',
      message: 'This profile uses an AniList ID, so it can’t load from MyAnimeList during an outage. Try again when AniList is back.'
    }
  }
  return {
    title: 'Couldn’t load this page',
    message: 'Check your connection and try again.'
  }
}

/** Loads one profile. Results for a previous id, or after leaving, are dropped. */
export function useProfile<T>(id: number, fetcher: (id: number) => Promise<T | null>) {
  const [attempt, setAttempt] = useState(0)
  const key = `${id}:${attempt}`
  const [state, setState] = useState<State<T>>({ key, data: null, failed: false, outage: false })

  useEffect(() => {
    let cancelled = false
    void fetcher(id)
      .then((data) => {
        if (!cancelled) setState({ key, data, failed: data === null, outage: false })
      })
      .catch((err) => {
        const outage = id > 0 && (isCatalogFallback() || isAniListOutageError(err))
        if (!cancelled) setState({ key, data: null, failed: true, outage })
      })
    return () => {
      cancelled = true
    }
  }, [id, key, fetcher])

  const current = state.key === key ? state : null
  const retry = useCallback(() => setAttempt((n) => n + 1), [])
  return {
    data: current?.data ?? null,
    failed: current?.failed ?? false,
    outage: current?.outage ?? false,
    retry
  }
}

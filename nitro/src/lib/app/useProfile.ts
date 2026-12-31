import { useCallback, useEffect, useState } from 'react'

type State<T> = { key: string; data: T | null; failed: boolean }

/** Loads one profile. Results for a previous id, or after leaving, are dropped. */
export function useProfile<T>(id: number, fetcher: (id: number) => Promise<T | null>) {
  const [attempt, setAttempt] = useState(0)
  const key = `${id}:${attempt}`
  const [state, setState] = useState<State<T>>({ key, data: null, failed: false })

  useEffect(() => {
    let cancelled = false
    void fetcher(id)
      .catch(() => null)
      .then((data) => {
        if (!cancelled) setState({ key, data, failed: data === null })
      })
    return () => {
      cancelled = true
    }
  }, [id, key, fetcher])

  const current = state.key === key ? state : null
  const retry = useCallback(() => setAttempt((n) => n + 1), [])
  return { data: current?.data ?? null, failed: current?.failed ?? false, retry }
}

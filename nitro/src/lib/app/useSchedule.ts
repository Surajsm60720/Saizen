import { useEffect, useMemo, useState } from 'react'
import {
  fetchWeekSchedule,
  type AiringScheduleItem,
  type WeekScheduleMode
} from '@/lib/anilist'
import { isAnilistConnected, isMalConnected, subscribeAuthChanged } from '@/lib/auth'
import { isCatalogFallback, subscribeCatalogStatus } from '@/lib/catalog'
import { isIncognitoMode, subscribeIncognitoMode } from '@/lib/privacy/incognito'
import {
  bucketByLocalWeekday,
  formatWeekRangeLabel,
  getLocalWeekDays,
  localWeekdayIndex,
  type LocalAiring
} from '@/lib/time/airingLocal'

export type ScheduleRow = AiringScheduleItem & { local: LocalAiring }

export function useSchedule() {
  const [weekDays, setWeekDays] = useState<ReturnType<typeof getLocalWeekDays>>([])
  const [selectedDay, setSelectedDay] = useState(0)
  const [mode, setMode] = useState<WeekScheduleMode | null>(null)
  const [refresh, setRefresh] = useState(0)
  const [now, setNow] = useState(Date.now)
  const [listOn, setListOn] = useState(false)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [items, setItems] = useState<AiringScheduleItem[]>([])
  const [incognito, setIncognito] = useState(false)

  useEffect(() => {
    let lastDate = ''
    function tick() {
      const date = new Date()
      setNow(date.getTime())
      const key = date.toDateString() + date.getTimezoneOffset()
      if (key === lastDate) return
      const today = localWeekdayIndex(date)
      setWeekDays(getLocalWeekDays(date))
      setSelectedDay(today)
      if (lastDate) setRefresh((n) => n + 1)
      lastDate = key
    }
    tick()
    const timer = setInterval(tick, 60_000)
    const onForeground = () => tick()
    if (typeof window !== 'undefined') window.addEventListener('saizen:foreground', onForeground)
    return () => {
      clearInterval(timer)
      if (typeof window !== 'undefined') window.removeEventListener('saizen:foreground', onForeground)
    }
  }, [])

  useEffect(() => {
    setIncognito(isIncognitoMode())
    return subscribeIncognitoMode(setIncognito)
  }, [])

  useEffect(() => {
    let cancelled = false
    async function updateSources() {
      const [al, mal] = await Promise.all([isAnilistConnected(), isMalConnected()])
      if (cancelled) return
      const canList = (al || mal) && !isIncognitoMode()
      setListOn(canList)
      setMode(!canList || isCatalogFallback() ? 'season' : 'watching')
    }
    void updateSources()
    const unsubscribeAuth = subscribeAuthChanged(updateSources)
    const unsubscribeCatalog = subscribeCatalogStatus(() => {
      if (isCatalogFallback()) setMode('season')
    })
    return () => {
      cancelled = true
      unsubscribeAuth()
      unsubscribeCatalog()
    }
  }, [incognito])

  useEffect(() => {
    if (!mode) return
    let cancelled = false
    setLoading(true)
    setError(null)
    void fetchWeekSchedule({ mode })
      .then((res) => {
        if (cancelled) return
        setItems(res.items)
      })
      .catch((e) => {
        if (cancelled) return
        setError(e instanceof Error ? e.message : 'Failed to load schedule')
        setItems([])
      })
      .finally(() => {
        if (!cancelled) setLoading(false)
      })
    return () => {
      cancelled = true
    }
  }, [mode, refresh])

  const buckets = useMemo(() => bucketByLocalWeekday(items), [items])
  const dayRows: ScheduleRow[] = buckets.get(selectedDay) ?? []
  const counts = useMemo(
    () => weekDays.map((d) => buckets.get(d.weekdayIndex)?.length ?? 0),
    [buckets, weekDays]
  )
  const selectedMeta = weekDays[selectedDay]
  const today = Boolean(selectedMeta?.isToday)
  const upcoming = today ? dayRows.filter((row) => row.local.ms > now) : dayRows
  const earlier = today ? dayRows.filter((row) => row.local.ms <= now) : []

  return {
    weekDays,
    selectedDay,
    setSelectedDay,
    mode,
    setMode,
    listOn,
    loading,
    error,
    items,
    incognito,
    buckets,
    dayRows,
    counts,
    selectedMeta,
    today,
    upcoming,
    earlier,
    weekLabel: weekDays.length ? formatWeekRangeLabel(weekDays) : '',
    isMyList: mode === 'watching',
    ready: mode != null,
    reload: () => setRefresh(n => n + 1),
    goToday: () => setSelectedDay(localWeekdayIndex())
  }
}

'use client'

import { useEffect, useMemo, useState } from 'react'
import Link from 'next/link'
import { PageHeader } from '@/components/saizen'
import { Skeleton } from '@/components/ui/skeleton'
import {
  displayTitle,
  fetchWeekSchedule,
  type AiringScheduleItem,
  type WeekScheduleMode
} from '@/lib/anilist'
import { isAnilistConnected, isMalConnected, subscribeAuthChanged } from '@/lib/auth'
import { isCatalogFallback, subscribeCatalogStatus } from '@/lib/catalog'
import {
  isIncognitoMode,
  subscribeIncognitoMode
} from '@/lib/privacy/incognito'
import {
  bucketByLocalWeekday,
  formatWeekRangeLabel,
  getLocalWeekDays,
  localWeekdayIndex,
  type LocalAiring
} from '@/lib/time/airingLocal'
import { cn } from '@/lib/utils'
import { hapticPress } from '@/lib/haptics'
import { rememberCurrentScroll } from '@/lib/nav/scrollMemory'

type Row = AiringScheduleItem & { local: LocalAiring }

export default function SchedulePage() {
  const [weekDays, setWeekDays] = useState<ReturnType<typeof getLocalWeekDays>>([])
  const [selectedDay, setSelectedDay] = useState(0)
  const [mode, setMode] = useState<WeekScheduleMode | null>(null)
  const [refresh, setRefresh] = useState(0)
  const [now, setNow] = useState(Date.now)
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
    const timer = window.setInterval(tick, 60_000)
    document.addEventListener('visibilitychange', tick)
    return () => {
      window.clearInterval(timer)
      document.removeEventListener('visibilitychange', tick)
    }
  }, [])
  const [listOn, setListOn] = useState(false)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [items, setItems] = useState<AiringScheduleItem[]>([])
  const [incognito, setIncognito] = useState(false)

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
  const dayRows: Row[] = buckets.get(selectedDay) ?? []
  const counts = useMemo(
    () => weekDays.map((d) => buckets.get(d.weekdayIndex)?.length ?? 0),
    [buckets, weekDays]
  )
  const selectedMeta = weekDays[selectedDay]
  const nextId = selectedMeta?.isToday ? dayRows.find((row) => row.local.ms > now)?.id : null
  const today = selectedMeta?.isToday
  const upcoming = today ? dayRows.filter((row) => row.local.ms > now) : dayRows
  const earlier = today ? dayRows.filter((row) => row.local.ms <= now) : []
  const weekLabel = weekDays.length ? formatWeekRangeLabel(weekDays) : ''
  const isMyList = mode === 'watching'
  const ready = mode != null

  return (
    <div className="flex min-h-0 flex-col">
      <PageHeader
        title="Schedule"
        action={<span className="text-meta">Local time</span>}
      />

      {/* My list / Season */}
      <div
        className="mb-5 grid grid-cols-2 border-b border-border/70"
        role="tablist"
        aria-label="Schedule source"
      >
        <button
          type="button"
          role="tab"
          aria-selected={ready && !isMyList}
          onClick={() => setMode('season')}
          className={cn(
            'min-h-11 border-b-2 border-transparent px-3 text-[0.9375rem] font-medium transition-colors',
            ready && !isMyList
              ? 'border-primary text-primary'
              : 'text-muted-foreground hover:text-foreground'
          )}
        >
          Season
        </button>
        <button
          type="button"
          role="tab"
          aria-selected={isMyList}
          disabled={!listOn || incognito}
          title={
            incognito
              ? 'My list is unavailable in Incognito Mode'
              : listOn
                ? undefined
                : 'Sign in with AniList or MAL to use My list'
          }
          onClick={() => {
            if (incognito || !listOn) return
            setMode('watching')
          }}
          className={cn(
            'min-h-11 border-b-2 border-transparent px-3 text-[0.9375rem] font-medium transition-colors',
            ready && isMyList
              ? 'border-primary text-primary'
              : 'text-muted-foreground hover:text-foreground',
            (!listOn || incognito) && 'cursor-not-allowed opacity-45'
          )}
        >
          My list
        </button>
      </div>

      <div className="mb-2 flex min-h-11 items-center justify-between">
        <h2 className="text-section">{weekLabel}</h2>
        {!today && selectedMeta && (
          <button type="button" className="min-h-11 text-sm text-primary"
            onClick={() => setSelectedDay(localWeekdayIndex())}>Today</button>
        )}
      </div>
      <div
        className="mb-5"
        role="tablist"
        aria-label="Week days"
      >
        <div className="grid grid-cols-7 gap-1">
          {weekDays.map((day, i) => {
            const active = i === selectedDay
            const count = counts[i]
            const hasAirings = count > 0
            return (
              <button
                key={day.dateKey}
                type="button"
                role="tab"
                aria-selected={active}
                aria-label={`${day.labelDay}, ${day.monthShort} ${day.dateNum}, ${count} airings`}
                onClick={() => {
                  hapticPress('selection')
                  setSelectedDay(i)
                }}
                className={cn(
                  'relative flex min-h-14 flex-col items-center justify-center gap-1 rounded-xl px-0.5 py-2',
                  'transition-[background-color,transform,color] duration-200 ease-[cubic-bezier(0.16,1,0.3,1)]',
                  'active:scale-[0.96] motion-reduce:active:scale-100',
                  active ? 'bg-primary text-primary-foreground' : 'active:bg-white/[0.04]'
                )}
              >
                <span
                  className={cn(
                    'text-xs font-medium leading-none text-muted-foreground',
                    active && 'text-primary-foreground'
                  )}
                >
                  {day.labelDay}
                </span>
                <span
                  className={cn(
                    'flex h-5 items-center justify-center font-sans text-base font-semibold tabular-nums leading-none tracking-tight',
                    active && 'text-primary-foreground',
                    !active && day.isToday && 'text-primary',
                    !active && !day.isToday && 'text-foreground'
                  )}
                >
                  {day.dateNum}
                </span>
                <span
                  className={cn(
                    'size-1 rounded-full',
                    hasAirings ? (active ? 'bg-primary-foreground' : 'bg-muted-foreground/50') : 'bg-transparent'
                  )}
                />
              </button>
            )
          })}
        </div>
      </div>

      {/* Selected day heading */}
      {selectedMeta ? (
        <div className="mb-2 flex items-baseline justify-between gap-3">
          <h2 className="text-section">
            {selectedMeta.isToday ? 'Today' : `${selectedMeta.labelDay}, ${selectedMeta.monthShort} ${selectedMeta.dateNum}`}
          </h2>
          {!loading && !error ? (
            <span className="text-meta">{dayRows.length} airing{dayRows.length === 1 ? '' : 's'}</span>
          ) : null}
        </div>
      ) : null}

      {loading || !ready ? (
        <ul className="space-y-0">
          {Array.from({ length: 4 }).map((_, i) => (
            <li
              key={i}
              className="flex gap-3 border-t border-white/[0.06] py-3 first:border-t-0"
            >
              <Skeleton className="mt-1 h-4 w-14 shrink-0" />
              <Skeleton className="h-14 w-10 shrink-0 rounded-md" />
              <div className="min-w-0 flex-1 space-y-2 pt-1">
                <Skeleton className="h-4 w-3/4" />
                <Skeleton className="h-3 w-1/4" />
              </div>
            </li>
          ))}
        </ul>
      ) : null}

      {ready && !loading && error ? (
        <div role="alert">
          <p className="text-sm text-destructive">{error}</p>
          <button type="button" className="min-h-11 text-sm text-primary" onClick={() => setRefresh((n) => n + 1)}>Try again</button>
        </div>
      ) : null}

      {ready && !loading && !error && dayRows.length === 0 ? (
        <div className="py-6 text-muted-foreground">
          <p className="text-subhead">
            {isMyList
              ? listOn
                ? 'Nothing from your Watching list airs on this day.'
                : 'Sign in with AniList or MAL in Settings to see your list.'
              : 'Nothing airs on this day.'}
          </p>
        </div>
      ) : null}

      {ready && !loading && !error && dayRows.length > 0 ? (
        <div>
          {[upcoming, earlier].map((rows, group) => rows.length > 0 && (
            <section key={group}>
              {group === 1 && (
                <h3 className="text-section mb-1 mt-5">{upcoming.length ? 'Earlier today' : 'Already aired'}</h3>
              )}
              <ul>
                {rows.map((row) => {
                  const title = displayTitle(row.media)
                  const cover =
                    row.media.coverImage?.medium || row.media.coverImage?.large || null
                  return (
                    <li key={row.id} className="border-t border-white/[0.06] first:border-t-0">
                      <Link
                        href={`/app/anime/?id=${row.media.id}`}
                        scroll={false}
                        onClick={() => rememberCurrentScroll()}
                        className="flex items-center gap-3 py-2 text-foreground active:opacity-80"
                      >
                        <time
                          dateTime={new Date(row.airingAt * 1000).toISOString()}
                          className="w-[4.25rem] shrink-0 text-sm font-medium tabular-nums"
                        >
                          {row.local.labelTime}
                        </time>
                        <div className="h-14 w-10 shrink-0 overflow-hidden rounded-md bg-muted ring-1 ring-white/8">
                          {cover ? (
                            // eslint-disable-next-line @next/next/no-img-element
                            <img
                              src={cover}
                              alt=""
                              className="size-full object-cover"
                            />
                          ) : null}
                        </div>
                        <div className="min-w-0 flex-1">
                          <div className="line-clamp-2 text-[0.9375rem] font-semibold leading-snug">
                            {title}
                          </div>
                          <div className="text-meta mt-0.5">
                            {row.id === nextId ? <span className="mr-2 font-semibold text-primary">Up next</span> : null}
                            Episode {row.episode}
                            {row.media.format ? ` · ${row.media.format}` : ''}
                          </div>
                        </div>
                      </Link>
                    </li>
                  )
                })}
              </ul>
            </section>
          ))}
        </div>
      ) : null}
    </div>
  )
}

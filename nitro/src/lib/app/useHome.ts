import { useEffect, useMemo, useState } from 'react'
import {
  fetchTrending,
  fetchSeasonPopular,
  fetchAllTimePopular,
  currentAniSeason,
  type AnimeMedia
} from '@/lib/anilist'
import { latestFranchise, type ContinueEntry } from '@/lib/watch/continue'
import { getWatchSettings } from '@/lib/watch/settings'
import { subscribeAuthChanged } from '@/lib/auth'
import { whenBridgeReady } from '@/lib/native/ready'
import { listContinueWatching, subscribeContinueWatching } from '@/lib/watch/continue'
import { isIncognitoMode, subscribeIncognitoMode } from '@/lib/privacy/incognito'
import {
  readHomeSnapshot,
  writeHomeSnapshot,
  isHomeFresh,
  subscribeHomeSnapshot
} from '@/lib/home/store'
import { refreshHomePersonalizationSWR } from '@/lib/home/personalize'

export function useHome() {
  const [trending, setTrending] = useState<AnimeMedia[]>([])
  const [seasonal, setSeasonal] = useState<AnimeMedia[]>([])
  const [allTime, setAllTime] = useState<AnimeMedia[]>([])
  const [continueWatching, setContinueWatching] = useState<ContinueEntry[]>([])
  const [related, setRelated] = useState<Array<{ media: AnimeMedia; relationType: string }>>([])
  const [genrePicks, setGenrePicks] = useState<AnimeMedia[]>([])
  const [topGenres, setTopGenres] = useState<string[]>([])
  const [anilistOn, setAnilistOn] = useState(false)
  const [listLoading, setListLoading] = useState(false)
  const [franchise, setFranchise] = useState<ContinueEntry | null>(null)
  const [showContinue, setShowContinue] = useState(true)
  const [attempt, setAttempt] = useState(0)
  const [error, setError] = useState('')
  const [loading, setLoading] = useState(true)
  const [incognito, setIncognito] = useState(false)

  const seasonInfo = useMemo(() => currentAniSeason(), [])
  const seasonLabel = `${seasonInfo.season.charAt(0)}${seasonInfo.season.slice(1).toLowerCase()} ${seasonInfo.year}`
  const genreRailTitle =
    topGenres.length > 0 ? `For you · ${topGenres.slice(0, 2).join(' · ')}` : 'For your genres'

  useEffect(() => {
    setFranchise(latestFranchise())
    setShowContinue(getWatchSettings().continueWatchingEnabled)
    setContinueWatching(listContinueWatching())
  }, [attempt])

  useEffect(() => {
    setIncognito(isIncognitoMode())
    return subscribeIncognitoMode((on) => {
      setIncognito(on)
      setContinueWatching(listContinueWatching())
      if (on) {
        setRelated([])
        setGenrePicks([])
        setTopGenres([])
      } else {
        void refreshHomePersonalizationSWR().catch((e) => {
          console.warn('[saizen] AniList list personalization failed', e)
        })
      }
    })
  }, [])

  useEffect(() => {
    let cancelled = false
    const applyPersonal = async () => {
      if (cancelled || isIncognitoMode()) return
      const snap = readHomeSnapshot()
      if (snap.related.length === 0 && snap.genrePicks.length === 0) setListLoading(true)
      try {
        const result = await refreshHomePersonalizationSWR()
        if (cancelled || isIncognitoMode()) return
        setAnilistOn(result.anilistOn)
        setContinueWatching(result.continueWatching)
        setRelated(result.related)
        setTopGenres(result.topGenres)
        setGenrePicks(result.genrePicks)
      } catch (e) {
        console.warn('[saizen] AniList list personalization failed', e)
      } finally {
        if (!cancelled) setListLoading(false)
      }
    }

    const unsubContinue = subscribeContinueWatching((entries) => {
      setContinueWatching(entries)
      setFranchise(latestFranchise())
    })
    const unsubHome = subscribeHomeSnapshot((snap) => {
      if (isIncognitoMode()) return
      if (snap.continueWatching) setContinueWatching(snap.continueWatching)
      if (snap.related) setRelated(snap.related)
      if (snap.genrePicks) setGenrePicks(snap.genrePicks)
      if (snap.topGenres) setTopGenres(snap.topGenres)
      setAnilistOn(snap.anilistOn)
    })
    const unsubAuth = subscribeAuthChanged(() => {
      void applyPersonal()
    })

    const initial = readHomeSnapshot()
    setTrending(initial.trending)
    setSeasonal(initial.seasonal)
    setAllTime(initial.allTime)
    setContinueWatching(listContinueWatching())
    setRelated(initial.related)
    setGenrePicks(initial.genrePicks)
    setTopGenres(initial.topGenres)
    setAnilistOn(initial.anilistOn)
    if (initial.ready) setLoading(false)

    if (!attempt && isHomeFresh()) {
      setLoading(false)
      void whenBridgeReady().then(() => applyPersonal())
      return () => {
        cancelled = true
        unsubContinue()
        unsubHome()
        unsubAuth()
      }
    }

    void (async () => {
      try {
        const trendingResult = await Promise.allSettled([fetchTrending()])
        if (cancelled) return
        const first = trendingResult[0]
        if (first.status === 'fulfilled' && first.value.length) {
          setTrending(first.value)
          setLoading(false)
        }
        const personalP = whenBridgeReady().then(() => applyPersonal())
        const rails = [...trendingResult, ...(await Promise.allSettled([fetchSeasonPopular(), fetchAllTimePopular()]))]
        const [t, s, a] = rails.map((result, i) =>
          result.status === 'fulfilled' ? result.value : [initial.trending, initial.seasonal, initial.allTime][i]
        )
        if (rails.every((result) => result.status === 'rejected')) throw new Error('Check your connection.')
        if (cancelled) return
        setTrending(t)
        setSeasonal(s)
        setAllTime(a)
        setLoading(false)
        writeHomeSnapshot({ trending: t, seasonal: s, allTime: a, ready: true })
        await personalP
      } catch (e) {
        if (!cancelled) setError(e instanceof Error ? e.message : String(e))
      } finally {
        if (!cancelled) setLoading(false)
      }
    })()

    return () => {
      cancelled = true
      unsubContinue()
      unsubHome()
      unsubAuth()
    }
  }, [attempt])

  const heroItems = useMemo(() => {
    const contIds = incognito ? new Set<number>() : new Set(continueWatching.map((c) => c.anilistId))
    const fromContinue = trending.filter((m) => contIds.has(m.id))
    const merged = [...fromContinue, ...trending, ...seasonal]
    const seen = new Set<number>()
    return merged.filter((m) => {
      if (seen.has(m.id)) return false
      seen.add(m.id)
      return true
    })
  }, [trending, seasonal, continueWatching, incognito])

  return {
    trending,
    seasonal,
    allTime,
    continueWatching,
    related,
    genrePicks,
    topGenres,
    anilistOn,
    listLoading,
    franchise,
    showContinue,
    error,
    loading,
    incognito,
    seasonInfo,
    seasonLabel,
    genreRailTitle,
    heroItems,
    retry: () => {
      setLoading(true)
      setError('')
      setAttempt((v) => v + 1)
    }
  }
}

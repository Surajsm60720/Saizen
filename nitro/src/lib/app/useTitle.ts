import { useCallback, useEffect, useMemo, useState } from 'react'
import {
  fetchAnime,
  displayTitle,
  peekViewerListCache,
  fetchViewerListEntry,
  fetchViewerAnimeList,
  buildFranchiseGraph,
  franchiseWatchOrder,
  listStoryRelations,
  deriveSourceMaterials,
  type AnimeMedia,
  type FranchiseGraph
} from '@/lib/anilist'
import { fetchThemesByAniListId, type AnimeThemeTrack } from '@/lib/animethemes'
import { fetchAniZipEpisodes, type AniZipEpisode } from '@/lib/anizip/episodes'
import { fetchJikanEpisodeList, type JikanEpisodeDetail } from '@/lib/jikan/episodes'
import { readOfflineTitle, saveOfflineTitle } from '@/lib/anime/offline'
import { isAnilistConnected, isMalConnected } from '@/lib/auth/tokens'
import type { AniListStatus } from '@/lib/auth/sync'
import { getProbedDurationSec } from '@/lib/watch/episodeMeta'
import { subscribeLibraryForMedia, useDownloadStore } from '@/lib/downloads/store'
import { isIncognitoMode } from '@/lib/privacy/incognito'
import {
  cacheFranchiseGraph,
  getAnimeSession,
  peekFranchiseGraph,
  setAnimeSession,
  type AnimeDetailTab
} from '@/lib/anime/session'
import type { LibraryEntry } from '@saizen/shared'
import type { ListEditValues } from './listEdit'
import {
  buildEpisodeItems,
  continueEpisodeFor,
  enrichEpisodeItems,
  isAdultMedia,
  streamQuery,
  type EpisodeItem
} from './episodes'
import { castOf, crewOf, voiceActorsOf } from './people'
import { getPlaybackController } from './playbackController'
import { useIncognitoMode } from './hooks'
import getNative from '@/lib/native'
import { getWatchSettings } from '@/lib/watch/settings'

export function useTitle(id: number) {
  const incognito = useIncognitoMode()
  const [media, setMedia] = useState<AnimeMedia | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')
  const [cached, setCached] = useState(false)
  const [reloadToken, setReloadToken] = useState(0)
  const [aniZipByEp, setAniZipByEp] = useState<Map<number, AniZipEpisode>>(() => new Map())
  const [aniZipCount, setAniZipCount] = useState<number | null>(null)
  const [jikanByEp, setJikanByEp] = useState<Map<number, JikanEpisodeDetail>>(() => new Map())
  const [listProgress, setListProgress] = useState<number | null>(null)
  const [listEntry, setListEntry] = useState<ListEditValues | null>(null)
  const [listConnected, setListConnected] = useState(false)
  const [themes, setThemes] = useState<AnimeThemeTrack[]>([])
  const [themesLoading, setThemesLoading] = useState(false)
  const [themesNotice, setThemesNotice] = useState<string | null>(null)
  const [themesReload, setThemesReload] = useState(0)
  const [franchise, setFranchise] = useState<FranchiseGraph | null>(null)
  const [franchiseLoading, setFranchiseLoading] = useState(false)
  const [franchiseLoadedFor, setFranchiseLoadedFor] = useState<number | null>(null)
  const [detailTab, setDetailTab] = useState<AnimeDetailTab>(() => getAnimeSession(id)?.tab ?? 'overview')
  const [autoSave, setAutoSaveState] = useState(false)
  const [downloadedEps, setDownloadedEps] = useState<Set<number>>(() => new Set())
  const [downloadedByEp, setDownloadedByEp] = useState<Map<number, string>>(() => new Map())
  const [probedTick, setProbedTick] = useState(0)
  const { jobs } = useDownloadStore()

  const reload = useCallback(() => setReloadToken((n) => n + 1), [])

  useEffect(() => {
    let cancelled = false
    void (async () => {
      if (!id) {
        setError('Invalid anime id')
        setLoading(false)
        return
      }
      setLoading(true)
      setError('')
      setThemes([])
      setThemesNotice(null)
      setJikanByEp(new Map())
      setAniZipByEp(new Map())
      setAniZipCount(null)
      setListProgress(null)
      setListEntry(null)
      const snapshot = readOfflineTitle(id)
      setCached(Boolean(snapshot))
      setAutoSaveState(!isIncognitoMode() && localStorage.getItem(`saizen:auto-save:${id}`) === '1')
      if (snapshot) {
        setMedia(snapshot.media)
        setAniZipByEp(new Map(snapshot.episodes ?? []))
        setAniZipCount(snapshot.episodeCount ?? null)
        setLoading(false)
      }
      const cachedFranchise = peekFranchiseGraph(id) ?? snapshot?.franchise ?? null
      setFranchise(cachedFranchise)
      setFranchiseLoadedFor(cachedFranchise ? id : null)
      setFranchiseLoading(false)
      try {
        if (typeof navigator !== 'undefined' && !navigator.onLine && snapshot) return
        const next = await fetchAnime(id)
        if (cancelled) return
        if (!next) {
          if (!snapshot) setError('Anime not found')
        } else {
          setMedia(next)
          setCached(false)
          if (!isAdultMedia(next)) saveOfflineTitle(next)
          const hit = peekViewerListCache()?.find((e) => e.media.id === id)
          if (hit) {
            setListProgress(hit.progress)
            setListEntry({
              entryId: hit.id,
              status: (hit.status as AniListStatus) || 'CURRENT',
              score: hit.score ?? 0,
              progress: hit.progress ?? 0,
              repeat: hit.repeat ?? 0
            })
          }
        }
      } catch (e) {
        if (!cancelled && !snapshot) setError(e instanceof Error ? e.message : String(e))
      } finally {
        if (!cancelled) setLoading(false)
      }
    })()
    return () => {
      cancelled = true
    }
  }, [id, reloadToken])

  useEffect(() => {
    const onForeground = () => {
      if (error || (!media && !loading && id)) reload()
      setProbedTick((n) => n + 1)
    }
    const onOnline = () => {
      if (cached || error || (!media && !loading && id)) reload()
    }
    if (typeof window === 'undefined') return
    window.addEventListener('saizen:foreground', onForeground)
    window.addEventListener('focus', onForeground)
    window.addEventListener('online', onOnline)
    return () => {
      window.removeEventListener('saizen:foreground', onForeground)
      window.removeEventListener('focus', onForeground)
      window.removeEventListener('online', onOnline)
    }
  }, [cached, error, media, loading, id, reload])

  useEffect(() => {
    if (!id) return
    setAnimeSession(id, { tab: detailTab })
  }, [id, detailTab])

  useEffect(() => {
    let cancelled = false
    void Promise.all([isAnilistConnected(), isMalConnected()]).then(([a, m]) => {
      if (!cancelled) setListConnected(a || m)
    })
    return () => {
      cancelled = true
    }
  }, [id])

  useEffect(() => {
    if (!id) return
    const apply = (entries: LibraryEntry[]) => {
      const eps = new Set<number>()
      const byEp = new Map<number, string>()
      const showIncognito = isIncognitoMode()
      for (const entry of entries) {
        if (entry.isAdult || (entry.isIncognito && !showIncognito)) continue
        if (entry.status === 'completed' || entry.progress >= 1) {
          eps.add(entry.episode)
          byEp.set(entry.episode, entry.id)
        }
      }
      setDownloadedEps(eps)
      setDownloadedByEp(byEp)
    }
    return subscribeLibraryForMedia(id, apply)
  }, [id, incognito])

  useEffect(() => {
    if (!id || !listConnected) return
    let cancelled = false
    void (async () => {
      try {
        const entries = await fetchViewerAnimeList(
          ['CURRENT', 'REPEATING', 'COMPLETED', 'PAUSED', 'PLANNING', 'DROPPED']
        )
        if (cancelled) return
        const hit = entries.find((e) => e.media.id === id)
        if (hit) {
          setListProgress(hit.progress)
          setListEntry({
            entryId: hit.id,
            status: (hit.status as AniListStatus) || 'CURRENT',
            score: hit.score ?? 0,
            progress: hit.progress ?? 0,
            repeat: hit.repeat ?? 0
          })
          return
        }
      } catch {
        /* fall through */
      }
      const result = await fetchViewerListEntry(id)
      if (cancelled) return
      if (result.status === 'found' || (result.status === 'unavailable' && result.entry)) {
        const entry = result.status === 'found' ? result.entry : result.entry
        if (!entry) return
        setListProgress(entry.progress)
        setListEntry({
          entryId: entry.id,
          status: (entry.status as AniListStatus) || 'CURRENT',
          score: entry.score ?? 0,
          progress: entry.progress ?? 0,
          repeat: entry.repeat ?? 0
        })
        return
      }
      if (result.status === 'missing') {
        setListEntry(null)
        setListProgress(null)
      }
    })()
    return () => {
      cancelled = true
    }
  }, [id, listConnected])

  useEffect(() => {
    if (!media?.id) return
    let cancelled = false
    const timer = setTimeout(() => {
      if (cancelled) return
      setThemesLoading(true)
      setThemesNotice(null)
      void fetchThemesByAniListId(media.id, {
        idMal: media.idMal,
        title: displayTitle(media)
      })
        .then((res) => {
          if (cancelled) return
          setThemes(res.tracks)
          setThemesNotice(
            res.source === 'jikan' || res.source === 'mal'
              ? 'From MyAnimeList'
              : res.tracks.length === 0
                ? 'No themes found for this title'
                : null
          )
        })
        .catch(() => {
          if (cancelled) return
          setThemes([])
          setThemesNotice('Could not load themes')
        })
        .finally(() => {
          if (!cancelled) setThemesLoading(false)
        })
    }, 120)
    return () => {
      cancelled = true
      clearTimeout(timer)
    }
  }, [media?.id, media?.idMal, themesReload])

  useEffect(() => {
    if (!media?.id) return
    let cancelled = false
    const timer = setTimeout(() => {
      if (cancelled) return
      void fetchAniZipEpisodes(media.id)
        .then((bundle) => {
          if (cancelled || !bundle.episodes.size) return
          if (!isAdultMedia(media)) {
            saveOfflineTitle(media, {
              episodes: [...bundle.episodes],
              episodeCount: bundle.episodeCount
            })
          }
          setAniZipByEp(bundle.episodes)
          setAniZipCount(bundle.episodeCount)
        })
        .catch(() => {})
    }, 40)
    return () => {
      cancelled = true
      clearTimeout(timer)
    }
  }, [media?.id])

  useEffect(() => {
    if (detailTab !== 'franchise' || !media?.id) return
    if (franchiseLoadedFor === media.id) return
    let cancelled = false
    setFranchiseLoading(true)
    void buildFranchiseGraph(media.id)
      .then((graph) => {
        if (cancelled) return
        setFranchise(graph)
        cacheFranchiseGraph(media.id, graph)
        if (!isAdultMedia(media)) saveOfflineTitle(media, { franchise: graph })
        setFranchiseLoadedFor(media.id)
      })
      .catch(() => {
        if (!cancelled) {
          setFranchise(null)
          setFranchiseLoadedFor(media.id)
        }
      })
      .finally(() => {
        if (!cancelled) setFranchiseLoading(false)
      })
    return () => {
      cancelled = true
    }
  }, [detailTab, media?.id, franchiseLoadedFor])

  useEffect(() => {
    if (!media?.idMal) return
    let cancelled = false
    const timer = setTimeout(() => {
      if (cancelled) return
      void fetchJikanEpisodeList(media.idMal!)
        .then((map) => {
          if (!cancelled) setJikanByEp(map)
        })
        .catch(() => {})
    }, 200)
    return () => {
      cancelled = true
      clearTimeout(timer)
    }
  }, [media?.idMal])

  const probedByEpisode = useMemo(() => {
    void probedTick
    if (!media?.id) return {} as Record<number, number>
    const map: Record<number, number> = {}
    const total = Math.max(media.episodes ?? 0, media.nextAiringEpisode?.episode ?? 0, aniZipCount ?? 0, aniZipByEp.size, 24)
    for (let n = 1; n <= total; n++) {
      const sec = getProbedDurationSec(media.id, n)
      if (sec != null) map[n] = sec
    }
    return map
  }, [media, probedTick, aniZipCount, aniZipByEp.size])

  const episodes = useMemo(() => {
    const jikanMax = jikanByEp.size ? Math.max(...jikanByEp.keys()) : 0
    const zipMax = aniZipByEp.size ? Math.max(...aniZipByEp.keys()) : 0
    const nextNum = media?.nextAiringEpisode?.episode
    const zipReleased = nextNum != null ? Math.min(zipMax, Math.max(0, nextNum - 1)) : zipMax
    const base = buildEpisodeItems({
      episodeCount: media?.episodes,
      duration: media?.duration,
      probedDurationSecByEpisode: probedByEpisode,
      status: media?.status,
      nextAiringEpisode: media?.nextAiringEpisode,
      streamingEpisodes: media?.streamingEpisodes,
      externalEpisodeCount: Math.max(aniZipCount ?? 0, jikanMax, zipMax) || null,
      externalReleasedCount: Math.max(zipReleased, jikanMax) || null
    })
    if (!media?.id) return base
    return enrichEpisodeItems(base, {
      mediaId: media.id,
      aniZipByEp,
      jikanByEp,
      listProgress,
      incognito
    })
  }, [media, probedByEpisode, jikanByEp, aniZipByEp, aniZipCount, listProgress, incognito, probedTick])

  const queuedEps = useMemo(
    () =>
      new Set(
        jobs
          .filter(
            (job) =>
              job.mediaId === id &&
              !job.isAdult &&
              (!job.isIncognito || incognito) &&
              ['queued', 'downloading', 'paused'].includes(job.status)
          )
          .map((job) => job.episode)
      ),
    [jobs, id, incognito]
  )
  const unavailableEps = useMemo(() => new Set([...downloadedEps, ...queuedEps]), [downloadedEps, queuedEps])

  useEffect(() => {
    if (!media) return
    getPlaybackController().bindTitle({
      media,
      episodes,
      downloadedByEp,
      autoSave,
      unavailableEps
    })
  }, [media, episodes, downloadedByEp, autoSave, unavailableEps])

  // Skipped in Incognito and low data mode, because nobody has asked for a video yet.
  const canPrepare = Boolean(media) && !isAdultMedia(media!) && !incognito && media!.status !== 'NOT_YET_RELEASED'
  const prepareQuery = media && canPrepare ? JSON.stringify(streamQuery(media)) : ''
  useEffect(() => {
    if (!prepareQuery || getWatchSettings().lowData) return
    const timer = setTimeout(() => {
      // Someone who has already picked an episode is past the point of preparing.
      const { searching, playing } = getPlaybackController().getSnapshot()
      if (searching || playing) return
      void getNative().prepareStreams?.(JSON.parse(prepareQuery)).catch(() => {})
    }, 600)
    return () => {
      clearTimeout(timer)
      void getNative().stopPreparing?.().catch(() => {})
    }
  }, [prepareQuery])

  const related = useMemo(() => {
    if (franchise && franchise.nodes.length > 1) {
      return franchiseWatchOrder(franchise).map((n) => ({
        id: n.id,
        relationType: n.id === franchise.rootId ? 'CURRENT' : n.relationFromRoot ?? 'RELATED',
        media: n,
        isCurrent: n.id === franchise.rootId
      }))
    }
    return listStoryRelations(media).map((r) => ({ ...r, isCurrent: false }))
  }, [media, franchise])

  const characters = useMemo(() => castOf(media?.characters?.edges), [media])
  const voiceActors = useMemo(() => voiceActorsOf(media?.characters?.edges), [media])
  const staff = useMemo(() => crewOf(media?.staff?.edges), [media])

  const continueEpisode = media?.id ? continueEpisodeFor(media.id, episodes, listProgress) : null

  const setAutoSave = (enabled: boolean) => {
    try {
      localStorage.setItem(`saizen:auto-save:${id}`, enabled ? '1' : '0')
      setAutoSaveState(enabled)
    } catch {
      /* storage unavailable */
    }
  }

  return {
    media,
    loading,
    error,
    cached,
    reload,
    episodes,
    continueEpisode,
    listProgress,
    listEntry,
    listConnected,
    setListEntry,
    themes,
    themesLoading,
    themesNotice,
    reloadThemes: () => setThemesReload((n) => n + 1),
    franchise,
    franchiseLoading,
    related,
    sourceMaterials: media ? deriveSourceMaterials(media) : [],
    characters,
    voiceActors,
    staff,
    detailTab,
    setDetailTab,
    autoSave,
    setAutoSave,
    downloadedEps,
    downloadedByEp,
    queuedEps,
    unavailableEps,
    incognito,
    adult: media ? isAdultMedia(media) : false
  }
}

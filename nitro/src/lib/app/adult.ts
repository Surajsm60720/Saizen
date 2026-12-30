import { useCallback, useEffect, useMemo, useState } from 'react'
import type {
  AdultEpisode,
  AdultGenre,
  AdultHomeSection,
  AdultSearchHit,
  InstalledModule
} from '@saizen/shared'
import { getNative } from '@/lib/native'
import { whenBridgeReady } from '@/lib/native/ready'
import {
  getAdultPrimaryModuleId,
  isAdultModeOn,
  setAdultPrimaryModuleId,
  subscribeAdultMode
} from '@/lib/privacy/adult'
import { isIncognitoMode } from '@/lib/privacy/incognito'
import { getWatchSettings } from '@/lib/watch/settings'
import { chooseSource } from '@/lib/watch/playback'
import {
  adultHitImage,
  adultHitTitle,
  adultHitUrl,
  adultTitleHref
} from '@/lib/adult/hits'
import {
  adultGenreCatalog,
  adultHomeRailQueries,
  adultHomeRailTitle,
  adultHomeRailTitles,
  buildAdultSearchQuery,
  countAdultSearchFilters,
  DEFAULT_ADULT_SEARCH_FILTERS,
  type AdultSearchFilters
} from '@/lib/adult/genres'
import {
  clearAdultHomeSnapshot,
  isAdultHomeFresh,
  readAdultHomeSnapshot,
  readCachedAdultHome,
  writeAdultHomeSnapshot
} from '@/lib/adult/homeStore'

function asModules(value: unknown): InstalledModule[] {
  return Array.isArray(value) ? (value as InstalledModule[]) : []
}

function sectionItems(section: AdultHomeSection): AdultSearchHit[] {
  return Array.isArray(section.items) ? section.items : []
}

export function adultEpisodeLabel(ep: AdultEpisode, index: number): string {
  const n = ep.number ?? ep.episode
  if (n != null && String(n).trim()) return `Episode ${n}`
  if (typeof ep.title === 'string' && ep.title.trim()) return ep.title.trim()
  return `Episode ${index + 1}`
}

export function adultEpisodeUrl(ep: AdultEpisode): string | null {
  const u = ep.url
  return typeof u === 'string' && u.trim() ? u.trim() : null
}

export function adultEpisodeNumber(ep: AdultEpisode, index: number): number {
  const n = ep.number ?? ep.episode
  const parsed = typeof n === 'number' ? n : Number(n)
  return Number.isFinite(parsed) && parsed > 0 ? parsed : index + 1
}

export function mediaIdFromShowUrl(url: string): number {
  let h = 0
  for (let i = 0; i < url.length; i++) h = (Math.imul(31, h) + url.charCodeAt(i)) | 0
  const n = Math.abs(h)
  return n === 0 ? 1 : n
}

export async function loadAdultHome(opts?: { force?: boolean }) {
  if (!isAdultModeOn()) {
    return { primaryId: null as string | null, primaryName: '', sections: [] as AdultHomeSection[], error: '' }
  }
  await whenBridgeReady()
  const native = getNative()
  const modules = asModules(await native.listModules?.())
  const nsfwEnabled = modules.filter((m) => m.nsfw && m.enabled)
  let id = getAdultPrimaryModuleId()
  if (!id || !nsfwEnabled.some((m) => m.id === id)) {
    id = nsfwEnabled[0]?.id ?? null
    if (id) setAdultPrimaryModuleId(id)
  }
  const name = nsfwEnabled.find((m) => m.id === id)?.name ?? ''
  if (!id) return { primaryId: null, primaryName: '', sections: [], error: '' }

  if (!opts?.force && isAdultHomeFresh(id)) {
    const snap = readCachedAdultHome(id) ?? readAdultHomeSnapshot()
    if (snap.sections.some((s) => Array.isArray(s.items) && s.items.length > 0)) {
      return { primaryId: id, primaryName: snap.primaryName || name, sections: snap.sections, error: '' }
    }
    clearAdultHomeSnapshot(id)
  }

  if (!native.browseAdultHome) {
    return { primaryId: id, primaryName: name, sections: [], error: 'Adult browse requires the iOS app' }
  }

  const railQueries = adultHomeRailQueries(id)
  const railTitles = adultHomeRailTitles(id)
  const browsed = await native.browseAdultHome({
    moduleId: id,
    allowNsfw: true,
    railQueries,
    railTitles
  })
  const next = Array.isArray(browsed.sections) ? browsed.sections : []
  const moduleGenres = (browsed.genres ?? []) as AdultGenre[]
  let rails: AdultHomeSection[] = next.map((s, i) => ({
    ...s,
    title: adultHomeRailTitle(String(s.title ?? s.name ?? s.id ?? railTitles[i] ?? `Section ${i + 1}`))
  }))
  if (rails.length === 0 && native.searchAdult && railQueries.length > 0) {
    const settled = await Promise.allSettled(
      railQueries.map(async (query, i) => {
        const { results } = await native.searchAdult!({
          moduleId: id!,
          query,
          allowNsfw: true
        })
        const section: AdultHomeSection = {
          id: query.toLowerCase(),
          title: railTitles[i] ?? adultHomeRailTitle(query),
          items: Array.isArray(results) ? results.slice(0, 24) : []
        }
        return section
      })
    )
    rails = settled
      .filter((r): r is PromiseFulfilledResult<AdultHomeSection> => r.status === 'fulfilled')
      .map((r) => r.value)
      .filter((s) => sectionItems(s).length > 0)
  }
  writeAdultHomeSnapshot({
    moduleId: id,
    primaryName: name,
    sections: rails,
    genres: moduleGenres,
    ready: true
  })
  return { primaryId: id, primaryName: name, sections: rails, error: '' }
}

export function useAdultHome() {
  const boot = readAdultHomeSnapshot()
  const [primaryId, setPrimaryId] = useState<string | null>(boot.moduleId || null)
  const [primaryName, setPrimaryName] = useState(boot.primaryName)
  const [sections, setSections] = useState<AdultHomeSection[]>(boot.sections)
  const [loading, setLoading] = useState(!boot.ready)
  const [error, setError] = useState('')

  const load = useCallback(async (opts?: { force?: boolean }) => {
    if (!isAdultModeOn()) return
    setError('')
    try {
      const cached = primaryId ? readCachedAdultHome(primaryId) : null
      if (cached) {
        setSections(cached.sections)
        setPrimaryName(cached.primaryName)
        setLoading(false)
      } else if (!readAdultHomeSnapshot().ready) {
        setLoading(true)
      }
      const result = await loadAdultHome(opts)
      setPrimaryId(result.primaryId)
      setPrimaryName(result.primaryName)
      setSections(result.sections)
      setError(result.error)
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e))
      if (!readAdultHomeSnapshot().ready) setSections([])
    } finally {
      setLoading(false)
    }
  }, [primaryId])

  useEffect(() => {
    setPrimaryId(getAdultPrimaryModuleId())
    void load()
    return subscribeAdultMode(() => {
      void load({ force: false })
    })
  }, [load])

  const heroSlides = useMemo(() => {
    if (!primaryId) return []
    const flat: AdultSearchHit[] = []
    for (const section of sections) {
      for (const hit of sectionItems(section)) {
        if (adultHitUrl(hit) && adultHitImage(hit)) flat.push(hit)
        if (flat.length >= 8) break
      }
      if (flat.length >= 8) break
    }
    return flat.map((hit) => {
      const url = adultHitUrl(hit)!
      const title = adultHitTitle(hit)
      return {
        title,
        image: adultHitImage(hit),
        href: adultTitleHref(primaryId, url, title, adultHitImage(hit)),
        subtitle: primaryName || undefined
      }
    })
  }, [primaryId, primaryName, sections])

  return { primaryId, primaryName, sections, loading, error, heroSlides, reload: load }
}

export async function searchAdultTitles(term: string, filters: AdultSearchFilters) {
  const query = buildAdultSearchQuery(term, filters)
  if (!query) return [] as AdultSearchHit[]
  const id = getAdultPrimaryModuleId()
  if (!id) throw new Error('Pick a primary NSFW module in Adult settings')
  await whenBridgeReady()
  const native = getNative()
  if (!native.searchAdult) throw new Error('Adult search requires the iOS app')
  const { results: first } = await native.searchAdult({ moduleId: id, query, allowNsfw: true })
  let hits = Array.isArray(first) ? first : []
  if (hits.length === 0 && !term.trim() && filters.genres.length === 1 && !/^genre:/i.test(query)) {
    const { results: second } = await native.searchAdult({
      moduleId: id,
      query: `genre:${filters.genres[0]}`,
      allowNsfw: true
    })
    hits = Array.isArray(second) ? second : []
  }
  return hits
}

export function useAdultSearch(bootQ = '', bootGenre = '') {
  const [term, setTerm] = useState(bootQ)
  const [filters, setFilters] = useState<AdultSearchFilters>(() =>
    bootGenre ? { genres: [bootGenre] } : { ...DEFAULT_ADULT_SEARCH_FILTERS, genres: [] }
  )
  const [results, setResults] = useState<AdultSearchHit[]>([])
  const [genreOptions, setGenreOptions] = useState<string[]>(() =>
    adultGenreCatalog(readAdultHomeSnapshot().genres)
  )
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState('')
  const [moduleId, setModuleId] = useState<string | null>(null)
  const [submitted, setSubmitted] = useState(false)

  const refreshMeta = useCallback(async () => {
    if (!isAdultModeOn()) return
    await whenBridgeReady()
    const id = getAdultPrimaryModuleId()
    setModuleId(id)
    const cached = readAdultHomeSnapshot().genres
    if (cached.length) {
      setGenreOptions(adultGenreCatalog(cached))
      return
    }
    const native = getNative()
    if (!id || !native.browseAdultHome) {
      setGenreOptions(adultGenreCatalog(null))
      return
    }
    try {
      const { genres } = await native.browseAdultHome({ moduleId: id, allowNsfw: true })
      setGenreOptions(adultGenreCatalog(genres))
    } catch {
      setGenreOptions(adultGenreCatalog(null))
    }
  }, [])

  const runSearch = useCallback(async (nextTerm: string, nextFilters: AdultSearchFilters) => {
    const query = buildAdultSearchQuery(nextTerm, nextFilters)
    setSubmitted(Boolean(query))
    setResults([])
    setError('')
    if (!query) return
    setLoading(true)
    try {
      const hits = await searchAdultTitles(nextTerm, nextFilters)
      if (!isAdultModeOn()) return
      setResults(hits)
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e))
      setResults([])
    } finally {
      setLoading(false)
    }
  }, [])

  useEffect(() => {
    void refreshMeta()
    return subscribeAdultMode((on) => {
      if (on) void refreshMeta()
    })
  }, [refreshMeta])

  useEffect(() => {
    if (bootQ || bootGenre) {
      const next = { genres: bootGenre ? [bootGenre] : [] }
      setTerm(bootQ)
      setFilters(next)
      void runSearch(bootQ, next)
    }
  }, [bootQ, bootGenre, runSearch])

  return {
    term,
    setTerm,
    filters,
    setFilters,
    results,
    genreOptions,
    loading,
    error,
    moduleId,
    submitted,
    activeCount: countAdultSearchFilters(filters),
    chips: filters.genres.map((g) => ({ key: `genre:${g}`, label: g })),
    runSearch,
    removeChip: (key: string) => {
      if (!key.startsWith('genre:')) return
      const g = key.slice('genre:'.length)
      const next = { genres: filters.genres.filter((x) => x !== g) }
      setFilters(next)
      void runSearch(term, next)
    },
    clearFilters: () => {
      const next = { ...DEFAULT_ADULT_SEARCH_FILTERS, genres: [] as string[] }
      setFilters(next)
      void runSearch(term, next)
    }
  }
}

export async function loadAdultEpisodes(moduleId: string, showUrl: string) {
  if (!isAdultModeOn() || !moduleId || !showUrl) return [] as AdultEpisode[]
  await whenBridgeReady()
  const native = getNative()
  if (!native.adultExtractEpisodes) throw new Error('Episode list requires the iOS app')
  const { episodes } = await native.adultExtractEpisodes({ moduleId, showUrl, allowNsfw: true })
  return Array.isArray(episodes) ? episodes : []
}

export async function playAdultEpisode(opts: {
  moduleId: string
  title: string
  episode: AdultEpisode
  index: number
}) {
  const url = adultEpisodeUrl(opts.episode)
  if (!url) throw new Error('Episode has no URL')
  const native = getNative()
  if (!native.adultExtractStreams || !native.playStream) throw new Error('Playback requires the iOS app')
  await whenBridgeReady()
  const { candidates } = await native.adultExtractStreams({
    moduleId: opts.moduleId,
    episodeUrl: url,
    allowNsfw: true
  })
  const watch = getWatchSettings()
  const pick = chooseSource(Array.isArray(candidates) ? candidates : [], new Set(), watch.lowData)
  if (!pick?.url) throw new Error('No stream candidates')
  await native.playStream({
    url: pick.url,
    headers: pick.headers,
    title: `${opts.title} · ${adultEpisodeLabel(opts.episode, opts.index)}`,
    episode: adultEpisodeNumber(opts.episode, opts.index),
    isIncognito: true,
    subtitle: pick.subtitle,
    playerHint: 'avplayer',
    lowData: watch.lowData,
    bufferAhead: watch.bufferAhead,
    resolution: pick.quality,
    sourceLabel: pick.title || opts.moduleId,
    autoSkipOpEd: watch.autoSkipOpEd,
    gestureSeekEnabled: watch.gestureSeekEnabled,
    doubleTapSeekSec: watch.doubleTapSeekSec,
    tripleTapSeekSec: watch.tripleTapSeekSec
  })
  try {
    await native.recordModuleSuccess?.({ moduleId: opts.moduleId, anilistId: 0 })
  } catch {
    /* optional */
  }
}

export async function saveAdultEpisode(opts: {
  moduleId: string
  showUrl: string
  title: string
  episode: AdultEpisode
  index: number
}) {
  const url = adultEpisodeUrl(opts.episode)
  if (!url) throw new Error('Episode has no URL')
  const native = getNative()
  if (!native.adultExtractStreams || !native.enqueueDownload) throw new Error('Downloads require the iOS app')
  await whenBridgeReady()
  const { candidates } = await native.adultExtractStreams({
    moduleId: opts.moduleId,
    episodeUrl: url,
    allowNsfw: true
  })
  const pick = (Array.isArray(candidates) ? candidates : [])[0]
  if (!pick?.url) throw new Error('No stream candidates')
  await native.enqueueDownload({
    source: pick.url,
    kind: pick.kind === 'hls' ? 'hls' : 'http',
    headers: pick.headers,
    mediaId: mediaIdFromShowUrl(opts.showUrl),
    episode: adultEpisodeNumber(opts.episode, opts.index),
    seriesTitle: opts.title,
    episodeTitle: adultEpisodeLabel(opts.episode, opts.index),
    resolution: pick.quality,
    sourceLabel: pick.title || pick.quality || opts.moduleId,
    seasonLabel: 'Adult',
    isIncognito: isIncognitoMode(),
    isAdult: true
  })
}

export function useAdultTitle(moduleId: string, showUrl: string) {
  const [episodes, setEpisodes] = useState<AdultEpisode[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')

  const load = useCallback(async () => {
    if (!isAdultModeOn() || !moduleId || !showUrl) return
    setLoading(true)
    setError('')
    try {
      setEpisodes(await loadAdultEpisodes(moduleId, showUrl))
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e))
      setEpisodes([])
    } finally {
      setLoading(false)
    }
  }, [moduleId, showUrl])

  useEffect(() => {
    void load()
    return subscribeAdultMode((on) => {
      if (on) void load()
    })
  }, [load])

  return { episodes, loading, error, reload: load }
}

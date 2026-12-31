import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import {
  searchAnime,
  DEFAULT_SEARCH_FILTERS,
  countActiveSearchFilters,
  fetchViewerAnimeList,
  type AnimeMedia,
  type AnimeSearchFilters
} from '@/lib/anilist'
import { isAnilistConnected, isMalConnected, subscribeAuthChanged } from '@/lib/auth'
import { readSearchSession, writeSearchSession } from '@/lib/search/session'
import { peekHomeRails } from '@/lib/anilist/homeCache'
import { subscribeHomeSnapshot } from '@/lib/home/store'
import {
  applyListMembership,
  chipLabels,
  consumePendingSearchPreset,
  mergeSearchFilters,
  removeChip
} from './searchFilters'

export const LIST_ERROR = 'Couldn’t load your list. Check your connection and that you’re still signed in.'
const LIST_STATUSES = ['CURRENT', 'REPEATING', 'COMPLETED', 'PAUSED', 'PLANNING', 'DROPPED']

export function useSearch(active = true) {
  const boot = useRef(readSearchSession())
  const requestId = useRef(0)
  const [term, setTerm] = useState(boot.current.term)
  const [filters, setFilters] = useState<AnimeSearchFilters>(boot.current.filters)
  const [results, setResults] = useState<AnimeMedia[]>(boot.current.results)
  const [loading, setLoading] = useState(false)
  const [loadingMore, setLoadingMore] = useState(false)
  const [error, setError] = useState(boot.current.error)
  const [listOn, setListOn] = useState(boot.current.listOn)
  const [page, setPage] = useState(boot.current.page)
  const [hasNextPage, setHasNextPage] = useState(boot.current.hasNextPage)
  const [popular, setPopular] = useState<AnimeMedia[]>([])
  const [submitted, setSubmitted] = useState(boot.current.results.length > 0 || boot.current.page > 1)
  const [lastQuery, setLastQuery] = useState(boot.current.term.trim())
  const includeAdult = false

  useEffect(() => {
    if (!active) return
    setPopular(peekHomeRails()?.trending ?? [])
    return subscribeHomeSnapshot((snapshot) => setPopular(snapshot.trending))
  }, [active])

  const editing = term.trim() !== lastQuery
  const suggestions = useMemo(() => {
    const query = term.trim().toLowerCase()
    if (!editing || !query || countActiveSearchFilters(filters)) return []
    return popular
      .filter(({ title }) =>
        [title.romaji, title.english, title.native].some((name) => name?.toLowerCase().includes(query))
      )
      .slice(0, 4)
  }, [editing, term, filters, popular])

  const chips = useMemo(() => chipLabels(filters), [filters])
  const activeCount = countActiveSearchFilters(filters)

  useEffect(() => {
    writeSearchSession({
      term,
      filters,
      results,
      page,
      hasNextPage,
      error,
      includeAdult: false,
      listOn
    })
  }, [term, filters, results, page, hasNextPage, error, listOn])

  useEffect(() => {
    const check = () => void Promise.all([isAnilistConnected(), isMalConnected()]).then(([al, mal]) => {
      const on = al || mal
      setListOn(on)
      // Ready before the filter is first used.
      if (on) void fetchViewerAnimeList(LIST_STATUSES).catch(() => {})
    })
    check()
    return subscribeAuthChanged(check)
  }, [])

  const runSearch = useCallback(
    async (nextTerm: string, nextFilters: AnimeSearchFilters, pageNum = 1, append = false) => {
      const current = ++requestId.current
      const q = nextTerm.trim()
      const hasFilters = countActiveSearchFilters(nextFilters) > 0
      setSubmitted(Boolean(q || hasFilters))
      setLastQuery(q)
      setLoadingMore(append)
      setLoading(!append && Boolean(q || hasFilters))
      if (!q && !hasFilters) {
        setResults([])
        setHasNextPage(false)
        setPage(1)
        setError('')
        return
      }
      setError('')
      try {
        const out = await searchAnime(q, pageNum, {
          includeAdult,
          genres: nextFilters.genres,
          season: nextFilters.season,
          seasonYear: nextFilters.seasonYear,
          format: nextFilters.format,
          status: nextFilters.status,
          sort: nextFilters.sort
        })
        if (current !== requestId.current) return
        const list = nextFilters.listMembership === 'any' ? [] : await fetchViewerAnimeList(LIST_STATUSES).catch(() => { throw new Error(LIST_ERROR) })
        if (current !== requestId.current) return
        const filtered = applyListMembership(out.media, nextFilters.listMembership, list.map((e) => e.media))
        setResults((prev) => (append ? [...prev, ...filtered] : filtered))
        setHasNextPage(out.hasNextPage)
        setPage(out.currentPage)
      } catch (err) {
        if (current !== requestId.current) return
        setError(err instanceof Error ? err.message : String(err))
        if (!append) {
          setResults([])
          setHasNextPage(false)
        }
      } finally {
        if (current === requestId.current) {
          setLoading(false)
          setLoadingMore(false)
        }
      }
    },
    []
  )

  useEffect(() => {
    if (!active) return
    const preset = consumePendingSearchPreset()
    if (!preset) return
    const nextFilters = mergeSearchFilters(preset.filters)
    const nextTerm = preset.term ?? ''
    setTerm(nextTerm)
    setFilters(nextFilters)
    setResults([])
    setPage(1)
    setHasNextPage(false)
    setError('')
    writeSearchSession({
      term: nextTerm,
      filters: nextFilters,
      results: [],
      page: 1,
      hasNextPage: false,
      error: ''
    })
    void runSearch(nextTerm, nextFilters, 1, false)
  }, [active, runSearch])

  const applyFilters = useCallback((next: AnimeSearchFilters, query = term) => {
    setFilters(next)
    void runSearch(query, next, 1, false)
  }, [term, runSearch])

  return {
    term,
    lastQuery,
    setTerm,
    filters,
    results,
    loading,
    loadingMore,
    error,
    page,
    hasNextPage,
    submitted,
    suggestions,
    chips,
    activeCount,
    listOn,
    runSearch,
    applyFilters,
    removeChip: (key: string) => {
      const next = removeChip(filters, key)
      setFilters(next)
      void runSearch(term, next, 1, false)
    },
    clearFilters: () => {
      const next = { ...DEFAULT_SEARCH_FILTERS, genres: [] as string[] }
      setFilters(next)
      void runSearch(term, next, 1, false)
    },
    loadMore: () => {
      if (!hasNextPage || loadingMore) return
      void runSearch(term, filters, page + 1, true)
    }
  }
}

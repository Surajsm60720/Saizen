'use client'

import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { usePathname } from 'next/navigation'
import Link from 'next/link'
import { ChevronRight, X } from 'lucide-react'
import {
  searchAnime,
  displayTitle,
  DEFAULT_SEARCH_FILTERS,
  countActiveSearchFilters,
  MEDIA_FORMAT_OPTIONS,
  MEDIA_SORT_OPTIONS,
  MEDIA_STATUS_OPTIONS,
  SEASON_OPTIONS,
  fetchViewerAnimeList,
  type AnimeMedia,
  type AnimeSearchFilters
} from '@/lib/anilist'
import { isAnilistConnected, isMalConnected, subscribeAuthChanged } from '@/lib/auth'
import { readSearchSession, writeSearchSession, consumePendingSearchPreset, mergeSearchFilters } from '@/lib/search/session'
import { peekHomeRails } from '@/lib/anilist/homeCache'
import { subscribeHomeSnapshot } from '@/lib/home/store'
import { PageHeader, PosterCard, PosterGrid, SearchFiltersSheet } from '@/components/saizen'
import { Badge } from '@/components/ui/badge'
import { Button } from '@/components/ui/button'
import { SearchBar } from '@/app/app/search/SearchBar'

const LIST_STATUSES = ['CURRENT', 'REPEATING', 'COMPLETED', 'PAUSED', 'PLANNING', 'DROPPED']

function applyListMembership(
  media: AnimeMedia[],
  membership: AnimeSearchFilters['listMembership'],
  list: Array<{ id: number; idMal?: number | null }>
): AnimeMedia[] {
  if (membership === 'any') return media
  // A MAL title AniList doesn't know keeps its MAL id, so its MAL id decides.
  const listed = (m: AnimeMedia) => list.some((e) => (e.idMal ? e.idMal === m.idMal : e.id === m.id))
  return media.filter((m) => listed(m) === (membership === 'in'))
}

function chipLabels(filters: AnimeSearchFilters): Array<{ key: string; label: string }> {
  const chips: Array<{ key: string; label: string }> = []
  for (const g of filters.genres) chips.push({ key: `genre:${g}`, label: g })
  if (filters.seasonYear != null) {
    chips.push({ key: 'year', label: String(filters.seasonYear) })
  }
  if (filters.season) {
    const s = SEASON_OPTIONS.find((o) => o.value === filters.season)
    chips.push({ key: 'season', label: s?.label ?? filters.season })
  }
  if (filters.format) {
    const f = MEDIA_FORMAT_OPTIONS.find((o) => o.value === filters.format)
    chips.push({ key: 'format', label: f?.label ?? filters.format })
  }
  if (filters.status) {
    const st = MEDIA_STATUS_OPTIONS.find((o) => o.value === filters.status)
    chips.push({ key: 'status', label: st?.label ?? filters.status })
  }
  if (filters.sort !== 'SEARCH_MATCH') {
    const so = MEDIA_SORT_OPTIONS.find((o) => o.value === filters.sort)
    chips.push({ key: 'sort', label: so?.label ?? filters.sort })
  }
  if (filters.listMembership === 'in') {
    chips.push({ key: 'list', label: 'In my list' })
  } else if (filters.listMembership === 'out') {
    chips.push({ key: 'list', label: 'Not in my list' })
  }
  return chips
}

function removeChip(filters: AnimeSearchFilters, key: string): AnimeSearchFilters {
  if (key.startsWith('genre:')) {
    const g = key.slice('genre:'.length)
    return { ...filters, genres: filters.genres.filter((x) => x !== g) }
  }
  if (key === 'year') return { ...filters, seasonYear: null }
  if (key === 'season') return { ...filters, season: null }
  if (key === 'format') return { ...filters, format: null }
  if (key === 'status') return { ...filters, status: null }
  if (key === 'sort') return { ...filters, sort: 'SEARCH_MATCH' }
  if (key === 'list') return { ...filters, listMembership: 'any' }
  return filters
}

export default function SearchPage() {
  const pathname = usePathname()
  const isActive = pathname.startsWith('/app/search')
  const boot = useRef(readSearchSession())

  const [term, setTerm] = useState(boot.current.term)
  const [filters, setFilters] = useState<AnimeSearchFilters>(boot.current.filters)
  const [sheetOpen, setSheetOpen] = useState(false)
  const [results, setResults] = useState<AnimeMedia[]>(boot.current.results)
  const [loading, setLoading] = useState(false)
  const [loadingMore, setLoadingMore] = useState(false)
  const [error, setError] = useState(boot.current.error)
  /** Main Search is always SFW — Adult Mode has its own tab. */
  const includeAdult = false
  const [listOn, setListOn] = useState(boot.current.listOn)
  const [page, setPage] = useState(boot.current.page)
  const [hasNextPage, setHasNextPage] = useState(boot.current.hasNextPage)
  const [popular, setPopular] = useState<AnimeMedia[]>([])
  useEffect(() => {
    if (!isActive) return
    setPopular(peekHomeRails()?.trending ?? [])
    return subscribeHomeSnapshot((snapshot) => setPopular(snapshot.trending))
  }, [isActive])
  const [submitted, setSubmitted] = useState(boot.current.results.length > 0 || boot.current.page > 1)
  const [lastQuery, setLastQuery] = useState(boot.current.term.trim())
  const editing = term.trim() !== lastQuery
  const suggestions = useMemo(() => {
    const query = term.trim().toLowerCase()
    if (!editing || !query || countActiveSearchFilters(filters)) return []
    return popular.filter(({ title }) =>
      [title.romaji, title.english, title.native].some((name) => name?.toLowerCase().includes(query))
    ).slice(0, 4)
  }, [editing, term, filters, popular])
  const requestId = useRef(0)
  const inputRef = useRef<HTMLInputElement>(null)
  const resultsRef = useRef<HTMLDivElement>(null)
  const activeCount = countActiveSearchFilters(filters)
  const chips = useMemo(() => chipLabels(filters), [filters])

  // Persist session whenever meaningful state changes (survives keep-alive + remount).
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

  // Dismiss keyboard on leave; never restore focus on return (tap to type).
  useEffect(() => {
    inputRef.current?.blur()
    if (!isActive) setSheetOpen(false)
  }, [isActive])

  // Dismiss keyboard when the user scrolls the results — NOT on window scroll.
  // iOS WKWebView scrolls the page when focusing an input (to keep it visible);
  // a window scroll listener was immediately blurring and collapsing the keyboard.
  useEffect(() => {
    if (!isActive) return
    const el = resultsRef.current
    if (!el) return
    const dismiss = () => {
      const active = document.activeElement
      if (active instanceof HTMLElement && (active === inputRef.current || active.tagName === 'INPUT')) {
        active.blur()
      }
      writeSearchSession({ scrollY: window.scrollY })
    }
    el.addEventListener('touchmove', dismiss, { passive: true })
    el.addEventListener('wheel', dismiss, { passive: true })
    return () => {
      el.removeEventListener('touchmove', dismiss)
      el.removeEventListener('wheel', dismiss)
    }
  }, [isActive])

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
        const list = nextFilters.listMembership === 'any' ? [] : await fetchViewerAnimeList(LIST_STATUSES).catch(() => {
          throw new Error('Couldn’t load your list. Check your connection and that you’re still signed in.')
        })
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
    [includeAdult]
  )

  // Home "View more" (and keep-alive revisits): apply one-shot filter preset.
  useEffect(() => {
    if (!isActive) return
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
  }, [isActive, runSearch])

  function onApplyFilters(next: AnimeSearchFilters) {
    setFilters(next)
    inputRef.current?.blur()
    void runSearch(term, next, 1, false)
  }

  function onRemoveChip(key: string) {
    const next = removeChip(filters, key)
    setFilters(next)
    void runSearch(term, next, 1, false)
  }

  function clearAllFilters() {
    const next = { ...DEFAULT_SEARCH_FILTERS, genres: [] as string[] }
    setFilters(next)
    void runSearch(term, next, 1, false)
  }

  function openAnime() {
    // Blur before route change so WKWebView doesn't keep the keyboard up mid-nav.
    inputRef.current?.blur()
    writeSearchSession({ scrollY: window.scrollY })
  }

  return (
    <>
      <PageHeader title="Search" />
      <SearchBar
        inputRef={inputRef}
        term={term}
        loading={!editing && (loading || loadingMore)}
        count={activeCount}
        onChange={setTerm}
        onClear={() => {
          setTerm('')
          void runSearch('', filters)
          inputRef.current?.focus()
        }}
        onSubmit={() => {
          inputRef.current?.blur()
          void runSearch(term, filters)
        }}
        onFilters={() => {
          inputRef.current?.blur()
          setSheetOpen(true)
        }}
      />

      {chips.length > 0 ? (
        <div className="mt-4 flex flex-wrap items-center gap-2">
          {chips.map((c) => (
            <button
              key={c.key}
              type="button"
              onClick={() => onRemoveChip(c.key)}
              className="min-h-10"
              aria-label={`Remove filter ${c.label}`}
            >
              <Badge
                variant="outline"
                className="gap-1 rounded-full border-primary/30 bg-primary/10 px-2.5 py-1 text-xs text-foreground"
              >
                {c.label}
                <X className="size-3 opacity-70" />
              </Badge>
            </button>
          ))}
          <button
            type="button"
            className="px-1 text-xs text-muted-foreground underline-offset-2 hover:text-foreground hover:underline"
            onClick={clearAllFilters}
          >
            Clear filters
          </button>
        </div>
      ) : null}

      <div ref={resultsRef}>
        {!editing && error ? (
          <div role="alert" className="mt-4 text-sm">
            <p className="text-destructive">{error}</p>
            <button className="min-h-11 text-primary" onClick={() => void runSearch(term, filters)}>Try again</button>
          </div>
        ) : null}
        {!editing && loading ? <p role="status" className="text-meta mt-5">Searching…</p> : null}
        {!loading && !error && !results.length && submitted && term.trim() === lastQuery ? (
          <div className="mt-6">
            <h2 role="status" className="text-section">No matches{hasNextPage ? ' on this page' : ''}</h2>
            <p className="text-meta mt-2">{hasNextPage ? 'Try the next page.' : 'Check the spelling or try another title.'}</p>
            <button className="min-h-11 text-sm text-primary" onClick={() => {
              inputRef.current?.focus()
              inputRef.current?.select()
            }}>Edit search</button>
          </div>
        ) : null}
        {editing && (
          <div className="mt-3">
            <button type="button" className="flex min-h-11 w-full items-center justify-between gap-3 text-left text-sm text-primary"
              onClick={() => {
                inputRef.current?.blur()
                void runSearch(term, filters)
              }}>
              <span className="truncate">{term.trim() ? `Search for “${term.trim()}”` : 'Clear title'}</span>
              <ChevronRight className="size-4 shrink-0" />
            </button>
            {suggestions.length > 0 && <h2 className="text-section mt-4">From trending</h2>}
            {suggestions.map((media) => (
              <Link key={media.id} href={`/app/anime/?id=${media.id}`} scroll={false} onClick={openAnime}
                className="flex min-h-14 items-center gap-3 border-b border-border/60 py-2 text-sm">
                {media.coverImage?.large && <img alt="" className="h-14 w-10 rounded-md object-cover" src={media.coverImage.large} />}
                <span className="line-clamp-2 flex-1">{displayTitle(media)}</span>
                <ChevronRight className="size-4 text-muted-foreground" />
              </Link>
            ))}
          </div>
        )}
        {!editing && !loading && results.length > 0 ? (
          <>
            <h2 className="text-section mt-5 mb-2">Results</h2>
            <ul className="grid gap-x-6 sm:grid-cols-2 lg:grid-cols-3">
              {results.map((media) => (
                <li key={media.id} className="border-b border-border/60">
                  <Link href={`/app/anime/?id=${media.id}`} onClick={openAnime} scroll={false}
                    className="flex min-h-16 items-center gap-3 py-2 active:opacity-70">
                    {media.coverImage?.large ? (
                      <img loading="lazy" className="h-14 w-10 shrink-0 rounded-md object-cover" src={media.coverImage.large} alt="" />
                    ) : null}
                    <div className="min-w-0 flex-1">
                      <h3 className="line-clamp-2 font-sans text-[0.9375rem] font-semibold leading-snug">{displayTitle(media)}</h3>
                      {media.title.english && media.title.english !== displayTitle(media) && (
                        <p className="text-meta truncate">{media.title.english}</p>
                      )}
                      <p className="text-meta mt-1">
                        {[media.format, media.seasonYear, media.episodes ? `${media.episodes} eps` : null,
                          media.averageScore ? `${media.averageScore}%` : null].filter(Boolean).join(' · ')}
                      </p>
                    </div>
                    <ChevronRight className="size-4 shrink-0 text-muted-foreground" />
                  </Link>
                </li>
              ))}
            </ul>
          </>
        ) : null}
        {!editing && !loading && !submitted && !results.length ? (
          <>
            <h2 className="text-section mt-6 mb-3">Explore by genre</h2>
            <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
              {['Fantasy', 'Action', 'Drama', 'Comedy'].map((genre) => {
                const pick = popular.find((m) => m.genres?.includes(genre) && (m.bannerImage || m.coverImage?.large))
                const art = pick?.bannerImage || pick?.coverImage?.large
                return (
                  <button key={genre} type="button" className="relative isolate flex h-16 items-end overflow-hidden rounded-xl bg-muted p-3 text-sm font-semibold text-white"
                    onClick={() => onApplyFilters({ ...filters, genres: [genre] })}>
                    {art ? <img alt="" className="absolute inset-0 -z-10 size-full object-cover opacity-45" src={art} /> : null}
                    {genre}
                  </button>
                )
              })}
            </div>
            {popular.length ? (
              <>
                <h2 className="text-section mt-6 mb-3">Trending now</h2>
                <PosterGrid>
                  {popular.slice(0, 12).map((media) => (
                    <PosterCard key={media.id} size="sm" className="w-full min-w-0"
                      href={`/app/anime/?id=${media.id}`} image={media.coverImage?.large}
                      title={displayTitle(media)} onNavigate={openAnime} />
                  ))}
                </PosterGrid>
              </>
            ) : null}
          </>
        ) : null}

        {!loading && hasNextPage && term.trim() === lastQuery ? (
          <div className="mt-6 flex justify-center">
            <Button
              type="button"
              variant="outline"
              className="min-h-11 px-6"
              disabled={loadingMore}
              onClick={() => void runSearch(term, filters, page + 1, true)}
            >
              {loadingMore ? 'Loading…' : 'Load more'}
            </Button>
          </div>
        ) : null}
      </div>

      <SearchFiltersSheet
        open={sheetOpen}
        onOpenChange={setSheetOpen}
        value={filters}
        onApply={onApplyFilters}
        listFilterEnabled={listOn}
      />
    </>
  )
}

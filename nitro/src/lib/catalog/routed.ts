import {
  enterCatalogFallback,
  isAniListOutageError,
  isCatalogFallback,
  leaveCatalogFallback,
  noteAniListProbeScheduled,
  shouldProbeAniList
} from './status'
import { isAnilistConnected, isMalConnected } from '@/lib/auth/tokens'
import {
  fetchViewerAnimeList as alViewerList,
  fetchViewerListEntry as alViewerEntry,
  peekViewerListCache,
  type ViewerListEntryResult
} from '@/lib/anilist/viewer'
import { fetchMalAnimeList, fetchMalListEntry, peekMalListCache } from './malList'
import {
  fetchTrending as alTrending,
  fetchPopular as alPopular,
  fetchSeasonPopular as alSeason,
  fetchAllTimePopular as alAllTime,
  fetchAnime as alAnime,
  fetchMedia as alMedia,
  searchAnime as alSearch,
  fetchAniListGenres as alGenres,
  fetchCharacter as alCharacter,
  fetchStaff as alStaff,
  fetchCharacterMediaPage as alCharacterMediaPage,
  fetchStaffCharactersPage as alStaffCharactersPage,
  fetchStaffMediaPage as alStaffMediaPage,
  fetchMediaRelations as alRelations,
  type AniSeason,
  type SearchAnimeOpts
} from '@/lib/anilist/client'
import {
  fetchGenrePopular as alGenrePopular
} from '@/lib/anilist/viewer'
import {
  fetchWeekSchedule as alWeekSchedule,
  type WeekScheduleResult,
  type WeekScheduleMode
} from '@/lib/anilist/schedule'
import { withCatalogFallback, withCatalogFallbackNullable } from './fallback'
import {
  jikanFetchTrending,
  jikanFetchPopular,
  jikanFetchSeasonPopular,
  jikanFetchAllTimePopular,
  jikanFetchAnime,
  jikanSearchAnime,
  jikanFetchGenres,
  jikanFetchGenrePopular,
  jikanFetchCharacter,
  jikanFetchStaff,
  jikanFetchMediaRelations,
  jikanFetchWeekSchedule
} from './jikanCatalog'

export function fetchTrending(page = 1, perPage = 24) {
  return withCatalogFallback(
    () => alTrending(page, perPage),
    () => jikanFetchTrending(page, perPage),
    'trending'
  )
}

export function fetchPopular(page = 1, perPage = 24) {
  return withCatalogFallback(
    () => alPopular(page, perPage),
    () => jikanFetchPopular(page, perPage),
    'popular'
  )
}

export function fetchSeasonPopular(season?: AniSeason, year?: number, perPage = 24) {
  return withCatalogFallback(
    () => alSeason(season, year, perPage),
    () => jikanFetchSeasonPopular(season, year, perPage),
    'season'
  )
}

export function fetchAllTimePopular(page = 1, perPage = 24) {
  return withCatalogFallback(
    () => alAllTime(page, perPage),
    () => jikanFetchAllTimePopular(page, perPage),
    'allTime'
  )
}

export function fetchAnime(id: number) {
  return withCatalogFallbackNullable(
    () => alAnime(id),
    () => jikanFetchAnime(id),
    'anime'
  )
}

export function fetchMedia(id: number) {
  // MAL's anime catalog has no record for an AniList manga id, so a failure stays a failure.
  return alMedia(id)
}

export function searchAnime(term: string, page = 1, opts?: SearchAnimeOpts) {
  return withCatalogFallback(
    () => alSearch(term, page, opts),
    () => jikanSearchAnime(term, page, opts),
    'search'
  )
}

export function fetchAniListGenres() {
  return withCatalogFallback(
    () => alGenres(),
    () => jikanFetchGenres(),
    'genres'
  )
}

/** Negative ids come from the MAL fallback. The two catalogs share no person ids. */
export function fetchCharacter(id: number) {
  return id < 0 ? jikanFetchCharacter(-id) : alCharacter(id)
}

export function fetchStaff(id: number) {
  return id < 0 ? jikanFetchStaff(-id) : alStaff(id)
}

export async function fetchCharacterMediaPage(id: number, page: number) {
  if (id < 0) return { edges: [], hasNextPage: false }
  return alCharacterMediaPage(id, page)
}

export async function fetchStaffCharactersPage(id: number, page: number) {
  if (id < 0) return { edges: [], hasNextPage: false }
  return alStaffCharactersPage(id, page)
}

export async function fetchStaffMediaPage(id: number, page: number) {
  if (id < 0) return { edges: [], hasNextPage: false }
  return alStaffMediaPage(id, page)
}

export function fetchMediaRelations(id: number) {
  return withCatalogFallbackNullable(
    () => alRelations(id),
    () => jikanFetchMediaRelations(id),
    'relations'
  )
}

export function fetchGenrePopular(genres: string[], perPage = 24) {
  return withCatalogFallback(
    () => alGenrePopular(genres, perPage),
    () => jikanFetchGenrePopular(genres, perPage),
    'genrePopular'
  )
}

export async function fetchViewerAnimeList(
  statusIn: string[] = ['CURRENT', 'REPEATING', 'COMPLETED', 'PAUSED', 'PLANNING'],
  opts?: { force?: boolean }
) {
  const filter = (entries: Awaited<ReturnType<typeof alViewerList>>) => {
    if (!statusIn?.length) return entries
    const allow = new Set(statusIn)
    return entries.filter((e) => allow.has(e.status))
  }

  const [anilistOn, malOn] = await Promise.all([isAnilistConnected(), isMalConnected()])
  const malOnly = malOn && !anilistOn
  if (!malOnly && (!isCatalogFallback() || shouldProbeAniList())) {
    try {
      const list = await alViewerList(statusIn, opts)
      if (isCatalogFallback()) leaveCatalogFallback()
      return list
    } catch (err) {
      if (isAniListOutageError(err)) {
        enterCatalogFallback(
          err instanceof Error ? err.message : 'AniList list unavailable'
        )
        noteAniListProbeScheduled()
      } else {
        const stale = peekViewerListCache({ allowStale: true })
        if (stale?.length) return filter(stale)
        if (!malOn) throw err
        enterCatalogFallback(
          err instanceof Error ? err.message : 'AniList list unavailable'
        )
      }
    }
  }

  if (malOn) {
    try {
      return filter(await fetchMalAnimeList(opts))
    } catch (err) {
      const saved = peekMalListCache()
      if (saved?.length) return filter(saved)
      if (malOnly) throw err
    }
  }

  const stale = peekViewerListCache({ allowStale: true })
  if (stale?.length) return filter(stale)
  return []
}

export async function fetchViewerListEntry(mediaId: number): Promise<ViewerListEntryResult> {
  if (!isCatalogFallback() || shouldProbeAniList()) {
    try {
      const result = await alViewerEntry(mediaId)
      if (isCatalogFallback() && result.status !== 'unavailable') leaveCatalogFallback()
      if (result.status !== 'unavailable') return result
      // unavailable may be outage — try MAL below
      if (!(await isMalConnected())) return result
    } catch (err) {
      if (isAniListOutageError(err)) {
        enterCatalogFallback(
          err instanceof Error ? err.message : 'AniList list entry unavailable'
        )
        noteAniListProbeScheduled()
      } else if (!(await isMalConnected())) {
        throw err
      }
    }
  }

  if (await isMalConnected()) {
    return fetchMalListEntry(mediaId)
  }
  return alViewerEntry(mediaId)
}

export async function fetchWeekSchedule(opts?: {
  force?: boolean
  mode?: WeekScheduleMode
}): Promise<WeekScheduleResult> {
  const [anilistOn, malOn] = await Promise.all([isAnilistConnected(), isMalConnected()])
  const watching = !anilistOn && malOn ? () => fetchViewerAnimeList(['CURRENT', 'REPEATING']) : undefined
  return withCatalogFallback(
    () => alWeekSchedule({ ...opts, watching }),
    async () => {
      const mode: WeekScheduleMode = opts?.mode === 'watching' ? 'watching' : 'season'
      let mediaIds: number[] | null = null
      if (mode === 'watching') {
        const list = await fetchViewerAnimeList(['CURRENT', 'REPEATING'])
        mediaIds = [
          ...new Set(
            list
              .map((e) => e.media?.id)
              .filter((id): id is number => typeof id === 'number')
          )
        ]
        if (!mediaIds.length) {
          return { items: [], mode: 'watching', personalized: true }
        }
      }
      const items = await jikanFetchWeekSchedule({ mediaIds })
      return { items, mode, personalized: mode === 'watching' }
    },
    'schedule'
  )
}

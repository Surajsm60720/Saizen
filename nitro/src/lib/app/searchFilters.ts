import type { AnimeMedia, AnimeSearchFilters } from '@/lib/anilist'
import {
  MEDIA_FORMAT_OPTIONS,
  MEDIA_SORT_OPTIONS,
  MEDIA_STATUS_OPTIONS,
  SEASON_OPTIONS
} from '@/lib/anilist'

export function applyListMembership(
  media: AnimeMedia[],
  membership: AnimeSearchFilters['listMembership'],
  list: Array<{ id: number; idMal?: number | null }>
): AnimeMedia[] {
  if (membership === 'any') return media
  // A MAL title AniList doesn't know keeps its MAL id, so compare MAL ids whenever both have one.
  const listed = (m: AnimeMedia) => list.some((e) => (e.idMal && m.idMal ? e.idMal === m.idMal : e.id === m.id))
  return media.filter((m) => listed(m) === (membership === 'in'))
}

export function chipLabels(filters: AnimeSearchFilters): Array<{ key: string; label: string }> {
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

export function removeChip(filters: AnimeSearchFilters, key: string): AnimeSearchFilters {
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

export {
  consumePendingSearchPreset,
  mergeSearchFilters,
  setPendingSearchPreset
} from '@/lib/search/session'

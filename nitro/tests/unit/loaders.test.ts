import { describe, expect, test, beforeEach, afterEach } from 'bun:test'
import { createMemoryBindings, installHost, resetHostForTests } from '@/host/install'
import {
  applyListMembership,
  chipLabels,
  removeChip
} from '@/lib/app/searchFilters'
import {
  bucketByLocalWeekday,
  getLocalWeekDays,
  localWeekdayIndex
} from '@/lib/time/airingLocal'
import {
  readHomeSnapshot,
  writeHomeSnapshot,
  isHomeFresh
} from '@/lib/home/store'
import type { AnimeMedia, AnimeSearchFilters, AiringScheduleItem } from '@/lib/anilist'

function media(id: number, idMal?: number | null): AnimeMedia {
  return {
    id,
    idMal: idMal ?? null,
    title: { romaji: `Show ${id}`, english: `Show ${id}`, native: null },
    coverImage: { extraLarge: null, large: null, medium: null, color: null },
    bannerImage: null,
    format: 'TV',
    status: 'RELEASING',
    episodes: 12,
    duration: 24,
    season: 'FALL',
    seasonYear: 2026,
    averageScore: 80,
    genres: ['Action'],
    isAdult: false,
    description: null,
    nextAiringEpisode: null
  }
}

describe('app loaders and shared helpers', () => {
  beforeEach(() => {
    resetHostForTests()
    installHost(createMemoryBindings())
  })

  afterEach(() => {
    resetHostForTests()
  })

  test('schedule buckets airing items cleanly across a week boundary', () => {
    // Sunday Dec 27, 2026 23:30 UTC and Monday Dec 28, 2026 00:30 UTC
    const sunLate = Math.floor(Date.UTC(2026, 11, 27, 23, 30, 0) / 1000)
    const monEarly = Math.floor(Date.UTC(2026, 11, 28, 0, 30, 0) / 1000)
    const items: AiringScheduleItem[] = [
      { id: 1, episode: 12, airingAt: sunLate, timeUntilAiring: 0, media: media(10) },
      { id: 2, episode: 1, airingAt: monEarly, timeUntilAiring: 3600, media: media(20) }
    ]
    const buckets = bucketByLocalWeekday(items)
    const total = [...buckets.values()].reduce((sum, list) => sum + list.length, 0)
    expect(total).toBe(2)

    const days = getLocalWeekDays(new Date(sunLate * 1000))
    expect(days.length).toBe(7)
    expect(days.filter((d) => d.isToday).length).toBe(1)
    expect(localWeekdayIndex(new Date(sunLate * 1000))).toBeGreaterThanOrEqual(0)
    expect(localWeekdayIndex(new Date(sunLate * 1000))).toBeLessThanOrEqual(6)
  })

  test('search filters match MAL-only and AniList entries accurately', () => {
    const results = [media(10, 100), media(20, 200), media(-300, 300)]
    const myList = [{ id: 10, idMal: 100 }, { id: -300, idMal: 300 }]
    expect(applyListMembership(results, 'in', myList).map((m) => m.id)).toEqual([10, -300])
    expect(applyListMembership(results, 'out', myList).map((m) => m.id)).toEqual([20])

    const filters: AnimeSearchFilters = {
      genres: ['Action', 'Fantasy'],
      seasonYear: 2026,
      season: 'FALL',
      format: 'TV',
      status: 'RELEASING',
      sort: 'SCORE_DESC',
      listMembership: 'in'
    }
    const chips = chipLabels(filters)
    expect(chips.map((c) => c.key)).toContain('genre:Action')
    expect(chips.map((c) => c.key)).toContain('list')
    const afterRemove = removeChip(removeChip(filters, 'genre:Action'), 'list')
    expect(afterRemove.genres).toEqual(['Fantasy'])
    expect(afterRemove.listMembership).toBe('any')
  })

  test('home snapshot store persists rails and reports freshness', () => {
    expect(isHomeFresh()).toBe(false)
    writeHomeSnapshot({
      trending: [media(1)],
      seasonal: [media(2)],
      allTime: [media(3)],
      ready: true
    })
    const snap = readHomeSnapshot()
    expect(snap.trending.map((m) => m.id)).toEqual([1])
    expect(snap.seasonal.map((m) => m.id)).toEqual([2])
    expect(snap.allTime.map((m) => m.id)).toEqual([3])
    expect(isHomeFresh()).toBe(true)
  })
})

import { describe, expect, test } from 'bun:test'
import {
  buildEpisodeItems,
  enrichEpisodeItems,
  parseStreamingEpisodeNumber
} from '../../src/lib/app/episodes'
import { chipLabels, removeChip, applyListMembership } from '../../src/lib/app/searchFilters'
import { filterCatalog, filterInstalled, isNsfwEntry } from '../../src/lib/app/modules'
import { clampListProgress, LIST_STATUSES, seedListEdit } from '../../src/lib/app/listEdit'
import { DEFAULT_SEARCH_FILTERS } from '../../src/lib/anilist'
import { createCollection, toggleTitle } from '../../src/lib/watch/collections'
import { resumePosition, chooseSource } from '../../src/lib/watch/playback'
import { shouldSaveNext, networkCache } from '../../src/lib/watch/network'
import { sequelChoices, nextSavedEpisode } from '../../src/lib/watch/upNext'
import {
  advanceContinueAfterCompletion,
  dropIdsFromListEntries,
  reconcileContinueWatching
} from '../../src/lib/watch/continueReconcile'

describe('ported playback helpers', () => {
  test('resume only an unfinished episode with a valid position', () => {
    const progress = { positionSec: 243, durationSec: 1440, completed: false }
    expect(resumePosition(progress)).toBe(243)
    expect(resumePosition({ ...progress, completed: true })).toBe(0)
    expect(resumePosition({ ...progress, positionSec: 1441 })).toBe(0)
    expect(resumePosition(null)).toBe(0)
  })

  test('retry skips failed providers and stops when none are left', () => {
    const candidates = [{ moduleId: 'first' }, { moduleId: 'other' }]
    const failed = new Set(['first'])
    expect(chooseSource(candidates, failed)?.moduleId).toBe('other')
    failed.add('other')
    expect(chooseSource(candidates, failed)).toBeUndefined()
  })

  test('low data prefers a smaller fixed stream and can retry a lower quality from the same provider', () => {
    const candidates = [
      { moduleId: 'a', kind: 'mp4' as const, quality: '1080p' },
      { moduleId: 'a', kind: 'mp4' as const, quality: '480p' },
      { moduleId: 'b', kind: 'mp4' as const, quality: '720p' }
    ]
    expect(chooseSource(candidates, new Set(), true)?.quality).toBe('480p')
    expect(chooseSource(candidates, new Set(['a:1080p']), true)?.quality).toBe('480p')
  })
})

describe('ported collections helpers', () => {
  test('collection names are trimmed and unique, and titles toggle independently', () => {
    const lists = createCollection([], '  Weekend  ')
    expect(lists[0]?.name).toBe('Weekend')
    expect(createCollection(lists, 'weekend')).toHaveLength(1)
    expect(createCollection(lists, ' ')).toHaveLength(1)
    const title = { id: 3, title: 'Example' }
    const saved = toggleTitle(lists, 'Weekend', title)
    expect(saved[0]?.items).toEqual([title])
    expect(toggleTitle(saved, 'Weekend', title)[0]?.items).toEqual([])
    expect(lists[0]?.items).toHaveLength(0)
  })
})

describe('ported network helpers', () => {
  test('save next requires consent, Wi-Fi, space and an available episode', () => {
    const state = { enabled: true, wifi: true, freeBytes: 2e9, episode: 4, blocked: new Set<number>() }
    expect(shouldSaveNext(state)).toBe(true)
    expect(shouldSaveNext({ ...state, wifi: false })).toBe(false)
    expect(shouldSaveNext({ ...state, freeBytes: 1e6 })).toBe(false)
    expect(shouldSaveNext({ ...state, blocked: new Set([4]) })).toBe(false)
    expect(shouldSaveNext({ ...state, enabled: false })).toBe(false)
  })

  test('offline cache limits growth and rejects invalid data', () => {
    const store = new Map<string, string>()
    const cache = networkCache({
      getItem: (key) => store.get(key) ?? null,
      setItem: (key, value) => {
        store.set(key, value)
      }
    })
    for (let id = 1; id <= 14; id++) cache.write(id, { id })
    expect(cache.read(1)).toBeNull()
    expect(cache.read(14)).toEqual({ id: 14 })
    store.clear()
    expect(cache.read(14)).toBeNull()
  })
})

describe('ported up next and continue reconcile', () => {
  test('a franchise branch keeps each released sequel and excludes recaps and unreleased titles', () => {
    const edges = [1, 2, 3, 4, 2].map((id) => ({
      relationType: id === 3 ? 'SUMMARY' : 'SEQUEL',
      node: { id, type: 'ANIME', title: { romaji: String(id) }, status: id === 4 ? 'NOT_YET_RELEASED' : 'FINISHED' }
    }))
    expect(sequelChoices(edges).map((item) => item.id)).toEqual([1, 2])
  })

  test('offline playback does not skip a missing episode or cross series', () => {
    const items = [{ mediaId: 3, episode: 2 }, { mediaId: 4, episode: 3 }, { mediaId: 3, episode: 4 }]
    expect(nextSavedEpisode(items, items[0]!)).toBeUndefined()
    expect(nextSavedEpisode(items, { mediaId: 3, episode: 3 })).toEqual(items[2])
  })

  test('drops COMPLETED and DROPPED titles, plus progress that finished the series', () => {
    const ids = dropIdsFromListEntries([
      { status: 'CURRENT', progress: 3, media: { id: 1, episodes: 12 } },
      { status: 'COMPLETED', progress: 12, media: { id: 2, episodes: 12 } },
      { status: 'DROPPED', progress: 2, media: { id: 3, episodes: 12 } },
      { status: 'CURRENT', progress: 24, media: { id: 4, episodes: 24 } },
      { status: 'PAUSED', progress: 5, media: { id: 5, episodes: 12 } }
    ])
    expect(ids.sort((a, b) => a - b)).toEqual([2, 3, 4])
  })

  test('reconcile and advance continue watching', () => {
    expect(reconcileContinueWatching([{ anilistId: 99, title: 'Title 99', episode: 4, updatedAt: 9000 }], [], [99])).toEqual([])
    const local = [{ anilistId: 7, title: 'Title 7', episode: 2, updatedAt: 50 }]
    expect(reconcileContinueWatching(local, [], [])).toEqual(local)
    const merged = reconcileContinueWatching(
      [{ anilistId: 10, title: 'Title 10', episode: 3, updatedAt: 8000 }],
      [{ anilistId: 10, title: 'Title 10', episode: 8, updatedAt: 1000 }],
      []
    )
    expect(merged[0]?.episode).toBe(8)
    expect(advanceContinueAfterCompletion({ anilistId: 1, title: 'Title 1', episode: 12, updatedAt: 1 }, 12, 12, 99)).toBe('remove')
    expect(advanceContinueAfterCompletion({ anilistId: 1, title: 'Title 1', episode: 4, updatedAt: 1 }, 4, 12, 99)).toEqual({
      anilistId: 1,
      title: 'Title 1',
      episode: 5,
      updatedAt: 99
    })
  })
})

describe('episode building', () => {
  test('parses streaming titles and builds unreleased rows', () => {
    expect(parseStreamingEpisodeNumber('Episode 12 - Finale')).toBe(12)
    expect(parseStreamingEpisodeNumber('Crunchyroll')).toBeNull()
    const items = buildEpisodeItems({
      episodeCount: 3,
      status: 'FINISHED',
      streamingEpisodes: [{ title: 'Episode 1 - Start', thumbnail: 'a.jpg', site: 'HIDIVE' }]
    })
    expect(items).toHaveLength(3)
    expect(items[0]?.title).toBe('Start')
    expect(items[2]?.unreleased).toBe(false)
    const airing = buildEpisodeItems({
      episodeCount: 12,
      status: 'RELEASING',
      nextAiringEpisode: { episode: 3, airingAt: 1_800_000_000 }
    })
    expect(airing[2]?.unreleased).toBe(true)
  })

  test('enrich prefers AniZip titles over platform names', () => {
    const base = buildEpisodeItems({ episodeCount: 1, status: 'FINISHED' })
    const enriched = enrichEpisodeItems(base, {
      mediaId: 1,
      aniZipByEp: new Map([[1, { number: 1, title: 'The Real Title', synopsis: 'Plot', thumbnail: 'z.jpg' }]]),
      jikanByEp: new Map(),
      listProgress: null,
      incognito: false
    })
    expect(enriched[0]?.title).toBe('The Real Title')
    expect(enriched[0]?.synopsis).toBe('Plot')
  })
})

describe('search chips, modules, list edit', () => {
  test('search chips round-trip and list membership filters locally', () => {
    const filters = {
      ...DEFAULT_SEARCH_FILTERS,
      genres: ['Action'],
      seasonYear: 2024,
      listMembership: 'in' as const
    }
    const chips = chipLabels(filters)
    expect(chips.map((c) => c.key)).toEqual(['genre:Action', 'year', 'list'])
    expect(removeChip(filters, 'year').seasonYear).toBeNull()
    const media = [{ id: 1 }, { id: 2 }] as never
    expect(applyListMembership(media, 'any', [{ id: 1 }])).toHaveLength(2)
    expect(applyListMembership(media, 'in', [{ id: 1 }]).map((m: { id: number }) => m.id)).toEqual([1])
    expect(applyListMembership([{ id: 5, idMal: null }] as never, 'in', [{ id: 5, idMal: 5 }])).toHaveLength(0)
    // A MAL-only title keeps its MAL id, which AniList may use for something else.
    const found = [{ id: 5, idMal: 50 }, { id: 6, idMal: 60 }] as never
    expect(applyListMembership(found, 'in', [{ id: 5, idMal: 5 }, { id: 900, idMal: 60 }]).map((m: { id: number }) => m.id)).toEqual([6])
    expect(applyListMembership(found, 'out', [{ id: 5, idMal: 5 }, { id: 900, idMal: 60 }]).map((m: { id: number }) => m.id)).toEqual([5])
  })

  test('module filters hide NSFW in the SFW scope and honor query/quality', () => {
    expect(isNsfwEntry({ nsfw: true })).toBe(true)
    const installed = filterInstalled(
      [
        { id: 'a', name: 'Alpha', enabled: true, nsfw: false, order: 0, scriptUrl: 'https://a', scriptPath: '/a' },
        { id: 'b', name: 'Beta', enabled: false, nsfw: true, order: 1, scriptUrl: 'https://b', scriptPath: '/b' }
      ],
      { scope: 'sfw', query: 'alp', enabledOnly: true }
    )
    expect(installed.map((m) => m.id)).toEqual(['a'])
    const catalog = filterCatalog(
      [
        { id: 'c', sourceName: 'Cat', scriptUrl: 'https://c.js', status: 'active', type: 'anime', quality: '1080p', streamType: 'hls', nsfw: false },
        { id: 'd', sourceName: 'Nope', scriptUrl: 'http://d.js', status: 'active', type: 'anime', nsfw: false }
      ],
      { scope: 'sfw', query: '', streamType: 'hls', quality: '1080p' }
    )
    expect(catalog.map((e) => e.id)).toEqual(['c'])
  })

  test('list edit seeds from a found entry and clamps progress', () => {
    expect(LIST_STATUSES.map((s) => s.value)).toContain('CURRENT')
    const seeded = seedListEdit({
      status: 'found',
      entry: { id: 8, status: 'CURRENT', progress: 4, score: 7, repeat: 0, updatedAt: 1, media: { id: 1, title: {} } }
    })
    expect(seeded.values?.progress).toBe(4)
    expect(seeded.isNew).toBe(false)
    expect(clampListProgress(20, 12)).toBe(12)
  })
})

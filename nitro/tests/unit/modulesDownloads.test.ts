import { describe, expect, test } from 'bun:test'
import type { DownloadJob, LibraryEntry, ModuleCatalogEntry, StreamCandidate } from '../../src/shared'
import {
  catalogDetail,
  catalogFilterOptions,
  catalogHealthLabel,
  filterCatalog,
  installedHealthLabel,
  isCatalogUrl,
  languageFamily,
  moduleFilterChips,
  rankCatalog,
  testResultMessage,
  visibleCatalog
} from '../../src/lib/app/modules'
import { pickNamed } from '../../src/lib/app/useModules'
import { candidateKeys, stableOrder } from '../../src/lib/app/sourceOrder'
import { activeJobs, groupLibrary, jobStatusLine, savedEpisodeLabel } from '../../src/lib/downloads/view'

const entry = (id: string, extra: Partial<ModuleCatalogEntry> = {}): ModuleCatalogEntry => ({
  id,
  sourceName: id.toUpperCase(),
  scriptUrl: `https://lib.example/${id}.js`,
  status: 'active',
  type: 'anime',
  ...extra
})

describe('module catalog', () => {
  const catalog = [
    entry('ru', { language: 'Russian', health: 'working', streamType: 'HLS', quality: '1080p' }),
    entry('en2', { language: 'English (SUB/DUB)', health: 'unchecked', streamType: 'mp4', quality: '720p' }),
    entry('en1', { language: 'English', health: 'working', streamType: 'hls', quality: '1080p' }),
    entry('adult', { language: 'English', health: 'working', nsfw: true }),
    entry('none'),
    entry('multi', { language: 'English', streamType: 'HLS/MP4', quality: '1080p - 720p - 480p', health: 'unchecked' })
  ]

  test('language families group variants', () => {
    expect(languageFamily('English (SUB/DUB)')).toBe('English')
    expect(languageFamily('english')).toBe('English')
    expect(languageFamily(null)).toBe('')
  })

  test('English sources that work come first without hiding the rest', () => {
    expect(filterCatalog(catalog, { scope: 'sfw' }).map((e) => e.id)).toEqual(['en1', 'en2', 'multi', 'ru', 'none'])
    expect(rankCatalog([entry('b'), entry('a')]).map((e) => e.id)).toEqual(['a', 'b'])
  })

  test('filters by language, stream type, quality and health and keeps adult apart', () => {
    expect(filterCatalog(catalog, { scope: 'sfw', language: 'English' }).map((e) => e.id)).toEqual(['en1', 'en2', 'multi'])
    expect(filterCatalog(catalog, { scope: 'sfw', streamType: 'HLS' }).map((e) => e.id)).toEqual(['en1', 'multi', 'ru'])
    expect(filterCatalog(catalog, { scope: 'sfw', workingOnly: true }).map((e) => e.id)).toEqual(['en1', 'ru'])
    expect(filterCatalog(catalog, { scope: 'sfw', query: 'russian' }).map((e) => e.id)).toEqual(['ru'])
    expect(filterCatalog(catalog, { scope: 'nsfw' }).map((e) => e.id)).toEqual(['adult'])
  })

  test('filter options are distinct and readable', () => {
    const options = catalogFilterOptions(catalog, 'sfw')
    expect(options.languages).toEqual(['English', 'Russian'])
    expect(options.streamTypes).toEqual(['HLS', 'MP4'])
    expect(options.qualities).toEqual(['1080p', '720p', '480p'])
    expect(catalogDetail(catalog[5]!)).toBe('English · HLS/MP4 · 1080p, 720p, 480p')
  })

  test('chips name every active filter', () => {
    expect(moduleFilterChips({ enabledOnly: true, language: 'English', streamType: 'hls', quality: 'all', workingOnly: true })
      .map((chip) => chip.key)).toEqual(['enabled', 'language', 'stream', 'working'])
  })

  test('rows and health read as plain words', () => {
    expect(catalogDetail(catalog[1]!)).toBe('English (SUB/DUB) · MP4 · 720p')
    expect(catalogHealthLabel('working')).toBe('Working today')
    expect(catalogHealthLabel(null)).toBe('')
    expect(installedHealthLabel(undefined)).toBe('Not tried yet')
    expect(installedHealthLabel({ attempts: 5, successes: 4, height: 1080, incomplete: false, last: 'ready' }))
      .toBe('Played 4 of 5 recent tries · Last try played · Up to 1080p')
    expect(testResultMessage({ ok: true, message: '', searchResults: 3 }, 'Frieren').message).toContain('3 matches')
    expect(testResultMessage({ ok: true, message: 'Works. Episode 1 opened.' }, 'Frieren').message).toBe('Episode 1 opened.')
    expect(testResultMessage({ ok: false, message: 'Timed out' }, '')).toEqual({ title: 'No video found', message: 'Timed out' })
    expect(testResultMessage({ ok: false, message: 'x', searchResults: 0 }, 'Frieren').message).toBe('Doesn’t have “Frieren”. Try another title.')
  })

  test('a test title means the show itself, not a spin-off', () => {
    const show = (id: number, romaji: string, english: string | null = null) => ({ id, title: { romaji, english } }) as never
    const found = [show(3, 'Example 2nd Season'), show(2, 'Example: Minis'), show(1, 'Rei', 'Example: The Long Way’s End')]
    expect(pickNamed(found, "example: the long way's end")?.id).toBe(1)
    expect(pickNamed(found, 'exam')?.id).toBe(3)
    expect(pickNamed([], 'exam')).toBeUndefined()
  })

  test('catalog addresses are told apart from scripts', () => {
    expect(isCatalogUrl('https://x.example/index.json?v=2')).toBe(true)
    expect(isCatalogUrl('https://x.example/source.js')).toBe(false)
  })
})

describe('source sheet order', () => {
  const c = (moduleId: string, quality = '1080p'): StreamCandidate => ({ moduleId, quality, kind: 'hls', url: `https://v.example/${moduleId}/${quality}.m3u8` })

  test('shown rows keep their place while new ones arrive', () => {
    const first = stableOrder([], [c('b'), c('a')])
    expect(first.rows.map((r) => r.candidate.moduleId)).toEqual(['b', 'a'])
    // The final ranking moves "a" above "b" and adds "c" at the top.
    const second = stableOrder(first.order, [c('c'), c('a'), c('b')])
    expect(second.rows.map((r) => r.candidate.moduleId)).toEqual(['b', 'a', 'c'])
    const third = stableOrder(second.order, [c('a'), c('c')])
    expect(third.rows.map((r) => r.candidate.moduleId)).toEqual(['a', 'c'])
  })

  test('two streams from one source get separate keys', () => {
    const keys = candidateKeys([c('a'), c('a')])
    expect(new Set(keys).size).toBe(2)
  })
})

describe('downloads view', () => {
  const lib = (id: string, mediaId: number, episode: number, extra: Partial<LibraryEntry> = {}): LibraryEntry => ({
    id, mediaId, episode, hash: id, progress: 1, date: episode, size: 100, name: `Show ${mediaId}`, files: 1,
    seriesTitle: `Show ${mediaId}`, ...extra
  })

  test('groups saved episodes by title and hides private ones', () => {
    const shows = groupLibrary([
      lib('a2', 1, 2), lib('a1', 1, 1), lib('b1', 2, 1, { date: 99 }), lib('x', 3, 1, { isAdult: true }), lib('y', 4, 1, { isIncognito: true })
    ], false, false)
    expect(shows.map((s) => s.mediaId)).toEqual([2, 1])
    expect(shows[1]!.episodes.map((e) => e.episode)).toEqual([1, 2])
    expect(shows[1]!.bytes).toBe(200)
    expect(groupLibrary([lib('y', 4, 1, { isIncognito: true })], true, false)).toHaveLength(1)
  })

  test('queue skips finished and private jobs and says what is happening', () => {
    const job = (status: DownloadJob['status'], extra: Partial<DownloadJob> = {}): DownloadJob => ({
      id: status, mediaId: 1, episode: 1, seriesTitle: 'Show', source: 'https://v.example/a.m3u8', kind: 'hls', status,
      progress: 0.5, size: 0, downloaded: 0, speed: 0, ...extra
    })
    expect(activeJobs([job('completed'), job('paused'), job('queued', { isAdult: true })], false, false).map((j) => j.id)).toEqual(['paused'])
    expect(jobStatusLine(job('failed', { error: 'No space' }))).toBe('Stopped: No space')
    expect(jobStatusLine(job('queued'))).toBe('Waiting')
  })

  test('episode labels do not repeat the number', () => {
    expect(savedEpisodeLabel({ episode: 3, episodeTitle: 'Episode 3' })).toBe('Episode 3')
    expect(savedEpisodeLabel({ episode: 3, episodeTitle: 'The Hero' })).toBe('Episode 3 · The Hero')
  })
})

test('torrent sources from added catalogs stay out of Browse', () => {
  const entry = (id: string, streamType: string) =>
    ({ id, sourceName: id, streamType, scriptUrl: 'https://example.org/a.js', status: 'active', type: 'anime' }) as ModuleCatalogEntry
  expect(visibleCatalog([entry('good', 'HLS'), entry('swarm', 'Torrent'), entry('torrentio', 'HLS')], 'sfw').map((e) => e.id)).toEqual(['good'])
})

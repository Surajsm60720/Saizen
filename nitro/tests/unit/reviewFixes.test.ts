import { beforeEach, describe, expect, test } from 'bun:test'
import {
  getAppearanceSnapshot,
  getContinueWatchingSnapshot,
  getWatchSettingsSnapshot
} from '../../src/lib/app/hooks'
import { recordContinueWatching } from '../../src/lib/watch/continue'
import { setIncognitoMode } from '../../src/lib/privacy/incognito'
import { setWatchSettings } from '../../src/lib/watch/settings'
import { setAppearance } from '../../src/lib/theme/appearance'
import { bootstrapApp, resetBootstrapForTests } from '../../src/lib/app/bootstrap'
import { resetBridgeReadyForTests } from '../../src/lib/native/ready'
import { createMemoryBindings, installHost, resetHostForTests } from '../../src/host/install'
import { getPlaybackController, resetPlaybackControllerForTests } from '../../src/lib/app/playbackController'
import { createFakeCore, installTestApp, sampleCandidate } from '../helpers'
import type { AnimeMedia } from '../../src/lib/anilist'
import type { EpisodeItem } from '../../src/lib/app/episodes'
import type { LibraryEntry } from '../../src/shared/torrent'

const media = {
  id: 21,
  title: { romaji: 'Test Show' },
  coverImage: { large: null },
  episodes: 12,
  relations: { edges: [] }
}

const titleA: AnimeMedia = {
  id: 9,
  idMal: 9,
  episodes: 3,
  status: 'FINISHED',
  title: { romaji: 'Show A' },
  coverImage: { large: null }
}
const titleB: AnimeMedia = {
  id: 11,
  idMal: 11,
  episodes: 2,
  status: 'FINISHED',
  title: { romaji: 'Show B' },
  coverImage: { large: null }
}
const episodesA: EpisodeItem[] = [
  { number: 1, title: 'Episode 1' },
  { number: 2, title: 'Episode 2' },
  { number: 3, title: 'Episode 3' }
]
const episodesB: EpisodeItem[] = [
  { number: 1, title: 'Episode 1' },
  { number: 2, title: 'Episode 2' }
]

describe('snapshot identity', () => {
  beforeEach(() => {
    resetHostForTests()
    installHost(createMemoryBindings())
  })

  test('continue watching and appearance snapshots keep identity until data changes', () => {
    const firstContinue = getContinueWatchingSnapshot()
    const secondContinue = getContinueWatchingSnapshot()
    expect(secondContinue).toBe(firstContinue)

    const firstAppearance = getAppearanceSnapshot()
    const secondAppearance = getAppearanceSnapshot()
    expect(secondAppearance).toBe(firstAppearance)

    recordContinueWatching(media, 2)
    expect(getContinueWatchingSnapshot()).not.toBe(firstContinue)
    expect(getContinueWatchingSnapshot()).toBe(getContinueWatchingSnapshot())

    setAppearance({ hue: 120 })
    expect(getAppearanceSnapshot()).not.toBe(firstAppearance)
    expect(getAppearanceSnapshot()).toBe(getAppearanceSnapshot())
  })

  test('continue watching snapshot refreshes when incognito or the setting changes', () => {
    recordContinueWatching(media, 1)
    const before = getContinueWatchingSnapshot()
    expect(before).toHaveLength(1)
    setWatchSettings({ continueWatchingEnabled: false })
    expect(getContinueWatchingSnapshot()).toHaveLength(0)
    setWatchSettings({ continueWatchingEnabled: true })
    setIncognitoMode(true)
    expect(getContinueWatchingSnapshot()).toHaveLength(0)
  })

  test('watch settings snapshot keeps identity until settings change', () => {
    const first = getWatchSettingsSnapshot()
    expect(getWatchSettingsSnapshot()).toBe(first)
    setWatchSettings({ autoplayNext: true })
    const next = getWatchSettingsSnapshot()
    expect(next).not.toBe(first)
    expect(next.autoplayNext).toBe(true)
    expect(getWatchSettingsSnapshot()).toBe(next)
  })
})

describe('foreground refresh', () => {
  test('returning to the foreground refreshes once', async () => {
    resetBootstrapForTests()
    resetBridgeReadyForTests()
    resetHostForTests()
    let syncCalls = 0
    const core = createFakeCore({
      'SaizenAuth.syncHistory': () => {
        syncCalls += 1
        return { connected: false }
      }
    })
    installHost({ ...createMemoryBindings(), core, platform: 'ios' })
    await bootstrapApp()
    const afterBoot = syncCalls
    window.dispatchEvent(new Event('focus'))
    window.dispatchEvent(new Event('saizen:foreground'))
    await new Promise((r) => setTimeout(r, 20))
    expect(syncCalls - afterBoot).toBe(1)
  })
})

describe('playback context isolation', () => {
  beforeEach(() => {
    resetPlaybackControllerForTests()
  })

  test('binding another title does not steal the playing title player actions', async () => {
    const resolved: Array<{ id: number; episode: number }> = []
    const core = createFakeCore({
      'SaizenModules.listModules': () => ({
        modules: [{ id: 'alpha', name: 'Alpha', enabled: true, order: 0, scriptUrl: 'https://x', scriptPath: '/x' }]
      }),
      'SaizenModules.resolveStreams': (args) => {
        resolved.push({ id: Number(args.anilistId), episode: Number(args.episode) })
        return { candidates: [sampleCandidate()] }
      },
      'SaizenPlayer.playStream': () => ({}),
      'SaizenModules.recordModuleSuccess': () => ({ ok: true })
    })
    await installTestApp(core)
    const controller = getPlaybackController()
    controller.start()
    const ctxA = { media: titleA, episodes: episodesA, downloadedByEp: new Map(), autoSave: false, unavailableEps: new Set<number>() }
    const ctxB = { media: titleB, episodes: episodesB, downloadedByEp: new Map(), autoSave: false, unavailableEps: new Set<number>() }
    controller.bindTitle(ctxA)
    await controller.searchSources(episodesA[0]!, true)
    controller.bindTitle(ctxB)
    resolved.length = 0
    core.emit('playerAction', { action: 'nextEpisode', anilistId: 9, episode: 1 })
    await new Promise((r) => setTimeout(r, 20))
    expect(resolved).toEqual([{ id: 9, episode: 2 }])
  })

  test('dismissSheet while playing keeps playback bookkeeping', async () => {
    const core = createFakeCore({
      'SaizenModules.listModules': () => ({
        modules: [{ id: 'alpha', name: 'Alpha', enabled: true, order: 0, scriptUrl: 'https://x', scriptPath: '/x' }]
      }),
      'SaizenModules.resolveStreams': () => ({ candidates: [sampleCandidate()] }),
      'SaizenPlayer.playStream': () => ({}),
      'SaizenModules.recordModuleSuccess': () => ({ ok: true })
    })
    await installTestApp(core)
    const controller = getPlaybackController()
    controller.bindTitle({ media: titleA, episodes: episodesA, downloadedByEp: new Map(), autoSave: false, unavailableEps: new Set() })
    await controller.searchSources(episodesA[0]!, true)
    controller.dismissSheet()
    expect(controller.getSnapshot().selected?.number).toBe(1)
    expect(controller.getSnapshot().sheetOpen).toBe(false)
  })

  test('playSaved advances to the next saved episode on nextEpisode', async () => {
    const played: string[] = []
    const library: LibraryEntry[] = [
      { id: 'lib-1', mediaId: 9, episode: 1, hash: 'a', progress: 1, date: 1, size: 1, name: 'e1', files: 1 },
      { id: 'lib-2', mediaId: 9, episode: 2, hash: 'b', progress: 1, date: 1, size: 1, name: 'e2', files: 1 }
    ]
    const core = createFakeCore({
      'SaizenTorrent.playLibraryItem': (args) => {
        played.push(String(args.id))
        return {}
      },
      'SaizenTorrent.library': () => ({ entries: library }),
      'SaizenTorrent.downloadQueue': () => ({ jobs: [] }),
      'SaizenTorrent.storageUsage': () => ({ libraryBytes: 0, cacheBytes: 0, freeBytes: 0 }),
      'SaizenTorrent.downloadFolder': () => ({ path: '' })
    })
    await installTestApp(core)
    const controller = getPlaybackController()
    controller.start()
    await controller.playSaved(library[0]!)
    expect(played).toEqual(['lib-1'])
    core.emit('playerAction', { action: 'nextEpisode', anilistId: 9, episode: 1 })
    await new Promise((r) => setTimeout(r, 20))
    expect(played).toEqual(['lib-1', 'lib-2'])
  })
})

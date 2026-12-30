import { beforeEach, describe, expect, test } from 'bun:test'
import { getPlaybackController, resetPlaybackControllerForTests } from '../../src/lib/app/playbackController'
import { getWatchProgress } from '../../src/lib/watch/progress'
import { createFakeCore, installTestApp, sampleCandidate } from '../helpers'
import type { AnimeMedia } from '../../src/lib/anilist'
import type { EpisodeItem } from '../../src/lib/app/episodes'

const media: AnimeMedia = {
  id: 9,
  idMal: 9,
  episodes: 3,
  duration: 24,
  status: 'FINISHED',
  title: { romaji: 'Controller Show', english: 'Controller Show' },
  coverImage: { large: null }
}

const episodes: EpisodeItem[] = [
  { number: 1, title: 'Episode 1' },
  { number: 2, title: 'Episode 2' },
  { number: 3, title: 'Episode 3' }
]

describe('playback controller', () => {
  beforeEach(async () => {
    resetPlaybackControllerForTests()
  })

  test('auto-play chooses the first source and records continue state', async () => {
    const played: string[] = []
    const core = createFakeCore({
      'SaizenModules.listModules': () => ({
        modules: [{ id: 'alpha', name: 'Alpha', enabled: true, nsfw: false, order: 0, scriptUrl: 'https://x', scriptPath: '/x' }]
      }),
      'SaizenModules.resolveStreams': () => ({
        candidates: [sampleCandidate({ moduleId: 'alpha' }), sampleCandidate({ moduleId: 'beta', url: 'https://cdn.example/b.m3u8' })]
      }),
      'SaizenPlayer.playStream': (args) => {
        played.push(String(args.url))
        return {}
      },
      'SaizenModules.recordModuleSuccess': () => ({ ok: true })
    })
    await installTestApp(core)
    const controller = getPlaybackController()
    controller.bindTitle({ media, episodes, downloadedByEp: new Map(), autoSave: false, unavailableEps: new Set() })
    await controller.searchSources(episodes[0]!, true)
    expect(played).toEqual(['https://cdn.example/ep1.m3u8'])
    expect(controller.getSnapshot().playing).toBe(false)
  })

  test('retry falls back to the next source after a failure', async () => {
    const played: string[] = []
    const core = createFakeCore({
      'SaizenModules.listModules': () => ({
        modules: [
          { id: 'alpha', name: 'Alpha', enabled: true, order: 0, scriptUrl: 'https://x', scriptPath: '/x' },
          { id: 'beta', name: 'Beta', enabled: true, order: 1, scriptUrl: 'https://y', scriptPath: '/y' }
        ]
      }),
      'SaizenModules.resolveStreams': () => ({
        candidates: [
          sampleCandidate({ moduleId: 'alpha', url: 'https://cdn.example/a.m3u8' }),
          sampleCandidate({ moduleId: 'beta', url: 'https://cdn.example/b.m3u8' })
        ]
      }),
      'SaizenPlayer.playStream': (args) => {
        played.push(String(args.url))
        if (played.length === 1) throw new Error('first source failed')
        return {}
      },
      'SaizenModules.recordModuleSuccess': () => ({ ok: true })
    })
    await installTestApp(core)
    const controller = getPlaybackController()
    controller.bindTitle({ media, episodes, downloadedByEp: new Map(), autoSave: false, unavailableEps: new Set() })
    await controller.searchSources(episodes[0]!, true)
    expect(played[0]).toBe('https://cdn.example/a.m3u8')
    await controller.searchSources(episodes[0]!, true, true)
    expect(played.at(-1)).toBe('https://cdn.example/b.m3u8')
  })

  test('cancellation ignores a stale resolve result', async () => {
    let release: (() => void) | undefined
    const core = createFakeCore({
      'SaizenModules.listModules': () => ({
        modules: [{ id: 'alpha', name: 'Alpha', enabled: true, order: 0, scriptUrl: 'https://x', scriptPath: '/x' }]
      }),
      'SaizenModules.resolveStreams': () =>
        new Promise((resolve) => {
          release = () => resolve({ candidates: [sampleCandidate({ moduleId: 'late' })] })
        })
    })
    await installTestApp(core)
    const controller = getPlaybackController()
    controller.bindTitle({ media, episodes, downloadedByEp: new Map(), autoSave: false, unavailableEps: new Set() })
    const pending = controller.searchSources(episodes[0]!, false)
    controller.cancel()
    release?.()
    await pending
    expect(controller.getSnapshot().candidates).toEqual([])
    expect(controller.getSnapshot().selected).toBeNull()
  })

  test('next episode player action works without a mounted screen', async () => {
    const resolved: number[] = []
    const core = createFakeCore({
      'SaizenModules.listModules': () => ({
        modules: [{ id: 'alpha', name: 'Alpha', enabled: true, order: 0, scriptUrl: 'https://x', scriptPath: '/x' }]
      }),
      'SaizenModules.resolveStreams': (args) => {
        resolved.push(Number(args.episode))
        return { candidates: [sampleCandidate()] }
      },
      'SaizenPlayer.playStream': () => ({}),
      'SaizenModules.recordModuleSuccess': () => ({ ok: true })
    })
    await installTestApp(core)
    const controller = getPlaybackController()
    controller.start()
    controller.bindTitle({ media, episodes, downloadedByEp: new Map(), autoSave: false, unavailableEps: new Set() })
    core.emit('playerAction', { action: 'nextEpisode', anilistId: 9, episode: 1 })
    await new Promise((r) => setTimeout(r, 20))
    expect(resolved).toContain(2)
  })

  test('progress events persist watch position through the bridge', async () => {
    const core = createFakeCore()
    await installTestApp(core)
    const controller = getPlaybackController()
    controller.bindTitle({ media, episodes, downloadedByEp: new Map(), autoSave: false, unavailableEps: new Set() })
    core.emit('playbackProgress', {
      anilistId: 9,
      episode: 1,
      positionSec: 120,
      durationSec: 1440,
      idMal: 9
    })
    expect(getWatchProgress(9, 1)?.positionSec).toBe(120)
  })
})

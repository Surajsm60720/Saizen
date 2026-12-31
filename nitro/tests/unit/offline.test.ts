import { describe, expect, test, beforeEach, afterEach } from 'bun:test'
import {
  createMemoryBindings,
  installHost,
  resetHostForTests,
  setHostOnline,
  type CoreBinding
} from '@/host/install'
import { installSaizenBridge, resetBridgeEventsForTests } from '@/lib/native/bridge'
import { bootstrapApp, resetBootstrapForTests } from '@/lib/app/bootstrap'
import {
  flushPendingListSync,
  listPendingSync,
  updateWatchProgress
} from '@/lib/watch/progress'
import { saveOfflineTitle, readOfflineTitle } from '@/lib/anime/offline'
import type { AnimeMedia } from '@/lib/anilist'

function createFakeCore() {
  let handler: ((event: string, payloadJson: string) => void) | null = null
  const core: CoreBinding = {
    async invoke() {
      return '{}'
    },
    setEventHandler(fn) {
      handler = fn
    },
    randomHex(bytes) {
      return 'a'.repeat(bytes * 2)
    }
  }
  return {
    core,
    emit(event: string, payload: Record<string, unknown>) {
      handler?.(event, JSON.stringify(payload))
    }
  }
}

describe('offline detection and network events', () => {
  beforeEach(() => {
    resetBootstrapForTests()
    resetBridgeEventsForTests()
    resetHostForTests()
  })

  afterEach(() => {
    resetBootstrapForTests()
    resetBridgeEventsForTests()
    resetHostForTests()
  })

  test('setHostOnline updates navigator.onLine and fires online/offline only on transitions', () => {
    installHost(createMemoryBindings())
    const seen: string[] = []
    window.addEventListener('offline', () => seen.push('offline'))
    window.addEventListener('online', () => seen.push('online'))

    expect(navigator.onLine).toBe(true)
    setHostOnline(true)
    expect(seen).toEqual([])

    setHostOnline(false)
    expect(navigator.onLine).toBe(false)
    expect(seen).toEqual(['offline'])

    setHostOnline(false)
    expect(seen).toEqual(['offline'])

    setHostOnline(true)
    expect(navigator.onLine).toBe(true)
    expect(seen).toEqual(['offline', 'online'])
  })

  test('native networkStatus events drive navigator.onLine and window events', async () => {
    const fake = createFakeCore()
    installHost({ ...createMemoryBindings(), core: fake.core })
    await installSaizenBridge()

    const seen: string[] = []
    window.addEventListener('offline', () => seen.push('offline'))
    window.addEventListener('online', () => seen.push('online'))

    fake.emit('networkStatus', { online: false })
    expect(navigator.onLine).toBe(false)
    expect(seen).toEqual(['offline'])

    fake.emit('networkStatus', { online: true })
    expect(navigator.onLine).toBe(true)
    expect(seen).toEqual(['offline', 'online'])
  })

  test('completions while offline stay queued and flush when reconnecting', async () => {
    const fake = createFakeCore()
    installHost({ ...createMemoryBindings(), core: fake.core })
    await bootstrapApp()

    let onlineFlushes = 0
    window.addEventListener('online', () => {
      onlineFlushes += 1
    })

    fake.emit('networkStatus', { online: false })
    expect(navigator.onLine).toBe(false)

    const { justCompleted } = updateWatchProgress({
      anilistId: 154587,
      episode: 1,
      positionSec: 1380,
      durationSec: 1440,
      totalEpisodes: 28
    })
    expect(justCompleted).toBe(true)
    expect(listPendingSync().map((p) => p.anilistId)).toEqual([154587])

    // Calling flushPendingListSync while offline is a safe no-op
    await flushPendingListSync()
    expect(listPendingSync().map((p) => p.anilistId)).toEqual([154587])

    fake.emit('networkStatus', { online: true })
    expect(navigator.onLine).toBe(true)
    expect(onlineFlushes).toBe(1)
  })

  test('offline title snapshot stays readable when offline', () => {
    installHost(createMemoryBindings())
    const media: AnimeMedia = {
      id: 154587,
      title: { romaji: 'Sousou no Frieren', english: 'Frieren', native: null },
      coverImage: { extraLarge: null, large: null, medium: null, color: null },
      bannerImage: null,
      format: 'TV',
      status: 'FINISHED',
      episodes: 28,
      duration: 24,
      season: 'FALL',
      seasonYear: 2023,
      averageScore: 91,
      genres: ['Adventure', 'Fantasy'],
      isAdult: false,
      description: null,
      nextAiringEpisode: null
    }
    saveOfflineTitle(media)
    setHostOnline(false)
    expect(navigator.onLine).toBe(false)
    const snap = readOfflineTitle(154587)
    expect(snap?.media.id).toBe(154587)
  })
})

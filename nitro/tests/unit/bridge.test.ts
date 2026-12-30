import { beforeEach, describe, expect, test } from 'bun:test'
import { getNative, refreshNative } from '../../src/lib/native'
import { installSaizenBridge } from '../../src/lib/native/bridge'
import { isBridgeReady, resetBridgeReadyForTests, whenBridgeReady } from '../../src/lib/native/ready'
import { createFakeCore, installTestApp, sampleCandidate } from '../helpers'
import { markBridgeReady } from '../../src/lib/native/ready'

describe('bridge adapter', () => {
  beforeEach(async () => {
    await installTestApp(createFakeCore({
      'SaizenModules.listModules': () => ({
        modules: [{ id: 'alpha', name: 'Alpha', enabled: true, order: 0, scriptUrl: 'https://example/a.js', scriptPath: '/a' }]
      }),
      'SaizenModules.resolveStreams': (args) => ({
        candidates: [sampleCandidate({ moduleId: String(args.query ?? 'alpha') })]
      }),
      'SaizenAuth.getSecureItem': () => ({ value: 'token-json' }),
      'SaizenPlayer.playStream': () => ({})
    }))
  })

  test('getNative talks to Core.invoke and keeps the SaizenNative surface', async () => {
    const native = getNative()
    expect(native.isApp).toBe(true)
    const modules = await native.listModules?.()
    expect(modules?.[0]?.id).toBe('alpha')
    const streams = await native.resolveStreams?.({
      title: 'Show',
      anilistId: 1,
      episode: 1
    })
    expect(streams?.[0]?.url).toContain('https://')
    expect(await native.getSecureItem?.('anilist')).toBe('token-json')
  })

  test('progressive sourcesReady events reach the resolve callback', async () => {
    const core = createFakeCore({
      'SaizenModules.resolveStreams': async (args) => {
        core.emit('sourcesReady', {
          requestId: args.requestId,
          candidates: [sampleCandidate({ moduleId: 'early' })]
        })
        return { candidates: [sampleCandidate({ moduleId: 'final' })] }
      }
    })
    await installTestApp(core)
    const seen: string[] = []
    const result = await getNative().resolveStreams?.(
      { title: 'Show', anilistId: 1, episode: 1 },
      (ready) => {
        seen.push(ready[0]?.moduleId ?? '')
      }
    )
    expect(seen).toEqual(['early'])
    expect(result?.[0]?.moduleId).toBe('final')
  })

  test('whenBridgeReady resolves immediately after markBridgeReady without a 5s stall', async () => {
    resetBridgeReadyForTests()
    const started = Date.now()
    const pending = whenBridgeReady()
    markBridgeReady()
    await pending
    expect(isBridgeReady()).toBe(true)
    expect(Date.now() - started).toBeLessThan(500)
  })

  test('installSaizenBridge is a no-op without Core and getNative stays off-app', async () => {
    await installTestApp(null)
    await installSaizenBridge()
    refreshNative()
    expect(getNative().isApp).toBe(false)
  })
})

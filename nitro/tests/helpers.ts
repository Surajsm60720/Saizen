import type { StreamCandidate } from '../src/shared/stream'
import {
  createMemoryBindings,
  installHost,
  resetHostForTests,
  type CoreBinding
} from '../src/host/install'
import { installSaizenBridge, resetBridgeEventsForTests } from '../src/lib/native/bridge'
import { refreshNative } from '../src/lib/native'
import { markBridgeReady, resetBridgeReadyForTests } from '../src/lib/native/ready'
import { resetPlaybackControllerForTests } from '../src/lib/app/playbackController'

export type FakeCore = CoreBinding & {
  calls: Array<{ plugin: string; method: string; args: Record<string, unknown> }>
  emit(event: string, payload: unknown): void
  handlers: Map<string, (args: Record<string, unknown>) => unknown>
}

export function createFakeCore(
  handlers: Record<string, (args: Record<string, unknown>) => unknown> = {}
): FakeCore {
  const calls: FakeCore['calls'] = []
  const map = new Map(Object.entries(handlers))
  let eventHandler: ((event: string, payloadJson: string) => void) | null = null
  return {
    calls,
    handlers: map,
    invoke: async (plugin, method, argsJson) => {
      const args = argsJson ? (JSON.parse(argsJson) as Record<string, unknown>) : {}
      calls.push({ plugin, method, args })
      const handler = map.get(`${plugin}.${method}`)
      if (!handler) return JSON.stringify({})
      const result = await handler(args)
      return JSON.stringify(result ?? {})
    },
    setEventHandler(handler) {
      eventHandler = handler
    },
    randomHex(bytes) {
      return Array.from({ length: bytes }, (_, i) => ((i * 17 + 3) % 256).toString(16).padStart(2, '0')).join('')
    },
    emit(event, payload) {
      eventHandler?.(event, JSON.stringify(payload))
    }
  }
}

export function sampleCandidate(partial: Partial<StreamCandidate> = {}): StreamCandidate {
  return {
    url: 'https://cdn.example/ep1.m3u8',
    moduleId: 'alpha',
    kind: 'hls',
    quality: '1080p',
    title: 'Alpha 1080p',
    ...partial
  }
}

export async function installTestApp(core?: FakeCore | null): Promise<FakeCore | null> {
  resetPlaybackControllerForTests()
  resetBridgeReadyForTests()
  resetBridgeEventsForTests()
  resetHostForTests()
  const fake = core === undefined ? createFakeCore() : core
  installHost({
    ...createMemoryBindings(),
    core: fake,
    platform: 'ios'
  })
  await installSaizenBridge()
  refreshNative()
  markBridgeReady()
  return fake
}

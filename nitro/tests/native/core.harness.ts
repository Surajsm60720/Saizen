import { describe, expect, it } from 'nitro-ui-harness'
import { Core } from 'app-core'

const core = new Core()

async function invoke(plugin: string, method: string, args: Record<string, unknown> = {}) {
  const raw = await core.invoke(plugin, method, JSON.stringify(args))
  return JSON.parse(raw) as Record<string, unknown>
}

describe('Core native bridge', () => {
  it('lists installed modules', async () => {
    const result = await invoke('SaizenModules', 'listModules')
    expect(Array.isArray(result.modules)).toBe(true)
  })

  it('returns the download queue', async () => {
    const result = await invoke('SaizenTorrent', 'downloadQueue')
    expect(Array.isArray(result.jobs)).toBe(true)
  })

  it('returns the download library', async () => {
    const result = await invoke('SaizenTorrent', 'library')
    expect(Array.isArray(result.entries)).toBe(true)
  })

  it('reports storage usage', async () => {
    const result = await invoke('SaizenTorrent', 'storageUsage')
    expect(typeof result.libraryBytes).toBe('number')
    expect(typeof result.cacheBytes).toBe('number')
    expect(typeof result.freeBytes).toBe('number')
    expect(typeof result.wifiAvailable).toBe('boolean')
  })

  it('keeps numeric 0 and 1 as numbers in plugin results', async () => {
    const info = await invoke('SaizenTorrent', 'torrentInfo', { hash: '' })
    const speed = info.speed as Record<string, unknown>
    const time = info.time as Record<string, unknown>
    const peers = info.peers as Record<string, unknown>
    const pieces = info.pieces as Record<string, unknown>
    expect(typeof speed.up).toBe('number')
    expect(speed.up).toBe(0)
    expect(typeof time.remaining).toBe('number')
    expect(time.remaining).toBe(0)
    expect(typeof peers.leechers).toBe('number')
    expect(peers.leechers).toBe(0)
    expect(typeof pieces.total).toBe('number')
    expect(pieces.total).toBe(0)
    const modules = await invoke('SaizenModules', 'listModules')
    for (const entry of (modules.modules as Array<Record<string, unknown>>) ?? []) {
      expect(typeof entry.order).toBe('number')
      expect(typeof entry.enabled).toBe('boolean')
    }
  })

  it('rejects a keychain key outside the allowlist', async () => {
    await expect(core.invoke('SaizenAuth', 'getSecureItem', JSON.stringify({ key: 'not-allowed' }))).rejects.toThrow(
      /Secure key not allowed/,
    )
  })

  it('rejects playStream for a non-loopback http URL', async () => {
    await expect(
      core.invoke('SaizenPlayer', 'playStream', JSON.stringify({ url: 'http://example.com/video.mp4' })),
    ).rejects.toThrow(/https/)
  })

  it('rejects an unknown plugin method', async () => {
    await expect(core.invoke('SaizenModules', 'notARealMethod', '{}')).rejects.toThrow(/Unknown method/)
  })

  it('returns random hex of the requested length', () => {
    const hex = core.randomHex(16)
    expect(hex).toMatch(/^[0-9a-f]{32}$/)
    expect(core.randomHex(16)).not.toBe(hex)
  })
})

import { describe, expect, it } from 'nitro-ui-harness'
import '../../src/host/native'
import { bootstrapApp } from '../../src/lib/app/bootstrap'
import { isBridgeReady } from '../../src/lib/native/ready'
import getNative from '../../src/lib/native'
import { fetchTrending } from '../../src/lib/anilist/client'
import { toLocalAiring } from '../../src/lib/time/airingLocal'
import { getWatchSettings, setWatchSettings } from '../../src/lib/watch/settings'
import { isHostInstalled } from '../../src/host/install'

const BIPBOP = 'https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8'

describe('Nitro host integration', () => {
  it('bootstraps the real native host path', async () => {
    expect(isHostInstalled()).toBe(true)
    await bootstrapApp()
    expect(isBridgeReady()).toBe(true)
    expect(getNative().isApp).toBe(true)
  })

  it('persists values through MMKV-backed localStorage', () => {
    const key = 'saizen:harness-mmkv'
    localStorage.setItem(key, 'persisted')
    expect(localStorage.getItem(key)).toBe('persisted')
    localStorage.removeItem(key)
    expect(localStorage.getItem(key)).toBeNull()
  })

  it('dispatches host window events', () => {
    let seen = 0
    const listener = () => {
      seen += 1
    }
    window.addEventListener('saizen:harness-event', listener)
    window.dispatchEvent(new Event('saizen:harness-event'))
    window.removeEventListener('saizen:harness-event', listener)
    expect(seen).toBe(1)
  })

  it('fills crypto bytes from Core.randomHex', () => {
    const bytes = new Uint8Array(16)
    crypto.getRandomValues(bytes)
    expect(bytes.some((value) => value !== 0)).toBe(true)
    expect(crypto.randomUUID()).toMatch(
      /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i,
    )
  })

  it('formats local airing times with Intl and Date', () => {
    const airing = toLocalAiring(1_700_000_000)
    expect(airing).not.toBeNull()
    expect(airing?.labelTime.length).toBeGreaterThan(0)
    expect(airing?.labelDate.length).toBeGreaterThan(0)
    const formatted = new Intl.DateTimeFormat('en-US', {
      hour: 'numeric',
      minute: '2-digit',
    }).format(new Date(1_700_000_000_000))
    expect(formatted.length).toBeGreaterThan(0)
  })

  it('fetches AniList through urql', async () => {
    const media = await fetchTrending(1, 1)
    expect(media.length).toBeGreaterThan(0)
    expect(typeof media[0]?.id).toBe('number')
  })

  it('round-trips settings, keychain, and numeric 0/1 through getNative()', async () => {
    const native = getNative()
    const before = getWatchSettings()
    const saved = setWatchSettings({ autoplayNext: !before.autoplayNext, doubleTapSeekSec: 10 })
    expect(saved.doubleTapSeekSec).toBe(10)
    expect(getWatchSettings().doubleTapSeekSec).toBe(10)
    setWatchSettings({ autoplayNext: before.autoplayNext })

    await native.updateSettings?.({ maxParallelDownloads: 1, torrentSpeed: 0, wifiOnly: true })
    const usage = await native.storageUsage?.()
    expect(typeof usage?.libraryBytes).toBe('number')
    expect(typeof usage?.cacheBytes).toBe('number')

    const dummy = '{"harness":true,"n":0}'
    await native.setSecureItem?.('anilist', dummy)
    expect(await native.getSecureItem?.('anilist')).toBe(dummy)
    await native.deleteSecureItem?.('anilist')
    expect(await native.getSecureItem?.('anilist')).toBeNull()

    const info = await native.torrentInfo?.('')
    expect(info?.speed.up).toBe(0)
    expect(typeof info?.speed.up).toBe('number')
    expect(info?.time.remaining).toBe(0)
    expect(typeof info?.peers.leechers).toBe('number')
  })

  it('plays a public HTTPS stream, receives playbackProgress, then stops', async () => {
    const native = getNative()
    const progress = await new Promise<{ positionSec: number; durationSec: number }>((resolve, reject) => {
      const timer = setTimeout(() => {
        reject(new Error('playbackProgress timeout'))
      }, 25000)
      void native.onPlaybackProgress?.((event) => {
        if (Number(event.anilistId) !== 1 || Number(event.episode) !== 1) return
        clearTimeout(timer)
        resolve({
          positionSec: Number(event.positionSec),
          durationSec: Number(event.durationSec),
        })
      })
      void native.playStream?.({
        url: BIPBOP,
        title: 'Harness HLS',
        anilistId: 1,
        episode: 1,
        playerHint: 'avplayer',
      }).catch((error) => {
        clearTimeout(timer)
        reject(error)
      })
    })
    expect(progress.durationSec).toBeGreaterThanOrEqual(30)
    expect(progress.positionSec).toBeGreaterThanOrEqual(0)
    await native.stopPlayer?.()
  }, 30000)
})

import { installHost, installNativeHost, isHostInstalled } from '@/host/install'
import { installSaizenBridge } from '@/lib/native/bridge'
import { refreshNative } from '@/lib/native'
import { syncHistory } from '@/lib/watch/deviceSync'
import { flushPendingListSync } from '@/lib/watch/progress'
import { markBridgeReady } from '@/lib/native/ready'
import {
  hydrateTokenMirrors,
  scrubLegacyCredentialSecrets,
  clearOAuthCredentialOverrides
} from '@/lib/auth'
import { applyAppearance } from '@/lib/theme/appearance'
import { initDownloadStore } from '@/lib/downloads/store'
import { setDownloadSettings } from '@/lib/downloads/settings'
import { getPlaybackController } from './playbackController'

let bootstrapped: Promise<void> | null = null
let foregroundUnsub: (() => void) | null = null

function onForeground() {
  void flushPendingListSync()
  void syncHistory().catch(() => {})
}

export async function bootstrapApp(): Promise<void> {
  if (bootstrapped) return bootstrapped
  bootstrapped = (async () => {
    if (!isHostInstalled()) {
      if (typeof process !== 'undefined' && process.env?.BUN_TEST) installHost()
      else await installNativeHost()
    }
    if (!isHostInstalled()) throw new Error('Host is not installed')
    applyAppearance()
    await installSaizenBridge()
    refreshNative()
    markBridgeReady()
    scrubLegacyCredentialSecrets()
    clearOAuthCredentialOverrides()
    await hydrateTokenMirrors()
    getPlaybackController().start()
    void syncHistory().catch(() => {})
    setDownloadSettings({})
    initDownloadStore()
    if (typeof navigator === 'undefined' || navigator.onLine) void flushPendingListSync()

    if (typeof window !== 'undefined') {
      const onFocus = () => onForeground()
      window.addEventListener('saizen:foreground', onFocus)
      window.addEventListener('online', onFocus)
      foregroundUnsub = () => {
        window.removeEventListener('saizen:foreground', onFocus)
        window.removeEventListener('online', onFocus)
      }
    }
  })()
  return bootstrapped
}

export function resetBootstrapForTests() {
  foregroundUnsub?.()
  foregroundUnsub = null
  bootstrapped = null
}

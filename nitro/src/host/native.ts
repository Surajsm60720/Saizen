import { MMKV } from 'nitro-mmkv'
import { Core } from 'app-core'
import { Linking } from 'nitro-links'
import { Application } from 'nitro-ui-core'
import { createMemoryStore, createMmkvStore } from './storage'
import { installHost, type CoreBinding } from './install'

function asCore(instance: Core): CoreBinding {
  const core = instance as unknown as CoreBinding
  if (core.invoke == null || core.setEventHandler == null || core.randomHex == null) {
    throw new Error('Core native module is missing invoke, setEventHandler, or randomHex')
  }
  return core
}

const mmkv = new MMKV({ id: 'saizen' })
const core = asCore(new Core())

installHost({
  store: createMmkvStore(mmkv),
  sessionStore: createMemoryStore(),
  core,
  openURL: (url) => Linking.openURL(url),
  platform: 'ios',
  userAgent: 'SaizenNitro/1.0',
  onLine: () => true,
  reducedMotion: () => false,
  subscribeAppState: (listener) => {
    const sub = Application.addOnStateChangedListener((state) => {
      if (state === 'active' || state === 'inactive' || state === 'background') listener(state)
    })
    return () => sub.remove()
  }
})

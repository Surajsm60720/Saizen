import { createMemoryStore, createMmkvStore, createWebStorage } from './storage'
import { installPolyfills } from './polyfills'
import {
  HostEventTarget,
  type CoreBinding,
  type HapticKind,
  type HostBindings,
  type HostStore
} from './types'

export type { CoreBinding, HapticKind, HostBindings, HostStore }
export { createMemoryStore, createMmkvStore }

type InstalledHost = {
  bindings: HostBindings
  windowTarget: HostEventTarget
  localStorage: Storage
  sessionStorage: Storage
}

let installed: InstalledHost | null = null
let hapticHandler: ((kind: HapticKind) => void | Promise<void>) | null = null
let appStateUnsub: (() => void) | null = null
let networkUnsub: (() => void) | null = null
let networkOnlineOverride: boolean | null = null

export function createMemoryBindings(seed?: Map<string, string>): HostBindings {
  return {
    store: createMemoryStore(seed),
    sessionStore: createMemoryStore(),
    core: null,
    platform: 'test',
    userAgent: 'SaizenTest/1.0',
    onLine: () => true,
    reducedMotion: () => false
  }
}

export function getHostBindings(): HostBindings | null {
  return installed?.bindings ?? null
}

export function getCore(): CoreBinding | null {
  return installed?.bindings.core ?? null
}

export function setHapticHandler(handler: ((kind: HapticKind) => void | Promise<void>) | null): void {
  hapticHandler = handler
}

export function triggerHaptic(kind: HapticKind = 'light'): void {
  const reduced = installed?.bindings.reducedMotion?.() ?? false
  if (reduced) return
  const handler = hapticHandler ?? installed?.bindings.haptic
  if (!handler) return
  void Promise.resolve(handler(kind)).catch(() => {})
}

export function isHostInstalled(): boolean {
  return installed != null
}

function defineGlobal(name: string, value: unknown): void {
  Object.defineProperty(globalThis, name, {
    configurable: true,
    enumerable: true,
    writable: true,
    value
  })
}

function buildWindow(host: InstalledHost): Window {
  const target = host.windowTarget
  const win = {
    localStorage: host.localStorage,
    sessionStorage: host.sessionStorage,
    navigator: undefined as unknown as Navigator,
    location: { pathname: '/', search: '', href: 'saizen://app/' },
    saizen: undefined as Window['saizen'],
    scrollY: 0,
    innerHeight: 844,
    addEventListener(type: string, listener: (event: Event) => void) {
      target.addEventListener(type, listener as never)
    },
    removeEventListener(type: string, listener: (event: Event) => void) {
      target.removeEventListener(type, listener as never)
    },
    dispatchEvent(event: Event) {
      return target.dispatchEvent(event as never)
    },
    open(url?: string) {
      if (url) void host.bindings.openURL?.(url)
      return null
    },
    setTimeout,
    clearTimeout,
    matchMedia(query: string) {
      const reduced = host.bindings.reducedMotion?.() ?? false
      return { matches: /prefers-reduced-motion:\s*reduce/.test(query) ? reduced : false }
    },
    scrollTo() {}
  }
  return win as unknown as Window
}

export function installHost(bindings: HostBindings = createMemoryBindings()): void {
  const sessionStore = bindings.sessionStore ?? createMemoryStore()
  const localStorage = createWebStorage(bindings.store)
  const sessionStorage = createWebStorage(sessionStore)
  const windowTarget = new HostEventTarget()
  const host: InstalledHost = { bindings: { ...bindings, sessionStore }, windowTarget, localStorage, sessionStorage }
  installed = host

  const nativeRandom = bindings.core
    ? (bytes: number) => bindings.core!.randomHex(bytes)
    : undefined
  installPolyfills(nativeRandom, { requireNativeRandom: bindings.platform === 'ios' })

  networkOnlineOverride = null

  const navigatorShim: Navigator = {
    get onLine() {
      return networkOnlineOverride ?? bindings.onLine?.() ?? true
    },
    userAgent: bindings.userAgent ?? 'SaizenNitro/1.0',
    share: undefined
  }

  const win = buildWindow(host)
  win.navigator = navigatorShim

  defineGlobal('window', win)
  defineGlobal('self', win)
  defineGlobal('localStorage', localStorage)
  defineGlobal('sessionStorage', sessionStorage)
  defineGlobal('navigator', navigatorShim)

  hapticHandler = bindings.haptic ?? hapticHandler

  appStateUnsub?.()
  appStateUnsub = bindings.subscribeAppState?.((state) => {
    if (state === 'active') {
      win.dispatchEvent(new Event('saizen:foreground'))
    }
  }) ?? null

  networkUnsub?.()
  networkUnsub = bindings.subscribeNetwork?.((online) => {
    setHostOnline(online)
  }) ?? null
}

export function setHostOnline(online: boolean): void {
  if (!installed) return
  const prev = networkOnlineOverride ?? installed.bindings.onLine?.() ?? true
  networkOnlineOverride = online
  if (online !== prev && typeof window !== 'undefined') {
    window.dispatchEvent(new Event(online ? 'online' : 'offline'))
  }
}

export async function installNativeHost(): Promise<void> {
  await import('./native')
  if (!isHostInstalled() || !getCore()) {
    throw new Error('Native host failed to install')
  }
}

export function resetHostForTests(): void {
  appStateUnsub?.()
  appStateUnsub = null
  networkUnsub?.()
  networkUnsub = null
  networkOnlineOverride = null
  hapticHandler = null
  installed = null
}

export function dispatchHostEvent(type: string, event?: Event): void {
  if (typeof window === 'undefined') return
  window.dispatchEvent(event ?? new Event(type))
}

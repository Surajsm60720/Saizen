export type HostStore = {
  getItem(key: string): string | null
  setItem(key: string, value: string): void
  removeItem(key: string): void
  clear(): void
  keys(): string[]
}

export type CoreBinding = {
  invoke(plugin: string, method: string, argsJson: string): Promise<string>
  setEventHandler(handler: (event: string, payloadJson: string) => void): void
  randomHex(bytes: number): string
}

export type HapticKind = 'light' | 'medium' | 'selection' | 'success' | 'warning'

export type HostBindings = {
  store: HostStore
  sessionStore?: HostStore
  core?: CoreBinding | null
  openURL?: (url: string) => Promise<void>
  haptic?: (kind: HapticKind) => void | Promise<void>
  platform?: string
  userAgent?: string
  onLine?: () => boolean
  subscribeNetwork?: (listener: (online: boolean) => void) => () => void
  reducedMotion?: () => boolean
  subscribeAppState?: (listener: (state: 'active' | 'inactive' | 'background') => void) => () => void
}

export type HostEventListener = (event: HostEvent) => void

export class HostEvent {
  readonly type: string
  readonly bubbles: boolean
  readonly cancelable: boolean
  defaultPrevented = false
  target: HostEventTarget | null = null
  currentTarget: HostEventTarget | null = null

  constructor(type: string, init?: { bubbles?: boolean; cancelable?: boolean }) {
    this.type = type
    this.bubbles = Boolean(init?.bubbles)
    this.cancelable = Boolean(init?.cancelable)
  }

  preventDefault(): void {
    if (this.cancelable) this.defaultPrevented = true
  }

  stopPropagation(): void {}
}

export class HostCustomEvent<T = unknown> extends HostEvent {
  readonly detail: T

  constructor(type: string, init?: { detail?: T; bubbles?: boolean; cancelable?: boolean }) {
    super(type, init)
    this.detail = (init?.detail as T) ?? (undefined as T)
  }
}

export class HostEventTarget {
  private readonly listeners = new Map<string, Set<HostEventListener>>()

  addEventListener(type: string, listener: HostEventListener | null): void {
    if (!listener) return
    let set = this.listeners.get(type)
    if (!set) {
      set = new Set()
      this.listeners.set(type, set)
    }
    set.add(listener)
  }

  removeEventListener(type: string, listener: HostEventListener | null): void {
    if (!listener) return
    this.listeners.get(type)?.delete(listener)
  }

  dispatchEvent(event: HostEvent): boolean {
    try {
      event.target = this
      event.currentTarget = this
    } catch {
      /* Bun/DOM Event.target is read-only */
    }
    const set = this.listeners.get(event.type)
    if (set) {
      for (const listener of [...set]) {
        try {
          listener(event)
        } catch (error) {
          console.error(error)
        }
      }
    }
    return !event.defaultPrevented
  }
}

interface Storage {
  readonly length: number
  clear(): void
  getItem(key: string): string | null
  key(index: number): string | null
  removeItem(key: string): void
  setItem(key: string, value: string): void
}

interface Window {
  localStorage: Storage
  sessionStorage: Storage
  navigator: Navigator
  location: { pathname: string; search: string; href: string }
  saizen?: Partial<import('../shared/native').SaizenNative>
  scrollY: number
  innerHeight: number
  addEventListener(type: string, listener: (event: Event) => void): void
  removeEventListener(type: string, listener: (event: Event) => void): void
  dispatchEvent(event: Event): boolean
  open(url?: string, target?: string, features?: string): Window | null
  setTimeout: typeof setTimeout
  clearTimeout: typeof clearTimeout
  matchMedia(query: string): { matches: boolean }
  scrollTo(x: number, y: number): void
}

interface Navigator {
  onLine: boolean
  userAgent: string
  share?: (data: ShareData) => Promise<void>
}

interface ShareData {
  title?: string
  text?: string
  url?: string
}

interface Event {
  readonly type: string
  readonly defaultPrevented: boolean
  preventDefault(): void
}

interface CustomEvent<T = unknown> extends Event {
  readonly detail: T
}

interface Crypto {
  getRandomValues<T extends ArrayBufferView>(array: T): T
  randomUUID(): string
}

interface Headers {
  has(name: string): boolean
  get(name: string): string | null
  forEach(callback: (value: string, key: string) => void): void
}

interface Response {
  readonly ok: boolean
  readonly status: number
  readonly headers: Headers
  text(): Promise<string>
  json(): Promise<unknown>
  arrayBuffer(): Promise<ArrayBuffer>
}

interface Request {
  url: string
}

interface Blob {
  text(): Promise<string>
}

interface AbortSignal {
  readonly aborted: boolean
  readonly reason?: unknown
  addEventListener(type: 'abort', listener: () => void, options?: { once?: boolean }): void
  removeEventListener(type: 'abort', listener: () => void): void
}

interface AbortController {
  readonly signal: AbortSignal
  abort(reason?: unknown): void
}

interface RequestInit {
  method?: string
  headers?: Headers | Record<string, string> | Array<[string, string]>
  body?: string | URLSearchParams | Blob | ArrayBuffer | ArrayBufferView | null
  signal?: AbortSignal | null
  credentials?: string
}

type RequestInfo = string | URL | Request

declare var Event: {
  new (type: string, init?: { bubbles?: boolean; cancelable?: boolean }): Event
}

declare var CustomEvent: {
  new <T = unknown>(type: string, init?: { detail?: T; bubbles?: boolean; cancelable?: boolean }): CustomEvent<T>
}

declare var Headers: {
  new (init?: RequestInit['headers']): Headers
}

declare var AbortController: {
  new (): AbortController
}

declare var AbortSignal: {
  timeout?(milliseconds: number): AbortSignal
  any?(signals: AbortSignal[]): AbortSignal
  abort?(reason?: unknown): AbortSignal
}

declare var window: Window
declare var localStorage: Storage
declare var sessionStorage: Storage
declare var navigator: Navigator
declare var self: Window
declare var crypto: Crypto
declare function btoa(data: string): string
declare function atob(data: string): string
declare function fetch(input: RequestInfo | URL, init?: RequestInit): Promise<Response>
declare function structuredClone<T>(value: T): T

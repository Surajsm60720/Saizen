import { HostCustomEvent, HostEvent, HostEventTarget } from './types'

function hexToBytes(hex: string): Uint8Array {
  const clean = hex.replace(/[^0-9a-f]/gi, '')
  const out = new Uint8Array(Math.floor(clean.length / 2))
  for (let i = 0; i < out.length; i++) {
    out[i] = Number.parseInt(clean.slice(i * 2, i * 2 + 2), 16)
  }
  return out
}

function assignGlobal(name: string, value: unknown): void {
  const g = globalThis as typeof globalThis & Record<string, unknown>
  try {
    g[name] = value
  } catch {
    try {
      Object.defineProperty(globalThis, name, {
        configurable: true,
        enumerable: true,
        writable: true,
        value
      })
    } catch {
      /* getter-only host globals stay as provided */
    }
  }
}

export function installPolyfills(
  randomHex?: (bytes: number) => string,
  opts?: { requireNativeRandom?: boolean }
): void {
  const g = globalThis as typeof globalThis & Record<string, unknown>

  if (typeof g.Event !== 'function') g.Event = HostEvent
  if (typeof g.CustomEvent !== 'function') g.CustomEvent = HostCustomEvent
  if (typeof g.EventTarget !== 'function') g.EventTarget = HostEventTarget

  if (typeof g.btoa !== 'function') {
    g.btoa = (input: string) => {
      const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
      let output = ''
      const bytes = Array.from(String(input), (ch) => ch.charCodeAt(0) & 0xff)
      for (let i = 0; i < bytes.length; i += 3) {
        const a = bytes[i]!
        const b = bytes[i + 1]
        const c = bytes[i + 2]
        const triple = (a << 16) | ((b ?? 0) << 8) | (c ?? 0)
        output += chars[(triple >> 18) & 63]
        output += chars[(triple >> 12) & 63]
        output += b === undefined ? '=' : chars[(triple >> 6) & 63]
        output += c === undefined ? '=' : chars[triple & 63]
      }
      return output
    }
  }

  if (typeof g.atob !== 'function') {
    g.atob = (input: string) => {
      const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
      const clean = String(input).replace(/[^A-Za-z0-9+/=]/g, '')
      let output = ''
      for (let i = 0; i < clean.length; i += 4) {
        const a = chars.indexOf(clean[i]!)
        const b = chars.indexOf(clean[i + 1]!)
        const c = chars.indexOf(clean[i + 2]!)
        const d = chars.indexOf(clean[i + 3]!)
        const triple = (a << 18) | (b << 12) | ((c & 63) << 6) | (d & 63)
        output += String.fromCharCode((triple >> 16) & 255)
        if (clean[i + 2] !== '=') output += String.fromCharCode((triple >> 8) & 255)
        if (clean[i + 3] !== '=') output += String.fromCharCode(triple & 255)
      }
      return output
    }
  }

  if (typeof g.structuredClone !== 'function') {
    g.structuredClone = <T>(value: T): T => JSON.parse(JSON.stringify(value)) as T
  }

  if (typeof AbortSignal !== 'undefined') {
    const signalCtor = AbortSignal as typeof AbortSignal & {
      timeout?: (ms: number) => AbortSignal
      any?: (signals: AbortSignal[]) => AbortSignal
    }
    if (typeof signalCtor.timeout !== 'function') {
      signalCtor.timeout = (milliseconds: number) => {
        const controller = new AbortController()
        setTimeout(() => {
          const error = new Error('The operation timed out.')
          error.name = 'TimeoutError'
          controller.abort(error)
        }, milliseconds)
        return controller.signal
      }
    }
    if (typeof signalCtor.any !== 'function') {
      signalCtor.any = (signals: AbortSignal[]) => {
        const controller = new AbortController()
        const abortFrom = (signal: AbortSignal) => {
          if (!controller.signal.aborted) controller.abort(signal.reason)
        }
        for (const signal of signals) {
          if (signal.aborted) {
            abortFrom(signal)
            break
          }
          signal.addEventListener('abort', () => abortFrom(signal), { once: true })
        }
        return controller.signal
      }
    }
  }

  const cryptoObj = ((g.crypto as Crypto | undefined) ?? {}) as Crypto & {
    getRandomValues?: Crypto['getRandomValues']
    randomUUID?: Crypto['randomUUID']
  }
  if (typeof cryptoObj.getRandomValues !== 'function') {
    cryptoObj.getRandomValues = <T extends ArrayBufferView>(array: T): T => {
      const bytes = array.byteLength
      if (!randomHex) {
        if (opts?.requireNativeRandom) {
          throw new Error('Secure random requires Core.randomHex')
        }
      }
      const hex = randomHex
        ? randomHex(bytes)
        : Array.from({ length: bytes }, (_, i) => ((i * 31 + bytes) % 256).toString(16).padStart(2, '0')).join('')
      const filled = hexToBytes(hex)
      const view = new Uint8Array(array.buffer, array.byteOffset, array.byteLength)
      for (let i = 0; i < view.length; i++) view[i] = filled[i] ?? 0
      return array
    }
  }
  if (typeof cryptoObj.randomUUID !== 'function') {
    cryptoObj.randomUUID = () => {
      const bytes = new Uint8Array(16)
      cryptoObj.getRandomValues!(bytes)
      bytes[6] = (bytes[6]! & 0x0f) | 0x40
      bytes[8] = (bytes[8]! & 0x3f) | 0x80
      const hex = Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('')
      return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`
    }
  }
  assignGlobal('crypto', cryptoObj)
}

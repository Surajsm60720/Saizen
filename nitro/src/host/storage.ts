import type { HostStore } from './types'

export function createMemoryStore(seed?: Map<string, string>): HostStore {
  const data = seed ?? new Map<string, string>()
  return {
    getItem(key) {
      return data.has(key) ? data.get(key)! : null
    },
    setItem(key, value) {
      data.set(String(key), String(value))
    },
    removeItem(key) {
      data.delete(String(key))
    },
    clear() {
      data.clear()
    },
    keys() {
      return [...data.keys()]
    }
  }
}

export function createMmkvStore(mmkv: {
  getString(key: string): string | undefined
  set(key: string, value: string): void
  remove(key: string): boolean
  getAllKeys(): string[]
  clearAll(): void
}): HostStore {
  return {
    getItem(key) {
      const value = mmkv.getString(key)
      return value === undefined ? null : value
    },
    setItem(key, value) {
      mmkv.set(key, String(value))
    },
    removeItem(key) {
      mmkv.remove(key)
    },
    clear() {
      mmkv.clearAll()
    },
    keys() {
      return mmkv.getAllKeys()
    }
  }
}

export function createWebStorage(store: HostStore): Storage {
  const api: Storage = {
    get length() {
      return store.keys().length
    },
    clear() {
      store.clear()
    },
    getItem(key: string) {
      return store.getItem(String(key))
    },
    key(index: number) {
      return store.keys()[index] ?? null
    },
    removeItem(key: string) {
      store.removeItem(String(key))
    },
    setItem(key: string, value: string) {
      store.setItem(String(key), String(value))
    }
  }
  return api
}

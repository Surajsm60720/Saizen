type CacheEntry = { raw: string | null; value: unknown }

const cache = new Map<string, CacheEntry>()

/** Parse a storage JSON blob, reusing the last parse when the raw string is unchanged. */
export function readCachedJson<T>(key: string, raw: string | null, parse: (raw: string | null) => T): T {
  const hit = cache.get(key)
  if (hit && hit.raw === raw) return hit.value as T
  const value = parse(raw)
  cache.set(key, { raw, value })
  return value
}

export function invalidateCachedJson(key?: string) {
  if (key) cache.delete(key)
  else cache.clear()
}

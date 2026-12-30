import { invalidateCachedJson, readCachedJson } from '@/lib/storageJson'

export type CollectionItem = { id: number; title: string; cover?: string | null }
export type Collection = { name: string; items: CollectionItem[] }

export function createCollection(lists: Collection[], input: string) {
  const name = input.trim()
  if (!name || lists.some(list => list.name.toLowerCase() === name.toLowerCase())) return lists
  return [...lists, { name, items: [] }]
}

export function toggleTitle(lists: Collection[], name: string, item: CollectionItem) {
  return lists.map(list => {
    if (list.name !== name) return list
    const items = list.items.some(entry => entry.id === item.id)
      ? list.items.filter(entry => entry.id !== item.id)
      : [...list.items, item]
    return { ...list, items }
  })
}

const key = 'saizen:collections'
type Listener = (lists: Collection[]) => void
const listeners = new Set<Listener>()

function parseCollections(raw: string | null): Collection[] {
  try {
    const lists = JSON.parse(raw ?? '[]')
    if (!Array.isArray(lists)) return []
    return lists.filter(list => typeof list?.name === 'string' && Array.isArray(list.items) &&
      list.items.every((item: CollectionItem) => Number.isInteger(item?.id) && typeof item.title === 'string'))
  } catch {
    return []
  }
}

export function readCollections(): Collection[] {
  try {
    return readCachedJson(key, localStorage.getItem(key), parseCollections)
  } catch {
    return []
  }
}

export function subscribeCollections(listener: Listener): () => void {
  listeners.add(listener)
  return () => {
    listeners.delete(listener)
  }
}

export function saveCollections(lists: Collection[]) {
  localStorage.setItem(key, JSON.stringify(lists))
  invalidateCachedJson(key)
  const saved = readCollections()
  for (const listener of listeners) {
    try {
      listener(saved)
    } catch {
      /* ignore */
    }
  }
}

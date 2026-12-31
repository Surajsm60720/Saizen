import { expect, test } from 'bun:test'
import { fetchViewerAnimeList, peekViewerListCache, upsertViewerListCacheEntry, viewerListAge, type MediaListEntry } from '@/lib/anilist/viewer'
import { mapMalIdsToCanonical } from '@/lib/catalog/idMap'
import { createFakeCore, installTestApp } from '../helpers'

const entry = (id: number, progress = 0) =>
  ({ id, status: 'CURRENT', progress, score: 0, repeat: 0, updatedAt: 1, media: { id, title: {} } }) as MediaListEntry

test('editing one title keeps an out-of-date saved list', async () => {
  await installTestApp(createFakeCore({}))
  const at = Date.now() - 3_600_000
  localStorage.setItem('saizen:anilist-list-cache', JSON.stringify({ at, entries: [entry(1), entry(2), entry(3)] }))
  upsertViewerListCacheEntry(entry(2, 5))
  expect(peekViewerListCache()?.map((e) => [e.media.id, e.progress])).toEqual([[2, 5], [1, 0], [3, 0]])
  expect(viewerListAge()).toBeGreaterThan(3_000_000)
})

test('editing one title before the list has loaded does not pass for a full list', async () => {
  await installTestApp(createFakeCore({}))
  localStorage.removeItem('saizen:anilist-list-cache')
  upsertViewerListCacheEntry(entry(9))
  expect(peekViewerListCache({ allowStale: false })).toBeNull()
})

test('looks up 3000 new titles in 30 requests, then none', async () => {
  await installTestApp(createFakeCore({}))
  const real = globalThis.fetch
  let requests = 0
  globalThis.fetch = (async (_: unknown, init?: RequestInit) => {
    requests += 1
    return Response.json((JSON.parse(String(init?.body)) as Array<{ myanimelist: number }>)
      .map(({ myanimelist }) => ({ myanimelist, anilist: myanimelist + 1_000_000 })))
  }) as typeof fetch
  try {
    const ids = Array.from({ length: 3000 }, (_, i) => 500_000 + i)
    expect((await mapMalIdsToCanonical(ids)).get(500_001)).toBe(1_500_001)
    await mapMalIdsToCanonical(ids)
    expect(requests).toBe(30)
  } finally {
    globalThis.fetch = real
  }
})

test('a refresh that started before an edit keeps the edit', async () => {
  const keys = new Map([['anilist', JSON.stringify({ accessToken: 'a', expiresAt: Date.now() + 9e8 })]])
  await installTestApp(createFakeCore({ 'SaizenAuth.getSecureItem': ({ key }) => ({ value: keys.get(String(key)) ?? null }) }))
  localStorage.setItem('saizen:anilist-viewer-id', '1')
  const real = globalThis.fetch
  let answer = () => {}
  const waiting = new Promise<void>((resolve) => { answer = resolve })
  globalThis.fetch = (async (_: unknown, init?: RequestInit) => {
    if (!String(init?.body).includes('MediaListCollection')) return Response.json({ data: { Page: { media: [] } } })
    await waiting
    return Response.json({ data: { MediaListCollection: { lists: [{ entries: [entry(1), entry(2)] }] } } })
  }) as typeof fetch
  try {
    const background = fetchViewerAnimeList(undefined, { force: true })
    await Bun.sleep(1)
    upsertViewerListCacheEntry(entry(2, 7))
    const forced = fetchViewerAnimeList(undefined, { force: true })
    answer()
    expect((await forced).find((e) => e.media.id === 2)?.progress).toBe(7)
    await background
    expect(peekViewerListCache()?.map((e) => [e.media.id, e.progress])).toEqual([[2, 7], [1, 0]])
  } finally {
    globalThis.fetch = real
  }
})

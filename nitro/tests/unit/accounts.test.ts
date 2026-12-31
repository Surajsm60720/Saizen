import { afterEach, beforeEach, describe, expect, test } from 'bun:test'
import { readAccounts, refreshLists, signInError } from '@/lib/app/accounts'
import { connectAnilist, connectMal, disconnectMal } from '@/lib/auth'
import { malAccessToken, refreshMalAccessToken, saveMalProgress } from '@/lib/auth/mal-sync'
import { getMalToken, isAnilistConnected, resetTokenMemoryForTests } from '@/lib/auth/tokens'
import { fetchViewerAnimeList, fetchWeekSchedule } from '@/lib/catalog/routed'
import { peekViewerListCache } from '@/lib/anilist/viewer'
import { fetchMalAnimeList, peekMalListCache } from '@/lib/catalog/malList'
import { createFakeCore, installTestApp } from '../helpers'

const keychain = new Map<string, string>()
const store = (key: string, value: object) => keychain.set(key, JSON.stringify(value))
const realFetch = globalThis.fetch
let refreshes = 0
let requests: Array<{ url: string; auth: string | null }> = []
let listStatus = 200
const malRow = (id: number, status = 'completed', watched = 1) =>
  ({ node: { id, title: `Title ${id}`, num_episodes: 28 }, list_status: { status, num_episodes_watched: watched } })
let malRows = [malRow(52991, 'watching', 4)]

beforeEach(async () => {
  keychain.clear()
  resetTokenMemoryForTests()
  refreshes = 0
  requests = []
  listStatus = 200
  malRows = [malRow(52991, 'watching', 4)]
  await installTestApp(createFakeCore({
    'SaizenAuth.getSecureItem': ({ key }) => ({ value: keychain.get(String(key)) ?? null }),
    'SaizenAuth.deleteSecureItem': ({ key }) => { keychain.delete(String(key)) },
    'SaizenAuth.refreshMalToken': async ({ refreshToken }) => {
      refreshes += 1
      await Promise.resolve()
      const saved = JSON.parse(keychain.get('mal')!) as { refreshToken: string }
      if (saved.refreshToken !== refreshToken) throw new Error('MAL token exchange failed (400) invalid_grant')
      store('mal', { accessToken: 'new', refreshToken: 'r2', expiresAt: Date.now() + 3_600_000 })
    },
  }))
  localStorage.setItem('saizen:oauth-credentials', JSON.stringify({ malClientId: 'test-client' }))
  globalThis.fetch = (async (input: RequestInfo | URL, init?: RequestInit) => {
    const url = String(input)
    requests.push({ url, auth: new Headers(init?.headers).get('Authorization') })
    if (url.includes('/users/@me/animelist')) {
      return Response.json({ data: malRows }, { status: listStatus })
    }
    if (url.includes('arm.haglund.dev')) {
      const asked = JSON.parse(String(init?.body)) as Array<{ myanimelist: number }>
      return Response.json(asked.map(({ myanimelist }) => (myanimelist === 77 ? null : { myanimelist, anilist: 101596 + myanimelist })))
    }
    return Response.json({}, { status: 404 })
  }) as typeof fetch
})
afterEach(() => { globalThis.fetch = realFetch })

describe('MAL session', () => {
  test('uses the token native code saved after a refresh', async () => {
    store('mal', { accessToken: 'old', refreshToken: 'r1', expiresAt: Date.now() - 1 })
    expect((await getMalToken())?.accessToken).toBe('old')
    expect(await malAccessToken()).toBe('new')
    expect((await getMalToken())?.refreshToken).toBe('r2')
  })
  test('concurrent refreshes share one request and stay signed in', async () => {
    store('mal', { accessToken: 'old', refreshToken: 'r1', expiresAt: Date.now() - 1 })
    expect(await Promise.all([refreshMalAccessToken(), refreshMalAccessToken()])).toEqual(['new', 'new'])
    expect(refreshes).toBe(1)
    expect((await readAccounts()).mal).toBe('signedIn')
  })
})

describe('ended sessions', () => {
  test('signing out during a refresh stays signed out', async () => {
    store('mal', { accessToken: 'old', refreshToken: 'r1', expiresAt: Date.now() - 1 })
    let finish = () => {}
    const core = createFakeCore({
      'SaizenAuth.getSecureItem': ({ key }) => ({ value: keychain.get(String(key)) ?? null }),
      'SaizenAuth.deleteSecureItem': ({ key }) => { keychain.delete(String(key)) },
      'SaizenAuth.refreshMalToken': async () => {
        await new Promise<void>((resolve) => { finish = resolve })
        store('mal', { accessToken: 'new', refreshToken: 'r2', expiresAt: null })
      },
    })
    await installTestApp(core)
    localStorage.setItem('saizen:oauth-credentials', JSON.stringify({ malClientId: 'test-client' }))
    const refresh = refreshMalAccessToken()
    while (!core.calls.some((call) => call.method === 'refreshMalToken')) await new Promise((r) => setTimeout(r, 1))
    await disconnectMal()
    finish()
    expect(await refresh).toBeNull()
    expect(keychain.has('mal')).toBe(false)
    expect((await readAccounts()).mal).toBe('signedOut')
  })
  test('an ended MAL session is reported and keeps the episode waiting', async () => {
    store('mal', { accessToken: 'old', refreshToken: 'revoked', expiresAt: Date.now() - 1 })
    keychain.set('mal', keychain.get('mal')!)
    const core = createFakeCore({
      'SaizenAuth.getSecureItem': ({ key }) => ({ value: keychain.get(String(key)) ?? null }),
      'SaizenAuth.deleteSecureItem': ({ key }) => { keychain.delete(String(key)) },
      'SaizenAuth.refreshMalToken': () => { throw new Error('MAL token exchange failed (400) invalid_grant') },
    })
    await installTestApp(core)
    localStorage.setItem('saizen:oauth-credentials', JSON.stringify({ malClientId: 'test-client' }))
    await expect(saveMalProgress({ idMal: 1, episode: 2 })).rejects.toThrow('unauthorized')
    resetTokenMemoryForTests()
    store('mal', { accessToken: 'old', refreshToken: 'revoked', expiresAt: Date.now() - 1 })
    expect(await refreshLists()).toEqual([{ provider: 'mal', signedOut: true }])
  })
  test('an expired AniList session does not count as connected', async () => {
    store('anilist', { accessToken: 'a', expiresAt: Date.now() - 1 })
    expect(await isAnilistConnected()).toBe(false)
  })
})

describe('lists', () => {
  test('a MAL-only account loads its own list', async () => {
    store('mal', { accessToken: 'token', refreshToken: 'r1', expiresAt: null })
    const list = await fetchViewerAnimeList(['CURRENT'])
    expect(list.map((entry) => [entry.media.id, entry.progress])).toEqual([[154587, 4]])
    expect(requests.some((request) => request.url.includes('graphql.anilist.co'))).toBe(false)
  })
  test('a MAL-only account gets its own week, without titles that only share an id', async () => {
    store('mal', { accessToken: 'token', refreshToken: 'r1', expiresAt: null })
    // 77 has no AniList match, so it keeps its MAL id. AniList uses that id for something else.
    malRows = [malRow(52991, 'watching', 4), malRow(77, 'watching'), malRow(9, 'completed')]
    const original = globalThis.fetch
    let asked: number[] = []
    globalThis.fetch = (async (input: RequestInfo | URL, init?: RequestInit) => {
      const url = input instanceof Request ? input.url : String(input)
      if (!url.includes('graphql.anilist.co')) return original(input, init)
      const body = JSON.parse(String(init?.body))
      asked = body.variables.mediaIds
      const slot = (id: number, idMal: number) => ({ id, episode: 5, airingAt: Date.now() / 1000, media: { id, idMal, title: { romaji: 'x' } } })
      return Response.json({ data: { Page: { pageInfo: { hasNextPage: false }, airingSchedules: [slot(154587, 52991), slot(77, 12345)] } } })
    }) as typeof fetch
    const week = await fetchWeekSchedule({ mode: 'watching', force: true })
    expect(asked.toSorted((a, b) => a - b)).toEqual([77, 154587])
    expect(week.items.map((item) => item.media.id)).toEqual([154587])
  })
  test('a failed refresh is reported and keeps the saved list', async () => {
    store('mal', { accessToken: 'token', refreshToken: 'r1', expiresAt: null })
    expect(await refreshLists()).toEqual([])
    listStatus = 500
    expect(await refreshLists()).toEqual([{ provider: 'mal', signedOut: false }])
    expect(peekMalListCache()).toHaveLength(1)
    await disconnectMal()
    expect(peekMalListCache()).toBeNull()
    expect((await readAccounts()).mal).toBe('signedOut')
  })
})

describe('long lists', () => {
  test('MAL titles are matched a hundred at a time, and only once', async () => {
    store('mal', { accessToken: 'token', refreshToken: 'r1', expiresAt: null })
    malRows = Array.from({ length: 250 }, (_, i) => malRow(i + 1))
    const lookups = () => requests.filter((request) => request.url.includes('arm.haglund.dev')).length
    const list = await fetchMalAnimeList({ force: true })
    expect(list).toHaveLength(250)
    expect(list[0]!.media.id).toBe(101597)
    expect(list[76]!.media.id).toBe(77) // no AniList match keeps its own id
    expect(lookups()).toBe(3)
    await fetchMalAnimeList({ force: true })
    expect(lookups()).toBe(3)
  })
  test('AniList lists load without relations, share one request and keep every status saved', async () => {
    store('anilist', { accessToken: 'token', expiresAt: null })
    const bodies: string[] = []
    const relations = { edges: [{ relationType: 'SEQUEL', node: { id: 9 } }] }
    globalThis.fetch = (async (_: RequestInfo | URL, init?: RequestInit) => {
      const body = String(init?.body)
      bodies.push(body)
      const media = (id: number) => ({ id, title: { romaji: `Title ${id}` } })
      return Response.json({ data: body.includes('MediaListCollection')
        ? { MediaListCollection: { lists: [{ entries: [
            { id: 1, status: 'CURRENT', progress: 2, updatedAt: 5, media: media(1) },
            { id: 2, status: 'COMPLETED', progress: 9, updatedAt: 6, media: media(2) }] }] } }
        : body.includes('id_in') ? { Page: { media: [{ id: 1, relations }] } } : { Viewer: { id: 7, name: 'a' } } })
    }) as typeof fetch
    const [watching, all] = await Promise.all([fetchViewerAnimeList(['CURRENT']), fetchViewerAnimeList()])
    expect(watching.map((entry) => entry.media.id)).toEqual([1])
    expect(all).toHaveLength(2)
    const lists = bodies.filter((body) => body.includes('MediaListCollection'))
    expect(lists).toHaveLength(1)
    expect(lists[0]).not.toContain('relationType')
    await new Promise((resolve) => setTimeout(resolve, 5))
    const saved = peekViewerListCache()!
    expect(saved).toHaveLength(2)
    expect(saved[0]!.media.relations?.edges).toHaveLength(1)
  })
})

describe('sign-in', () => {
  test('expired AniList sessions are not shown as signed in', async () => {
    store('anilist', { accessToken: 'a', expiresAt: 100 })
    store('mal', { accessToken: 'm', refreshToken: 'r', expiresAt: 100 })
    expect(await readAccounts(200)).toEqual({ anilist: 'expired', mal: 'signedIn' })
  })
  test('a mismatched state is rejected before any token exchange', async () => {
    const core = createFakeCore({ 'SaizenAuth.authMAL': () => ({ code: 'c', state: 'other' }) })
    await installTestApp(core)
    await expect(connectMal()).rejects.toThrow('state mismatch')
    expect(core.calls.some((call) => call.method === 'exchangeMalToken')).toBe(false)
  })
  test('AniList is asked for a token with the two documented parameters only', async () => {
    const core = createFakeCore({ 'SaizenAuth.authAnilist': () => ({ ok: true }) })
    await installTestApp(core)
    await connectAnilist().catch(() => {})
    const url = new URL(String(core.calls.find((call) => call.method === 'authAnilist')?.args?.url))
    expect(url.origin + url.pathname).toBe('https://anilist.co/api/v2/oauth/authorize')
    expect([...url.searchParams.keys()].sort()).toEqual(['client_id', 'response_type'])
    expect(url.searchParams.get('response_type')).toBe('token')
  })
  test('messages never show setup details, and cancelling is silent', () => {
    expect(signInError('mal', new Error('Sign-in was cancelled'))).toBeNull()
    expect(signInError('mal', new Error('MAL token exchange failed (503) Service Unavailable'))).toContain('isn’t responding')
    for (const raw of ['MAL invalid_client — at myanimelist.net/apiconfig the app needs a secret', 'MAL Client ID missing. Set NITRO_PUBLIC_MAL_CLIENT_ID',
      'MAL OAuth state mismatch', 'MAL token exchange failed (400) {"error":"unsupported_grant_type"}']) {
      expect(signInError('mal', new Error(raw))).not.toMatch(/secret|client|oauth|grant|token|NITRO/i)
    }
    expect(signInError('anilist', new Error('The Internet connection appears to be offline.'))).toContain('connection')
  })
})

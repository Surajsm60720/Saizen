import { afterEach, beforeEach, describe, expect, test } from 'bun:test'
import { readAccounts, refreshLists, signInError } from '@/lib/app/accounts'
import { connectMal, disconnectMal } from '@/lib/auth'
import { malAccessToken, refreshMalAccessToken } from '@/lib/auth/mal-sync'
import { getMalToken, resetTokenMemoryForTests } from '@/lib/auth/tokens'
import { fetchViewerAnimeList } from '@/lib/catalog/routed'
import { peekMalListCache } from '@/lib/catalog/malList'
import { createFakeCore, installTestApp } from '../helpers'

const keychain = new Map<string, string>()
const store = (key: string, value: object) => keychain.set(key, JSON.stringify(value))
const realFetch = globalThis.fetch
let refreshes = 0
let requests: Array<{ url: string; auth: string | null }> = []
let listStatus = 200

beforeEach(async () => {
  keychain.clear()
  resetTokenMemoryForTests()
  refreshes = 0
  requests = []
  listStatus = 200
  process.env.NITRO_PUBLIC_MAL_CLIENT_ID ??= 'test-client'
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
      return Response.json({ data: [{ node: { id: 52991, title: 'Frieren', num_episodes: 28 },
        list_status: { status: 'watching', num_episodes_watched: 4 } }] }, { status: listStatus })
    }
    if (url.includes('arm.haglund.dev')) return Response.json({ anilist: 154587, myanimelist: 52991 })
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

describe('lists', () => {
  test('a MAL-only account loads its own list', async () => {
    store('mal', { accessToken: 'token', refreshToken: 'r1', expiresAt: null })
    const list = await fetchViewerAnimeList(['CURRENT'])
    expect(list.map((entry) => [entry.media.id, entry.progress])).toEqual([[154587, 4]])
    expect(requests.some((request) => request.url.includes('graphql.anilist.co'))).toBe(false)
  })
  test('a failed refresh is reported and keeps the saved list', async () => {
    store('mal', { accessToken: 'token', refreshToken: 'r1', expiresAt: null })
    expect(await refreshLists()).toEqual([])
    listStatus = 500
    expect(await refreshLists()).toEqual(['mal'])
    expect(peekMalListCache()).toHaveLength(1)
    await disconnectMal()
    expect(peekMalListCache()).toBeNull()
    expect((await readAccounts()).mal).toBe('signedOut')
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
    localStorage.setItem('saizen:oauth-credentials', JSON.stringify({ malClientId: 'test-client' }))
    await expect(connectMal()).rejects.toThrow()
    expect(core.calls.some((call) => call.method === 'exchangeMalToken')).toBe(false)
  })
  test('messages never show setup details, and cancelling is silent', () => {
    expect(signInError('mal', new Error('Sign-in was cancelled'))).toBeNull()
    for (const raw of ['MAL invalid_client — at myanimelist.net/apiconfig the app needs a secret', 'MAL Client ID missing. Set NITRO_PUBLIC_MAL_CLIENT_ID',
      'AniList OAuth state mismatch', 'MAL token exchange failed (400) {"error":"unsupported_grant_type"}']) {
      expect(signInError('mal', new Error(raw))).not.toMatch(/secret|client|oauth|grant|token|NITRO/i)
    }
    expect(signInError('anilist', new Error('The Internet connection appears to be offline.'))).toContain('connection')
  })
})

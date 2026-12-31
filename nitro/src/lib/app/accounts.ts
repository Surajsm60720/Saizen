import { fetchViewer, fetchViewerAnimeList } from '@/lib/anilist'
import {
  connectAnilist, connectMal, disconnectAnilist, disconnectMal, getAnilistToken, getMalToken, getOAuthCredentials,
} from '@/lib/auth'
import { fetchMalAnimeList } from '@/lib/catalog/malList'
import { refreshHomePersonalization } from '@/lib/home/personalize'
import { flushPendingListSync } from '@/lib/watch/progress'

export type Provider = 'anilist' | 'mal'
export type AccountState = 'signedOut' | 'signedIn' | 'expired'

export const PROVIDER_NAMES: Record<Provider, string> = { anilist: 'AniList', mal: 'MyAnimeList' }

export async function readAccounts(now = Date.now()): Promise<Record<Provider, AccountState>> {
  const [anilist, mal] = await Promise.all([getAnilistToken(), getMalToken()])
  const past = (at?: number | null) => Boolean(at && at <= now)
  return {
    // AniList has no refresh token, so an expired session needs a new sign-in.
    anilist: !anilist?.accessToken ? 'signedOut' : past(anilist.expiresAt) ? 'expired' : 'signedIn',
    mal: !mal?.accessToken ? 'signedOut' : past(mal.expiresAt) && !mal.refreshToken ? 'expired' : 'signedIn',
  }
}

export function canSignIn(provider: Provider): boolean {
  const ids = getOAuthCredentials()
  return Boolean(provider === 'anilist' ? ids.anilistClientId : ids.malClientId)
}

/** Words for a failed sign-in. Null means the person closed the browser themselves. */
export function signInError(provider: Provider, error: unknown): string | null {
  const text = error instanceof Error ? error.message : String(error)
  if (/cancell?ed|access_denied/i.test(text)) return null
  if (/\(5\d\d\)/.test(text)) return `${PROVIDER_NAMES[provider]} isn’t responding. Try again later.`
  if (/client id|invalid_client|(?:auth|exchange) unavailable|requires the ios app/i.test(text)) {
    return `${PROVIDER_NAMES[provider]} sign-in isn’t available in this version.`
  }
  if (/network|internet|offline|timed out|connection|could not connect/i.test(text)) {
    return 'Check your connection and try again.'
  }
  if (/keychain|save your|persist/i.test(text)) return 'Your sign-in couldn’t be saved on this iPhone. Try again.'
  return `${PROVIDER_NAMES[provider]} didn’t finish signing you in. Try again.`
}

export const signIn = (provider: Provider) => (provider === 'anilist' ? connectAnilist() : connectMal())
export const signOut = (provider: Provider) => (provider === 'anilist' ? disconnectAnilist() : disconnectMal())

export type RefreshFailure = { provider: Provider; signedOut: boolean }

/** Reads each connected list again. Reports the lists that failed and leaves the others updated. */
export async function refreshLists(): Promise<RefreshFailure[]> {
  const accounts = await readAccounts()
  const failed: Provider[] = []
  const attempt = async (provider: Provider, load: () => Promise<unknown>) => {
    if (accounts[provider] === 'signedOut') return
    try {
      await load()
    } catch {
      failed.push(provider)
    }
  }
  await Promise.all([
    attempt('anilist', async () => {
      // The list loader falls back to a saved copy, so check the session as well.
      const [viewer] = await Promise.all([fetchViewer(), fetchViewerAnimeList(undefined, { force: true })])
      if (!viewer) throw new Error('AniList session missing')
    }),
    attempt('mal', () => fetchMalAnimeList({ force: true })),
  ])
  // The lists are up to date here. Home's extras and waiting progress follow on their own.
  void refreshHomePersonalization({ force: false }).catch(() => {})
  void flushPendingListSync()
  const after = await readAccounts()
  return failed.map((provider) => ({ provider, signedOut: after[provider] !== 'signedIn' }))
}

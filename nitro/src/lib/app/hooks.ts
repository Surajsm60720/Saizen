import { useEffect, useState, useSyncExternalStore } from 'react'
import { isIncognitoMode, subscribeIncognitoMode } from '@/lib/privacy/incognito'
import { isAdultModeOn, subscribeAdultMode } from '@/lib/privacy/adult'
import {
  isAnilistConnected,
  isMalConnected,
  subscribeAuthChanged
} from '@/lib/auth/tokens'
import {
  invalidateContinueWatchingSnapshot,
  listContinueWatching,
  subscribeContinueWatching,
  type ContinueEntry
} from '@/lib/watch/continue'
import {
  getWatchSettings,
  subscribeWatchSettings,
  type WatchSettings
} from '@/lib/watch/settings'
import {
  getDownloadSettings,
  subscribeDownloadSettings,
  type DownloadUiSettings
} from '@/lib/downloads/settings'
import {
  readCollections,
  subscribeCollections,
  type Collection
} from '@/lib/watch/collections'
import {
  getAppearance,
  subscribeAppearance,
  type AppearanceState
} from '@/lib/theme/appearance'
import { getPlaybackController, type PlaybackSnapshot } from './playbackController'

const EMPTY_CONTINUE: ContinueEntry[] = []
const EMPTY_COLLECTIONS: Collection[] = []

export function getContinueWatchingSnapshot(): ContinueEntry[] {
  return listContinueWatching()
}

export function getAppearanceSnapshot(): AppearanceState {
  return getAppearance()
}

export function getWatchSettingsSnapshot(): WatchSettings {
  return getWatchSettings()
}

export function getDownloadSettingsSnapshot(): DownloadUiSettings {
  return getDownloadSettings()
}

export function getCollectionsSnapshot(): Collection[] {
  return readCollections()
}

function subscribeContinueWatchingStore(listener: () => void): () => void {
  const refresh = () => {
    invalidateContinueWatchingSnapshot()
    listener()
  }
  const unsubContinue = subscribeContinueWatching(refresh)
  const unsubIncognito = subscribeIncognitoMode(refresh)
  const unsubSettings = subscribeWatchSettings(refresh)
  return () => {
    unsubContinue()
    unsubIncognito()
    unsubSettings()
  }
}

export function useIncognitoMode(): boolean {
  return useSyncExternalStore(subscribeIncognitoMode, isIncognitoMode, () => false)
}

export function useAdultMode(): boolean {
  return useSyncExternalStore(subscribeAdultMode, isAdultModeOn, () => false)
}

export function useAuthStatus(): { anilist: boolean; mal: boolean; ready: boolean } {
  const [state, setState] = useState({ anilist: false, mal: false, ready: false })
  useEffect(() => {
    let cancelled = false
    const refresh = () => {
      void Promise.all([isAnilistConnected(), isMalConnected()]).then(([anilist, mal]) => {
        if (!cancelled) setState({ anilist, mal, ready: true })
      })
    }
    refresh()
    const unsub = subscribeAuthChanged(refresh)
    return () => {
      cancelled = true
      unsub()
    }
  }, [])
  return state
}

export function useContinueWatching(): ContinueEntry[] {
  return useSyncExternalStore(
    subscribeContinueWatchingStore,
    getContinueWatchingSnapshot,
    () => EMPTY_CONTINUE
  )
}

export function useWatchSettings(): WatchSettings {
  return useSyncExternalStore(subscribeWatchSettings, getWatchSettingsSnapshot, getWatchSettingsSnapshot)
}

export function useDownloadSettings(): DownloadUiSettings {
  return useSyncExternalStore(
    subscribeDownloadSettings,
    getDownloadSettingsSnapshot,
    getDownloadSettingsSnapshot
  )
}

export function useCollections(): Collection[] {
  return useSyncExternalStore(subscribeCollections, getCollectionsSnapshot, () => EMPTY_COLLECTIONS)
}

export function useAppearance(): AppearanceState {
  return useSyncExternalStore(subscribeAppearance, getAppearanceSnapshot, getAppearanceSnapshot)
}

export function usePlayback(): PlaybackSnapshot {
  const controller = getPlaybackController()
  return useSyncExternalStore(controller.subscribe, controller.getSnapshot, controller.getSnapshot)
}

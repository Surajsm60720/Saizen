import { recordSharedProgress, type SharedPoint } from './deviceSync'
import { getWatchSettings } from './settings'
import { recordProbedDuration } from './episodeMeta'
import {
  getIncognitoSessionProgressKey,
  isIncognitoMode
} from '@/lib/privacy/incognito'

const KEY = 'saizen:watch-progress'

export interface WatchProgress {
  anilistId: number
  idMal?: number | null
  episode: number
  positionSec: number
  durationSec: number
  completed: boolean
  /** Last episode number successfully synced to AniList/MAL (Phase 3). */
  syncedEpisode?: number
  totalEpisodes?: number | null
  updatedAt: number
}

function storageKey(anilistId: number, episode: number) {
  return `${anilistId}:${episode}`
}

function activeKey(): string {
  return isIncognitoMode() ? getIncognitoSessionProgressKey() : KEY
}

function readMap(): Record<string, WatchProgress> {
  if (typeof window === 'undefined') return {}
  try {
    const store = isIncognitoMode() ? sessionStorage : localStorage
    const raw = store.getItem(activeKey())
    if (!raw) return {}
    const parsed = JSON.parse(raw) as Record<string, WatchProgress>
    return parsed && typeof parsed === 'object' ? parsed : {}
  } catch {
    return {}
  }
}

function writeMap(map: Record<string, WatchProgress>) {
  if (typeof window === 'undefined') return
  try {
    const entries = Object.entries(map)
      .sort((a, b) => b[1].updatedAt - a[1].updatedAt)
      .slice(0, 400)
    const payload = JSON.stringify(Object.fromEntries(entries))
    if (isIncognitoMode()) {
      sessionStorage.setItem(getIncognitoSessionProgressKey(), payload)
    } else {
      localStorage.setItem(KEY, payload)
    }
  } catch {
    /* quota / private mode */
  }
}

export function existingProgress(): WatchProgress[] {
  return isIncognitoMode() ? [] : Object.values(readMap())
}

export function getWatchProgress(
  anilistId: number,
  episode: number
): WatchProgress | null {
  return readMap()[storageKey(anilistId, episode)] ?? null
}

export type ProgressUpdateResult = {
  progress: WatchProgress
  /** True when this update newly crossed the mark-watched threshold. */
  justCompleted: boolean
}

export function markProgressSynced(anilistId: number, episode: number) {
  const key = storageKey(anilistId, episode)
  const map = readMap()
  const prev = map[key]
  if (!prev) return
  map[key] = { ...prev, syncedEpisode: episode, updatedAt: Date.now() }
  writeMap(map)
}

/**
 * Persist playback position. When position/duration crosses the user threshold,
 * marks the episode completed and triggers AniList/MAL sync if connected.
 */
export function updateWatchProgress(opts: {
  anilistId: number
  idMal?: number | null
  episode: number
  positionSec: number
  durationSec: number
  totalEpisodes?: number | null
  manual?: boolean
  privateContent?: boolean
}): ProgressUpdateResult | null {
  const { anilistId, episode, positionSec, durationSec } = opts
  if (!anilistId || !episode) return null
  if (!Number.isFinite(positionSec) || !Number.isFinite(durationSec)) return null
  if (!opts.manual && durationSec < 30) return null

  if (!opts.manual && !isIncognitoMode()) recordProbedDuration(anilistId, episode, durationSec)

  const settings = getWatchSettings()
  const pct = durationSec > 0 ? (positionSec / durationSec) * 100 : 0
  const shouldComplete = opts.manual || pct >= settings.markWatchedAtPercent

  const key = storageKey(anilistId, episode)
  const map = readMap()
  const prev = map[key]
  const wasCompleted = Boolean(prev?.completed)
  const justCompleted = shouldComplete && !wasCompleted

  const progress: WatchProgress = {
    anilistId,
    idMal: opts.idMal ?? prev?.idMal ?? null,
    episode,
    positionSec: Math.max(0, positionSec),
    durationSec,
    completed: wasCompleted || shouldComplete,
    syncedEpisode: prev?.syncedEpisode,
    totalEpisodes: opts.totalEpisodes ?? prev?.totalEpisodes,
    updatedAt: Date.now()
  }
  map[key] = progress
  writeMap(map)
  if (!opts.privateContent) recordSharedProgress(progress)

  if (justCompleted) {
    void import('@/lib/watch/continue')
      .then(({ advanceContinueWatching }) => {
        advanceContinueWatching(anilistId, episode, opts.totalEpisodes)
      })
      .catch(() => {})
  }

  // Incognito: never push completions to AniList/MAL or mark pending sync.
  if (justCompleted && !isIncognitoMode() && navigator.onLine) {
    void import('@/lib/auth/sync')
      .then(({ syncListProgress }) =>
        syncListProgress({
          anilistId,
          idMal: progress.idMal,
          episode,
          totalEpisodes: opts.totalEpisodes
        })
      )
      .catch(() => {})
  }

  return { progress, justCompleted }
}

/** Pending local completions not yet synced (Phase 3 consumer). */
export function listPendingSync(): WatchProgress[] {
  if (isIncognitoMode()) return []
  return Object.values(readMap()).filter(
    (p) => p.completed && (p.syncedEpisode == null || p.syncedEpisode < p.episode)
  )
}

/** Push any locally completed episodes that never reached AniList/MAL (e.g. watched while signed out). */
export async function flushPendingListSync(): Promise<void> {
  if (isIncognitoMode()) return
  if (typeof navigator !== 'undefined' && !navigator.onLine) return
  const pending = listPendingSync()
  if (!pending.length) return
  const { syncListProgress } = await import('@/lib/auth/sync')
  for (const p of pending) {
    try {
      await syncListProgress({
        anilistId: p.anilistId,
        idMal: p.idMal,
        episode: p.episode,
        totalEpisodes: p.totalEpisodes
      })
    } catch {
      /* keep pending for next attempt */
    }
  }
}

/** Episodes marked completed locally for a title. */
export function listWatchedEpisodes(anilistId: number): Set<number> {
  const out = new Set<number>()
  if (!anilistId) return out
  for (const p of Object.values(readMap())) {
    if (p.anilistId === anilistId && p.completed) out.add(p.episode)
  }
  return out
}

/** True if episode is completed locally or covered by AniList/MAL list progress. */
export function isEpisodeWatched(
  anilistId: number,
  episode: number,
  listProgress?: number | null
): boolean {
  if (listProgress != null && episode > 0 && episode <= listProgress) return true
  return Boolean(getWatchProgress(anilistId, episode)?.completed)
}

export function markEpisodeWatched(anilistId: number, episode: number, totalEpisodes?: number | null) {
  const duration = getWatchProgress(anilistId, episode)?.durationSec ?? 0
  return updateWatchProgress({
    anilistId, episode, totalEpisodes, positionSec: duration, durationSec: duration, manual: true
  })
}

/** Imported progress only updates local state. The originating device owns tracker writes. */
export function applySharedProgress(points: SharedPoint[]) {
  if (isIncognitoMode()) return
  const map = readMap()
  for (const point of points) {
    const key = storageKey(point.anilistId, point.episode)
    if ((map[key]?.updatedAt ?? 0) >= point.updatedAt) continue
    if (point.deleted) {
      if (!map[key]?.completed) delete map[key]
    } else {
      map[key] = { ...point, syncedEpisode: point.completed ? point.episode : undefined }
    }
  }
  writeMap(map)
}

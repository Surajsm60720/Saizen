import type { AnimeMedia } from '@/lib/anilist'
import { displayTitle } from '@/lib/anilist'

import { recordRemoval, type SharedPoint } from './deviceSync'
import { sequelChoices } from './upNext'
import { getWatchSettings, subscribeWatchSettings } from './settings'
import {
  getIncognitoSessionContinueKey,
  isIncognitoMode,
  subscribeIncognitoMode
} from '@/lib/privacy/incognito'
import {
  advanceContinueAfterCompletion,
  reconcileContinueWatching
} from './continueReconcile'

const KEY = 'saizen:continue'

export interface ContinueEntry {
  anilistId: number
  title: string
  cover?: string | null
  episode: number
  updatedAt: number
  totalEpisodes?: number | null
  sequels?: ReturnType<typeof sequelChoices>
}

type ContinueListener = (entries: ContinueEntry[]) => void
const listeners = new Set<ContinueListener>()

function read(): ContinueEntry[] {
  if (typeof window === 'undefined') return []
  try {
    if (isIncognitoMode()) {
      const raw = sessionStorage.getItem(getIncognitoSessionContinueKey())
      if (!raw) return []
      const parsed = JSON.parse(raw) as ContinueEntry[]
      return Array.isArray(parsed) ? parsed : []
    }
    const raw = localStorage.getItem(KEY)
    if (!raw) return []
    const parsed = JSON.parse(raw) as ContinueEntry[]
    return Array.isArray(parsed) ? parsed : []
  } catch {
    return []
  }
}

let continueSnapshot: ContinueEntry[] | null = null

function invalidateContinueSnapshot() {
  continueSnapshot = null
}

function write(entries: ContinueEntry[]) {
  if (typeof window === 'undefined') return
  const next = entries.slice(0, 24)
  invalidateContinueSnapshot()
  try {
    if (isIncognitoMode()) {
      sessionStorage.setItem(getIncognitoSessionContinueKey(), JSON.stringify(next))
    } else {
      localStorage.setItem(KEY, JSON.stringify(next))
    }
  } catch {
    /* quota / private mode */
  }
  for (const listener of listeners) {
    try {
      listener(next)
    } catch {
      /* ignore */
    }
  }
}

/** Live updates when continue rail changes (delete / playback). */
export function subscribeContinueWatching(listener: ContinueListener): () => void {
  listeners.add(listener)
  return () => {
    listeners.delete(listener)
  }
}

function computeContinueWatching(): ContinueEntry[] {
  if (isIncognitoMode()) {
    return read().sort((a, b) => b.updatedAt - a.updatedAt)
  }
  if (!getWatchSettings().continueWatchingEnabled) return []
  return read().sort((a, b) => b.updatedAt - a.updatedAt)
}

function sameContinue(a: ContinueEntry[], b: ContinueEntry[]) {
  if (a === b) return true
  if (a.length !== b.length) return false
  return a.every((row, i) => row.anilistId === b[i]?.anilistId && row.episode === b[i]?.episode && row.updatedAt === b[i]?.updatedAt)
}

export function listContinueWatching(): ContinueEntry[] {
  const next = computeContinueWatching()
  if (continueSnapshot && sameContinue(continueSnapshot, next)) return continueSnapshot
  continueSnapshot = next
  return continueSnapshot
}

export function invalidateContinueWatchingSnapshot() {
  invalidateContinueSnapshot()
}

/** Merge AniList CURRENT entries with local continue rail (newer wins per title). */
export function mergeContinueWatching(
  remote: ContinueEntry[],
  opts?: { dropIds?: Iterable<number> }
): ContinueEntry[] {
  if (isIncognitoMode()) return listContinueWatching()
  if (!getWatchSettings().continueWatchingEnabled) return []
  const hidden = hiddenTitles()
  const merged = reconcileContinueWatching(read(), remote.filter(item => !hidden.has(item.anilistId)), opts?.dropIds ?? [])
  write(merged)
  return merged
}

/** After an episode is marked watched, bump the rail to the next episode or drop the title. */
export function advanceContinueWatching(
  anilistId: number,
  completedEpisode: number,
  totalEpisodes?: number | null
) {
  if (!anilistId || !completedEpisode) return
  const local = read()
  const current = local.find((e) => e.anilistId === anilistId)
  if (current && current.episode > completedEpisode) return
  const next = advanceContinueAfterCompletion(
    current,
    completedEpisode,
    totalEpisodes
  )
  if (next === 'remove') {
    if (current?.sequels?.length && !isIncognitoMode()) {
      try {
        localStorage.setItem('saizen:franchise', JSON.stringify(current))
      } catch { /* storage unavailable */ }
    }
    write(local.filter((e) => e.anilistId !== anilistId))
    return
  }
  if (!next) return
  write([next as ContinueEntry, ...local.filter((e) => e.anilistId !== anilistId)])
}

/**
 * Replace the continue rail with remote CURRENT entries only (drops local-only
 * titles that were deleted from the list).
 */
export function replaceContinueWatching(remote: ContinueEntry[]): ContinueEntry[] {
  if (!getWatchSettings().continueWatchingEnabled) {
    write([])
    return []
  }
  const sorted = [...remote].sort((a, b) => b.updatedAt - a.updatedAt).slice(0, 24)
  write(sorted)
  return sorted
}

export function recordContinueWatching(
  media: Pick<AnimeMedia, 'id' | 'title' | 'coverImage' | 'episodes' | 'relations'>,
  episode: number
) {
  // Incognito writes only to the ephemeral session rail (never main Home).
  if (!isIncognitoMode() && !getWatchSettings().continueWatchingEnabled) return
  if (!isIncognitoMode()) {
    const hidden = hiddenTitles()
    if (hidden.delete(media.id)) {
      try {
        localStorage.setItem('saizen:hidden-continue', JSON.stringify([...hidden]))
      } catch { /* storage unavailable */ }
    }
  }
  const next: ContinueEntry = {
    anilistId: media.id,
    title: displayTitle(media as AnimeMedia),
    cover: media.coverImage?.large ?? media.coverImage?.medium,
    episode,
    totalEpisodes: media.episodes,
    sequels: sequelChoices(media.relations?.edges ?? []),
    updatedAt: Date.now()
  }
  const rest = read().filter((e) => e.anilistId !== media.id)
  write([next, ...rest])
}

/** Drop a title from the local continue-watching rail (e.g. after list delete). */
export function removeContinueWatching(anilistId: number) {
  if (!anilistId) return
  recordRemoval(anilistId)
  write(read().filter((e) => e.anilistId !== anilistId))
}

export function latestFranchise(): ContinueEntry | null {
  if (isIncognitoMode() || !getWatchSettings().continueWatchingEnabled) return null
  try {
    const entry: ContinueEntry | null = JSON.parse(localStorage.getItem('saizen:franchise') ?? 'null')
    if (!entry || !Array.isArray(entry.sequels)) return null
    const started = new Set(read().map(item => item.anilistId))
    const sequels = entry.sequels.filter(item => !started.has(item.id) && !hiddenTitles().has(item.id))
    return sequels.length ? { ...entry, sequels } : null
  } catch {
    return null
  }
}

export function hideFromHome(id: number) {
  if (!isIncognitoMode()) {
    try {
      const ids = hiddenTitles()
      ids.add(id)
      localStorage.setItem('saizen:hidden-continue', JSON.stringify([...ids]))
    } catch { /* storage unavailable */ }
  }
  removeContinueWatching(id)
}

function hiddenTitles(): Set<number> {
  try {
    return new Set(JSON.parse(localStorage.getItem('saizen:hidden-continue') ?? '[]'))
  } catch {
    return new Set()
  }
}

export function applySharedContinue(points: SharedPoint[]) {
  if (isIncognitoMode() || !getWatchSettings().continueWatchingEnabled) return
  const entries = new Map(read().map(row => [row.anilistId, row]))
  for (const point of points) {
    const previous = entries.get(point.anilistId)
    if (previous && previous.updatedAt > point.updatedAt) continue
    if (point.deleted || (point.completed && point.totalEpisodes && point.episode >= point.totalEpisodes)) {
      entries.delete(point.anilistId)
    } else {
      entries.set(point.anilistId, {
        ...previous, anilistId: point.anilistId, title: point.title ?? previous?.title ?? 'Anime',
        cover: point.cover ?? previous?.cover, episode: point.episode + Number(point.completed),
        totalEpisodes: point.totalEpisodes, updatedAt: point.updatedAt
      })
    }
  }
  write([...entries.values()].sort((a, b) => b.updatedAt - a.updatedAt))
}

subscribeIncognitoMode(() => {
  invalidateContinueSnapshot()
})
subscribeWatchSettings(() => {
  invalidateContinueSnapshot()
})

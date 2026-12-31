import { fetchViewerListEntry, upsertViewerListCacheEntry, type AnimeMedia, type ViewerListEntryResult } from '@/lib/anilist'
import {
  syncDeleteListEntry,
  syncListEntry,
  type AniListStatus
} from '@/lib/auth/sync'

export const LIST_STATUSES: Array<{ value: AniListStatus; label: string }> = [
  { value: 'CURRENT', label: 'Watching' },
  { value: 'PLANNING', label: 'Plan to watch' },
  { value: 'COMPLETED', label: 'Completed' },
  { value: 'PAUSED', label: 'On hold' },
  { value: 'DROPPED', label: 'Dropped' },
  { value: 'REPEATING', label: 'Rewatching' }
]

export type ListEditValues = {
  entryId: number | null
  status: AniListStatus
  score: number
  progress: number
  repeat: number
}

export type ListEditLoad = {
  ready: boolean
  isNew: boolean
  values: ListEditValues | null
  loadError: string
}

function toValues(entry: {
  id: number
  status: string
  progress: number
  score: number
  repeat: number
}): ListEditValues {
  return {
    entryId: entry.id,
    status: (entry.status as AniListStatus) || 'CURRENT',
    score: entry.score ?? 0,
    progress: entry.progress ?? 0,
    repeat: entry.repeat ?? 0
  }
}

export function seedListEdit(result: ViewerListEntryResult, hint?: ListEditValues | null): ListEditLoad {
  if (result.status === 'found') {
    return { ready: true, isNew: false, values: toValues(result.entry), loadError: '' }
  }
  if (result.status === 'missing') {
    return {
      ready: true,
      isNew: true,
      values: { entryId: null, status: 'PLANNING', score: 0, progress: 0, repeat: 0 },
      loadError: ''
    }
  }
  if (result.entry) {
    return {
      ready: true,
      isNew: false,
      values: toValues(result.entry),
      loadError: 'Showing your last saved values. AniList didn’t respond.'
    }
  }
  if (hint) {
    return {
      ready: true,
      isNew: false,
      values: hint,
      loadError: 'Showing the values from this page. AniList didn’t respond.'
    }
  }
  return {
    ready: false,
    isNew: false,
    values: hint ?? null,
    loadError: 'Couldn’t load your list entry. Close this and try again in a moment.'
  }
}

export function clampListProgress(progress: number, totalEpisodes?: number | null): number {
  const next = Math.max(0, Number(progress) || 0)
  if (totalEpisodes && totalEpisodes > 0) return Math.min(next, totalEpisodes)
  return next
}

export async function loadListEdit(mediaId: number, hint?: ListEditValues | null): Promise<ListEditLoad> {
  const result = await fetchViewerListEntry(mediaId)
  return seedListEdit(result, hint)
}

export async function saveListEdit(opts: {
  mediaId: number
  idMal?: number | null
  totalEpisodes?: number | null
  values: ListEditValues
  isNew: boolean
  media?: AnimeMedia | null
}): Promise<ListEditValues> {
  const progress = clampListProgress(opts.values.progress, opts.totalEpisodes)
  const res = await syncListEntry({
    anilistId: opts.mediaId,
    idMal: opts.idMal,
    entryId: opts.values.entryId,
    status: opts.values.status,
    progress,
    score: opts.values.score,
    repeat: opts.values.repeat
  })
  if (res.anilist === 'error' && res.mal === 'error') {
    throw new Error(res.errors[0] || 'Couldn’t save. Check your connection and try again.')
  }
  const next: ListEditValues = {
    entryId: res.entryId ?? opts.values.entryId,
    status: opts.values.status,
    score: opts.values.score,
    progress,
    repeat: opts.values.repeat
  }
  if (opts.isNew && opts.media && next.entryId) {
    upsertViewerListCacheEntry({
      id: next.entryId,
      status: next.status,
      progress: next.progress,
      score: next.score,
      repeat: next.repeat,
      updatedAt: Date.now(),
      media: opts.media
    })
  }
  return next
}

export async function deleteListEdit(opts: {
  mediaId: number
  idMal?: number | null
  entryId?: number | null
}): Promise<void> {
  if (!opts.entryId && !opts.idMal && !opts.mediaId) return
  const res = await syncDeleteListEntry({
    anilistEntryId: opts.entryId,
    anilistMediaId: opts.mediaId,
    idMal: opts.idMal
  })
  if (res.anilist !== 'ok' && res.mal !== 'ok') {
    throw new Error(
      res.errors[0] ||
        'Couldn’t remove this entry. Check your connection and try again.'
    )
  }
}

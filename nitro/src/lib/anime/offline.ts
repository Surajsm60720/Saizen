import type { AnimeMedia, FranchiseGraph } from '@/lib/anilist'
import type { AniZipEpisode } from '@/lib/anizip/episodes'
import { isIncognitoMode } from '@/lib/privacy/incognito'
import { networkCache } from '@/lib/watch/network'

type Snapshot = {
  media: AnimeMedia
  episodes?: [number, AniZipEpisode][]
  episodeCount?: number | null
  franchise?: FranchiseGraph
}

export function readOfflineTitle(id: number) {
  if (isIncognitoMode()) return null
  const snapshot = networkCache<Snapshot>(localStorage).read(id)
  return snapshot?.media?.id === id && snapshot.media.title ? snapshot : null
}

export function saveOfflineTitle(media: AnimeMedia, patch: Partial<Snapshot> = {}) {
  if (isIncognitoMode() || media.isAdult) return
  const previous = readOfflineTitle(media.id)
  networkCache<Snapshot>(localStorage).write(media.id, { ...previous, media, ...patch })
}

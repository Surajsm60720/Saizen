import type { DownloadJob, LibraryEntry } from '@saizen/shared'

/** Incognito and Adult downloads only show while that mode is on. */
export function isVisibleDownload(item: { isIncognito?: boolean; isAdult?: boolean }, incognito: boolean, adult: boolean): boolean {
  if (item.isIncognito && !incognito) return false
  if (item.isAdult && !adult) return false
  return true
}

export function activeJobs(jobs: DownloadJob[], incognito: boolean, adult: boolean): DownloadJob[] {
  return jobs.filter((job) => job.status !== 'completed' && isVisibleDownload(job, incognito, adult))
}

export type SavedShow = {
  key: string
  title: string
  mediaId: number
  poster?: string
  bytes: number
  episodes: LibraryEntry[]
}

/** Saved episodes grouped by title, newest title first, episodes in order. */
export function groupLibrary(library: LibraryEntry[], incognito: boolean, adult: boolean): SavedShow[] {
  const map = new Map<string, SavedShow & { latest: number }>()
  for (const item of library) {
    if (!isVisibleDownload(item, incognito, adult)) continue
    const key = item.mediaId ? `m${item.mediaId}` : `t${item.seriesTitle ?? item.name}`
    const show = map.get(key) ?? {
      key,
      title: item.seriesTitle?.trim() || item.name || 'Saved episode',
      mediaId: item.mediaId,
      poster: undefined,
      bytes: 0,
      episodes: [],
      latest: 0
    }
    show.episodes.push(item)
    show.bytes += item.size || 0
    show.poster ??= item.poster || undefined
    show.latest = Math.max(show.latest, item.date || 0)
    map.set(key, show)
  }
  return [...map.values()]
    .sort((a, b) => b.latest - a.latest || a.title.localeCompare(b.title))
    .map(({ latest: _latest, ...show }) => ({
      ...show,
      episodes: show.episodes.slice().sort((a, b) => a.episode - b.episode)
    }))
}

/** "Episode 3 · Title" without repeating the number when the title is just "Episode 3". */
export function savedEpisodeLabel(item: { episode: number; episodeTitle?: string }): string {
  const title = item.episodeTitle?.trim()
  const base = `Episode ${item.episode}`
  if (!title || title.toLowerCase() === base.toLowerCase()) return base
  return `${base} · ${title}`
}

/** What the queue row says, from the person's side. */
export function jobStatusLine(job: DownloadJob): string {
  switch (job.status) {
    case 'queued':
      return 'Waiting'
    case 'paused':
      return 'Paused'
    case 'failed':
      return job.error?.trim() ? `Stopped: ${job.error.trim()}` : 'Stopped. Tap retry.'
    case 'downloading':
      return 'Downloading'
    default:
      return 'Saved'
  }
}

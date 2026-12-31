import { displayTitle, type AnimeMedia } from '@/lib/anilist'
import type { AniZipEpisode } from '@/lib/anizip/episodes'
import type { JikanEpisodeDetail } from '@/lib/jikan/episodes'
import { isEpisodeWatched } from '@/lib/watch/progress'
import { listContinueWatching } from '@/lib/watch/continue'

export type EpisodeItem = {
  number: number
  title: string
  thumbnail?: string | null
  meta?: string
  synopsis?: string | null
  unreleased?: boolean
  watched?: boolean
  airsAt?: number | null
}

function formatAirDate(airingAt?: number | null): string | undefined {
  if (!airingAt) return undefined
  try {
    return new Date(airingAt * 1000).toLocaleString(undefined, {
      month: 'short',
      day: 'numeric',
      hour: 'numeric',
      minute: '2-digit'
    })
  } catch {
    return undefined
  }
}

/** Parse "Episode 12 - Title" style AniList streaming titles. */
export function parseStreamingEpisodeNumber(title?: string | null): number | null {
  if (!title) return null
  if (
    /^(crunchyroll|netflix|hidive|disney\+?|amazon|prime video|hulu|bilibili|youtube|tubi)$/i.test(
      title.trim()
    )
  ) {
    return null
  }
  const m = title.match(/(?:episode|ep\.?)\s*(\d+)/i) || title.match(/^(\d+)\s*[:\-–.]/)
  if (!m) return null
  const n = Number(m[1])
  return Number.isFinite(n) && n > 0 ? n : null
}

function isTrailerOrSpecial(title?: string | null): boolean {
  if (!title) return false
  return /\b(trailer|teaser|pv\b|movie|ova|ona|special|recap)\b/i.test(title)
}

export function resolveLastReleasedEpisode(opts: {
  episodeCount?: number | null
  status?: string | null
  nextAiringEpisode?: { episode?: number | null; airingAt?: number | null } | null
  streamingEpisodesLength?: number
  externalReleasedCount?: number | null
}): number | null {
  const status = opts.status ?? ''
  if (status === 'FINISHED' || status === 'CANCELLED') {
    return (
      opts.episodeCount ??
      opts.externalReleasedCount ??
      opts.streamingEpisodesLength ??
      null
    )
  }
  if (status === 'NOT_YET_RELEASED') return 0

  const fromNext =
    opts.nextAiringEpisode?.episode != null
      ? Math.max(0, opts.nextAiringEpisode.episode - 1)
      : null
  const candidates = [
    fromNext,
    opts.externalReleasedCount ?? null,
    opts.streamingEpisodesLength && opts.streamingEpisodesLength > 0
      ? opts.streamingEpisodesLength
      : null
  ].filter((n): n is number => n != null && n >= 0)

  if (!candidates.length) return null
  return Math.max(...candidates)
}

export function buildEpisodeItems(opts: {
  episodeCount?: number | null
  duration?: number | null
  probedDurationSecByEpisode?: Record<number, number>
  status?: string | null
  nextAiringEpisode?: { episode?: number | null; airingAt?: number | null } | null
  streamingEpisodes?: Array<{
    title?: string | null
    thumbnail?: string | null
    site?: string | null
  }> | null
  externalEpisodeCount?: number | null
  externalReleasedCount?: number | null
}): EpisodeItem[] {
  const streams = opts.streamingEpisodes ?? []
  const byNumber = new Map<
    number,
    { title?: string | null; thumbnail?: string | null; site?: string | null }
  >()
  for (let i = 0; i < streams.length; i++) {
    const s = streams[i]!
    if (isTrailerOrSpecial(s.title)) continue
    const n = parseStreamingEpisodeNumber(s.title) ?? i + 1
    const prev = byNumber.get(n)
    if (!prev || (!prev.thumbnail && s.thumbnail)) byNumber.set(n, s)
  }

  const nextEp = opts.nextAiringEpisode?.episode ?? 0
  const maxStreamEp = byNumber.size ? Math.max(...byNumber.keys()) : 0
  const anilistCount = opts.episodeCount ?? 0
  const finished = opts.status === 'FINISHED' || opts.status === 'CANCELLED'
  let total = Math.max(
    anilistCount,
    maxStreamEp,
    nextEp,
    opts.externalEpisodeCount ?? 0,
    opts.status === 'RELEASING' || opts.status === 'HIATUS'
      ? Math.max(nextEp, opts.externalReleasedCount ?? 0, 12)
      : 0,
    1
  )
  if (finished && anilistCount > 0) {
    total = anilistCount
  } else if (anilistCount > 0 && (opts.externalEpisodeCount ?? 0) > anilistCount * 1.5) {
    total = Math.max(anilistCount, maxStreamEp, nextEp, 1)
  }

  const lastReleased = resolveLastReleasedEpisode({
    episodeCount: opts.episodeCount,
    status: opts.status,
    nextAiringEpisode: opts.nextAiringEpisode,
    streamingEpisodesLength: maxStreamEp,
    externalReleasedCount: opts.externalReleasedCount
  })
  const nextAirLabel = formatAirDate(opts.nextAiringEpisode?.airingAt)
  const probed = opts.probedDurationSecByEpisode ?? {}

  return Array.from({ length: total }, (_, i) => {
    const n = i + 1
    const stream = byNumber.get(n)
    const unreleased = lastReleased != null ? n > lastReleased : false
    const title =
      stream?.title?.replace(/^Episode\s*\d+\s*[:\-–]?\s*/i, '').trim() ||
      stream?.title ||
      (unreleased ? 'Upcoming' : `Episode ${n}`)

    const metaParts: string[] = []
    if (unreleased) {
      if (n === nextEp && nextAirLabel) metaParts.push(`Airs ${nextAirLabel}`)
      else metaParts.push('Not released yet this season')
    } else {
      const probedSec = probed[n]
      if (probedSec && Number.isFinite(probedSec) && probedSec >= 30) {
        metaParts.push(`${Math.max(1, Math.round(probedSec / 60))} min`)
      } else if (opts.duration) {
        metaParts.push(`~${opts.duration} min`)
      }
      if (stream?.site) metaParts.push(stream.site)
    }

    return {
      number: n,
      title,
      thumbnail: stream?.thumbnail ?? null,
      meta: metaParts.length ? metaParts.join(' · ') : undefined,
      unreleased,
      airsAt: n === nextEp ? opts.nextAiringEpisode?.airingAt : null
    }
  })
}

export function enrichEpisodeItems(
  base: EpisodeItem[],
  opts: {
    mediaId: number
    aniZipByEp: Map<number, AniZipEpisode>
    jikanByEp: Map<number, JikanEpisodeDetail>
    listProgress: number | null
    incognito: boolean
  }
): EpisodeItem[] {
  return base.map((ep) => {
    const zip = opts.aniZipByEp.get(ep.number)
    const j = opts.jikanByEp.get(ep.number)
    const fromMeta = zip?.title?.trim() || j?.title?.trim() || ''
    const streamingTitle = ep.title?.trim() || ''
    const looksLikePlatform =
      /^(crunchyroll|netflix|hidive|disney\+?|amazon|prime|hulu|bilibili|bili|youtube|tubi|roku|apple|iqiyi|muse|ani[- ]?one|tv|billy)/i.test(
        streamingTitle
      ) ||
      (!/\d/.test(streamingTitle) &&
        streamingTitle.length > 0 &&
        streamingTitle.length < 28 &&
        !/^episode\b/i.test(streamingTitle) &&
        Boolean(fromMeta))
    const generic =
      !streamingTitle ||
      looksLikePlatform ||
      /^Episode\s*\d+$/i.test(streamingTitle) ||
      streamingTitle === 'Upcoming' ||
      streamingTitle === `Episode ${ep.number}`
    const title = fromMeta || (generic ? `Episode ${ep.number}` : streamingTitle) || `Episode ${ep.number}`
    return {
      ...ep,
      title,
      synopsis: zip?.synopsis || j?.synopsis || ep.synopsis,
      thumbnail: zip?.thumbnail || ep.thumbnail,
      watched:
        !ep.unreleased &&
        isEpisodeWatched(opts.mediaId, ep.number, opts.incognito ? null : opts.listProgress),
      meta: ep.meta || (zip?.runtime ? `~${zip.runtime} min` : undefined)
    }
  })
}

export function continueEpisodeFor(
  mediaId: number,
  episodes: EpisodeItem[],
  listProgress: number | null
): EpisodeItem | null {
  const released = episodes.filter((e) => !e.unreleased)
  if (!released.length) return null

  const local = listContinueWatching().find((e) => e.anilistId === mediaId)
  const hasProgress =
    Boolean(local) ||
    (listProgress != null && listProgress > 0) ||
    released.some((e) => e.watched)
  if (!hasProgress) return null

  const candidate =
    local?.episode ??
    (listProgress != null && listProgress >= 0 ? listProgress + 1 : null)

  if (candidate != null) {
    const hit = released.find((e) => e.number === candidate)
    if (hit && !hit.watched) return hit
    const after = released.find((e) => e.number > candidate && !e.watched)
    if (after) return after
  }

  return released.find((e) => !e.watched) ?? null
}

export function isAdultMedia(media: Pick<AnimeMedia, 'isAdult' | 'genres'>): boolean {
  if (media.isAdult) return true
  const genres = Array.isArray(media.genres) ? media.genres : []
  return genres.some((g) => /hentai/i.test(g || ''))
}

/** Names a title the same way for every lookup, so an early one can be reused. */
export function streamQuery(media: AnimeMedia) {
  return {
    ...streamMetadata(media),
    title: displayTitle(media),
    anilistId: media.id,
    query: media.title.romaji || media.title.english || displayTitle(media),
    allowNsfw: false
  }
}

export function streamMetadata(media: AnimeMedia) {
  const { romaji, english, native } = media.title
  return {
    aliases: [romaji, english, ...(media.synonyms ?? []).slice(0, 2), native]
      .filter((name): name is string => !!name?.trim()),
    expectedEpisodes: media.status === 'FINISHED' ? media.episodes ?? undefined
      : media.nextAiringEpisode?.episode ? media.nextAiringEpisode.episode - 1 : undefined,
    format: media.format ?? undefined
  }
}

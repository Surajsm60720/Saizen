import { Star, Play, ListPlus } from 'lucide-react'
import { Button } from '@/components/ui/button'
import { cn } from '@/lib/utils'

export function AnimeHeader({
  title,
  cover,
  banner,
  meta,
  description,
  score,
  format,
  episodes,
  duration,
  genres,
  status,
  season,
  seasonYear,
  source,
  studio,
  onTrailer,
  onEditList,
  listStatusLabel,
  collectionAction,
  onContinueWatching,
  continueEpisode,
  className
}: {
  title: string
  cover?: string | null
  banner?: string | null
  meta?: string
  description?: string
  score?: number | null
  format?: string | null
  episodes?: number | null
  duration?: number | null
  genres?: string[] | null
  status?: string | null
  season?: string | null
  seasonYear?: number | null
  source?: string | null
  studio?: string | null
  onTrailer?: (() => void) | null
  /** Open list editor (AniList / MAL) */
  onEditList?: (() => void) | null
  /** User list status label, e.g. Watching */
  listStatusLabel?: string | null
  /** Jump to sources for the resume episode */
  collectionAction?: React.ReactNode
  onContinueWatching?: (() => void) | null
  /** Episode number shown on the continue CTA */
  continueEpisode?: number | null
  backHref?: string
  className?: string
}) {
  const chips = [
    format,
    season || seasonYear != null
      ? [season ? season.charAt(0) + season.slice(1).toLowerCase() : null, seasonYear]
          .filter(Boolean)
          .join(' ')
      : null,
    studio,
    source,
    episodes != null ? `${episodes} eps` : null,
    duration != null ? `~${duration} min` : null
  ].filter(Boolean) as string[]

  const bg = banner || cover || ''

  return (
    <div className={cn('relative -mx-4 sm:-mx-5', className)}>
      <div className="relative h-[calc(var(--safe-top)+10rem)] overflow-hidden sm:h-52" aria-hidden>
        {bg && <img src={bg} alt="" className="size-full object-cover object-[center_32%]" />}
        <div className="absolute inset-0 bg-gradient-to-t from-background via-transparent to-black/60" />
      </div>
      <div className="relative -mt-14 px-4 sm:px-5">
        <div className="flex items-end gap-3.5">
          {cover && (
            <div className="relative shrink-0">
              <img src={cover} alt="" className="h-32 w-[5.5rem] rounded-[10px] object-cover ring-2 ring-background sm:h-40 sm:w-28" />
              {score != null && (
                <span className="absolute bottom-1.5 left-1.5 flex items-center gap-1 rounded bg-black/80 px-1.5 py-0.5 text-xs text-white">
                  <Star className="size-3 fill-current" />{score}%
                </span>
              )}
            </div>
          )}
          <div className="min-w-0 flex-1 pb-0.5">
            {status && <p className="mb-1 text-xs capitalize text-white/80">{status.replaceAll('_', ' ').toLowerCase()}</p>}
            <h1 className="text-page-title text-balance [overflow-wrap:anywhere]">{title}</h1>
            {(chips.length > 0 || meta) && (
              <p className="mt-1.5 text-[0.8125rem] leading-snug text-muted-foreground">{chips.length ? chips.join(' · ') : meta}</p>
            )}
          </div>
        </div>
        {!!genres?.length && <p className="mt-3 text-meta">{genres.slice(0, 6).join(' · ')}</p>}
        {description && <p className="mt-3 line-clamp-4 text-sm text-muted-foreground">{description}</p>}
        {(collectionAction || onContinueWatching || onTrailer || onEditList) && (
          <div className="mt-3 flex flex-wrap gap-2">
            {onContinueWatching && continueEpisode != null && (
              <Button className="min-h-11 flex-1 gap-2" onClick={onContinueWatching}>
                <Play className="size-4 fill-current" />Continue episode {continueEpisode}
              </Button>
            )}
            {collectionAction}
            {onTrailer && <Button variant="secondary" className="min-h-11" onClick={onTrailer}>Trailer</Button>}
            {onEditList && (
              <Button variant="outline" className="min-h-11 gap-1.5" onClick={onEditList}>
                <ListPlus className="size-4" />{listStatusLabel || 'Add to list'}
              </Button>
            )}
          </div>
        )}
      </div>
    </div>
  )
}

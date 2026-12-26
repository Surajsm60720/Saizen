'use client'

import Link from 'next/link'
import { Play } from 'lucide-react'
import { cn } from '@/lib/utils'
import { hapticPress } from '@/lib/haptics'
import { rememberCurrentScroll } from '@/lib/nav/scrollMemory'
import type { ContinueEntry } from '@/lib/watch/continue'
import { getWatchProgress } from '@/lib/watch/progress'
import { dispatchPlayerAction } from '@/lib/watch/playerActions'

export function ContinueCard({ entry, className }: { entry: ContinueEntry; className?: string }) {
  const { anilistId, episode, title, cover } = entry
  const progress = getWatchProgress(anilistId, episode)
  const fraction = progress && progress.durationSec > 0 && !progress.completed
    ? Math.min(1, progress.positionSec / progress.durationSec)
    : 0
  const remaining = progress && fraction > 0
    ? Math.ceil((progress.durationSec - progress.positionSec) / 60)
    : 0
  const href = `/app/anime/?id=${anilistId}`

  return (
    <div className={cn('flex w-[94%] max-w-sm shrink-0 snap-start items-center gap-3 only:w-full', className)}>
      <Link href={href} scroll={false} onClick={() => rememberCurrentScroll()} className="flex min-w-0 flex-1 items-center gap-3">
        <div className="relative aspect-video w-[32%] shrink-0 overflow-hidden rounded-lg bg-muted">
          {cover && <img src={cover} alt="" className="size-full object-cover" />}
          {fraction > 0 && (
            <div className="absolute inset-x-0 bottom-0 h-1 bg-black/60">
              <div className="h-full bg-primary" style={{ width: `${fraction * 100}%` }} />
            </div>
          )}
        </div>
        <div className="min-w-0">
          <strong className="line-clamp-2 text-[0.9375rem] leading-tight">{title}</strong>
          <p className="mt-1 text-[0.8125rem] text-muted-foreground">
            Episode {episode}{remaining > 0 && ` · ${remaining} min left`}
          </p>
        </div>
      </Link>
      <Link href={href} scroll={false} aria-label={`Choose a source for ${title}, episode ${episode}`}
        onClick={(event) => {
          if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return
          rememberCurrentScroll()
          hapticPress('medium')
          dispatchPlayerAction({ action: 'changeSource', anilistId, episode })
        }}
        className="saizen-press grid size-11 shrink-0 place-items-center rounded-full bg-primary text-primary-foreground">
        <Play className="size-4 fill-current" />
      </Link>
    </div>
  )
}

'use client'

import Link from 'next/link'
import { useState } from 'react'
import { useDownloadStore } from '@/lib/downloads/store'
import { isIncognitoMode } from '@/lib/privacy/incognito'
import { Sheet, SheetContent, SheetTitle } from '@/components/ui/sheet'
import getNative from '@/lib/native'
import { resumePosition } from '@/lib/watch/playback'
import { toast } from 'sonner'
import { Play, MoreHorizontal } from 'lucide-react'
import { cn } from '@/lib/utils'
import { hapticPress } from '@/lib/haptics'
import { rememberCurrentScroll } from '@/lib/nav/scrollMemory'
import { hideFromHome, type ContinueEntry } from '@/lib/watch/continue'
import { getWatchProgress, markEpisodeWatched } from '@/lib/watch/progress'
import { dispatchPlayerAction } from '@/lib/watch/playerActions'

export function ContinueCard({ entry, className }: { entry: ContinueEntry; className?: string }) {
  const { anilistId, episode, title, cover } = entry
  const [open, setOpen] = useState(false)
  const { library } = useDownloadStore()
  const saved = library.find(item => item.mediaId === anilistId && item.episode === episode &&
    (item.status === 'completed' || item.progress >= 1) && !item.isAdult && (!item.isIncognito || isIncognitoMode()))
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
            {saved ? 'Offline' : remaining > 0 ? 'Resume' : 'Next'} · Ep {episode}
            {remaining > 0 && ` · ${remaining} min left`}
          </p>
        </div>
      </Link>
      <button type="button" className="grid size-11 shrink-0 place-items-center text-muted-foreground"
        aria-label={`Options for ${title}`} onClick={() => setOpen(true)}>
        <MoreHorizontal className="size-5" />
      </button>
      <Sheet open={open} onOpenChange={setOpen}>
        <SheetContent side="bottom" className="space-y-2 pb-[calc(1rem+var(--safe-bottom))]">
          <SheetTitle>{title} · Episode {episode}</SheetTitle>
          <button type="button" className="min-h-11 text-left" onClick={() => {
            setOpen(false)
            markEpisodeWatched(anilistId, episode, entry.totalEpisodes)
          }}>Mark episode watched</button>
          <button type="button" className="min-h-11 text-left" onClick={() => {
            setOpen(false)
            hideFromHome(anilistId)
          }}>Hide from Home</button>
        </SheetContent>
      </Sheet>
      <Link href={href} scroll={false} aria-label={`Play ${title}, episode ${episode}`}
        onClick={(event) => {
          if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return
          rememberCurrentScroll()
          hapticPress('medium')
          if (saved && !navigator.onLine) {
            event.preventDefault()
            void getNative().playLibraryItem?.(saved.id, { resumeSec: resumePosition(progress), isIncognito: isIncognitoMode() })
              .catch(() => toast.error('Could not open this download.'))
            return
          }
          dispatchPlayerAction({ action: 'resume', anilistId, episode })
        }}
        className="saizen-press grid size-11 shrink-0 place-items-center rounded-full bg-primary text-primary-foreground">
        <Play className="size-4 fill-current" />
      </Link>
    </div>
  )
}

'use client'

import { useMemo, useState } from 'react'
import {
  Sheet,
  SheetContent,
  SheetDescription,
  SheetHeader,
  SheetTitle
} from '@/components/ui/sheet'
import { Button } from '@/components/ui/button'
import { Check } from 'lucide-react'
import type { EpisodeItem } from '@/components/saizen/EpisodeRow'
import type { DownloadQuality } from '@saizen/shared'
import { cn } from '@/lib/utils'

export type DownloadPickerMode = 'all' | 'range' | 'selected' | 'pick'

export function DownloadPickerSheet({
  open,
  onOpenChange,
  episodes,
  selectedNumbers,
  unavailable,
  preferredQuality,
  onConfirm,
  busy
}: {
  open: boolean
  onOpenChange: (open: boolean) => void
  episodes: EpisodeItem[]
  selectedNumbers: number[]
  unavailable: ReadonlySet<number>
  preferredQuality: DownloadQuality
  onConfirm: (episodes: EpisodeItem[]) => void
  busy?: boolean
}) {
  const aired = useMemo(() => episodes.filter((e) => !e.unreleased), [episodes])
  const maxEp = aired[aired.length - 1]?.number ?? 1
  const [mode, setMode] = useState<DownloadPickerMode>(selectedNumbers.length ? 'selected' : 'pick')
  const [from, setFrom] = useState(1)
  const [to, setTo] = useState(maxEp)
  const [picked, setPicked] = useState<Set<number>>(new Set())

  const eligible = useMemo(() => aired.filter((ep) => !unavailable.has(ep.number)), [aired, unavailable])
  const preview = useMemo(() => {
    if (mode === 'all') return eligible
    if (mode === 'selected') {
      const set = new Set(selectedNumbers)
      return eligible.filter((e) => set.has(e.number))
    }
    if (mode === 'range') {
      const lo = Math.min(from, to)
      const hi = Math.max(from, to)
      return eligible.filter((e) => e.number >= lo && e.number <= hi)
    }
    return eligible.filter((e) => picked.has(e.number))
  }, [mode, eligible, selectedNumbers, from, to, picked])

  return (
    <Sheet open={open} onOpenChange={onOpenChange}>
      <SheetContent
        side="bottom"
        className="flex max-h-[88dvh] flex-col gap-0 overflow-hidden rounded-t-2xl border-border/60 bg-background p-0"
        onOpenAutoFocus={(e) => e.preventDefault()}
      >
        <SheetHeader className="shrink-0 border-b border-border/50 pb-3">
          <SheetTitle className="text-page-title pr-10">Download episodes</SheetTitle>
          <SheetDescription>
            {preferredQuality} preferred · Saved and queued episodes are excluded.
          </SheetDescription>
        </SheetHeader>
        <div className="min-h-0 flex-1 overflow-y-auto px-4 py-3">
          <div className="grid grid-cols-2 gap-2">
            {(
              [
                ['pick', 'Choose episodes'],
                ['range', 'Episode range'],
                ['selected', `Selected (${selectedNumbers.length})`],
                ['all', 'All available']
              ] as const
            ).map(([id, label]) => (
              <button
                key={id}
                type="button"
                disabled={id === 'selected' && !selectedNumbers.length}
                aria-pressed={mode === id}
                onClick={() => setMode(id)}
                className={cn(
                  'min-h-11 rounded-lg border px-3 py-2 disabled:opacity-45 text-left text-sm font-medium',
                  mode === id
                    ? 'border-primary/50 bg-primary/10 text-foreground'
                    : 'border-border/60 bg-card text-muted-foreground'
                )}
              >
                {label}
              </button>
            ))}
          </div>

          {mode === 'range' ? (
            <div className="mt-4 flex items-center gap-3">
              <label className="text-xs text-muted-foreground">
                From
                <input
                  type="number"
                  min={1}
                  max={maxEp}
                  value={from}
                  onChange={(e) => setFrom(Number(e.target.value) || 1)}
                  className="mt-1 block h-11 w-24 rounded-lg border border-border/60 bg-background px-2 py-1.5 text-base"
                />
              </label>
              <label className="text-xs text-muted-foreground">
                To
                <input
                  type="number"
                  min={1}
                  max={maxEp}
                  value={to}
                  onChange={(e) => setTo(Number(e.target.value) || maxEp)}
                  className="mt-1 block h-11 w-24 rounded-lg border border-border/60 bg-background px-2 py-1.5 text-base"
                />
              </label>
            </div>
          ) : null}

          {mode === 'pick' ? (
            <ul className="mt-3 divide-y divide-border/50">
              {aired.map((ep) => {
                const skip = unavailable.has(ep.number)
                const on = !skip && picked.has(ep.number)
                return (
                  <li key={ep.number}>
                    <button
                      type="button"
                      disabled={skip}
                      aria-pressed={on}
                      onClick={() => {
                        setPicked((prev) => {
                          const next = new Set(prev)
                          if (next.has(ep.number)) next.delete(ep.number)
                          else next.add(ep.number)
                          return next
                        })
                      }}
                      className={cn(
                        'flex min-h-12 w-full items-center gap-2 rounded-lg border px-2 py-2 text-left text-sm disabled:opacity-60',
                        on ? 'border-primary/40 bg-primary/10' : 'border-transparent'
                      )}
                    >
                      {ep.thumbnail && <img src={ep.thumbnail} alt="" loading="lazy" className="aspect-video w-16 rounded object-cover" />}
                      <span className="min-w-0 flex-1">
                        {ep.title === `Episode ${ep.number}` ? ep.title : `${ep.number} · ${ep.title}`}
                      </span>
                      {skip ? <span className="text-xs">Saved or queued</span> : (
                        <span className={cn('grid size-5 shrink-0 place-items-center rounded border', on && 'bg-primary text-primary-foreground')}>
                          {on && <Check className="size-4" />}
                        </span>
                      )}
                    </button>
                  </li>
                )
              })}
            </ul>
          ) : null}

        </div>
        <div className="shrink-0 border-t border-border/50 px-4 pt-3 pb-[calc(1rem+var(--safe-bottom))]">
          <p aria-live="polite" className="text-sm text-muted-foreground">
            {eligible.length ? `${preview.length} of ${eligible.length} available episodes selected` : 'No episodes available to download'}
          </p>
          <Button
            className="mt-3 w-full min-h-11"
            disabled={busy || preview.length === 0}
            onClick={() => onConfirm(preview)}
          >
            {busy ? 'Queuing…' : 'Queue downloads'}
          </Button>
        </div>
      </SheetContent>
    </Sheet>
  )
}

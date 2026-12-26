'use client'

import { useEffect, useRef, useState } from 'react'
import {
  Sheet,
  SheetContent,
  SheetDescription,
  SheetHeader,
  SheetTitle
} from '@/components/ui/sheet'
import Link from 'next/link'
import { Download, Play } from 'lucide-react'
import { pickStreamForQuality } from '@/lib/downloads/resolve'
import { getDownloadSettings } from '@/lib/downloads/settings'
import { Button } from '@/components/ui/button'
import { Skeleton } from '@/components/ui/skeleton'
import type { EpisodeItem } from '@/components/saizen/EpisodeRow'
import { cn } from '@/lib/utils'
import type { StreamCandidate } from '@saizen/shared'

const DISMISS_DISTANCE = 110
const DISMISS_VELOCITY = 0.85
const OVERLAY_FADE_PX = 280

function streamKindLabel(kind: StreamCandidate['kind']): string {
  if (kind === 'hls') return 'HLS'
  if (kind === 'mp4') return 'MP4'
  return 'Stream'
}

export function EpisodeSourcesSheet({
  open,
  onOpenChange,
  episode,
  minutesLeft,
  durationMin,
  streamsSearching = false,
  status,
  streamCandidates = [],
  moduleNames = {},
  playing,
  onPlayStream,
  onSaveStream
}: {
  open: boolean
  onOpenChange: (open: boolean) => void
  episode: EpisodeItem | null
  malId?: number | null
  minutesLeft?: number
  durationMin?: number | null
  streamsSearching?: boolean
  status: string
  streamCandidates?: StreamCandidate[]
  moduleNames?: Record<string, string>
  playing: boolean
  onPlayStream?: (candidate: StreamCandidate) => void
  onSaveStream?: (candidate: StreamCandidate) => void
}) {
  const [choice, setChoice] = useState<StreamCandidate | null>(null)
  const current = streamCandidates.find((stream) =>
    stream.moduleId === choice?.moduleId && stream.url === choice.url && stream.title === choice.title
  ) ?? pickStreamForQuality(streamCandidates, getDownloadSettings().preferredQuality)
  const [mounted, setMounted] = useState(false)
  const [dragY, setDragY] = useState(0)
  const [dragging, setDragging] = useState(false)
  const [gestureExit, setGestureExit] = useState(false)
  const gestureExitRef = useRef(false)
  const scrollRef = useRef<HTMLDivElement>(null)
  const dragRef = useRef<{
    pointerId: number
    startY: number
    lastY: number
    lastT: number
    active: boolean
    force: boolean
  } | null>(null)

  useEffect(() => {
    setMounted(true)
  }, [])

  useEffect(() => {
    if (open) {
      gestureExitRef.current = false
      setGestureExit(false)
      setDragY(0)
      setDragging(false)
      dragRef.current = null
      return
    }
    setChoice(null)
    setDragging(false)
    dragRef.current = null
  }, [open])

  const title = episode?.title?.trim() || (episode ? `Episode ${episode.number}` : 'Episode')
  const synopsis = episode?.synopsis?.trim() || ''
  const durationLabel =
    minutesLeft ? `${minutesLeft} min left` : durationMin && durationMin > 0 ? `${durationMin} min` : null

  const overlayOpacity = Math.max(0, 1 - dragY / OVERLAY_FADE_PX)
  const sheetTransform =
    dragY > 0 || gestureExit ? `translate3d(0, ${dragY}px, 0)` : undefined

  function beginDrag(e: React.PointerEvent, force: boolean) {
    if (e.button !== 0 || (e.target as Element).closest('button, a, label, input')) return
    const el = scrollRef.current
    if (!force && el && el.scrollTop > 0) return
    dragRef.current = {
      pointerId: e.pointerId,
      startY: e.clientY,
      lastY: e.clientY,
      lastT: performance.now(),
      active: true,
      force
    }
    try {
      e.currentTarget.setPointerCapture(e.pointerId)
    } catch {
      /* ignore */
    }
  }

  function moveDrag(e: React.PointerEvent) {
    const d = dragRef.current
    if (!d?.active || d.pointerId !== e.pointerId) return
    const dy = Math.max(0, e.clientY - d.startY)
    d.lastY = e.clientY
    d.lastT = performance.now()
    if (dy > 2) setDragging(true)
    setDragY(dy)
  }

  function endDrag(e: React.PointerEvent) {
    const d = dragRef.current
    if (!d || d.pointerId !== e.pointerId) return
    dragRef.current = null
    setDragging(false)
    const dy = Math.max(0, e.clientY - d.startY)
    const dt = Math.max(1, performance.now() - d.lastT)
    const velocity = (e.clientY - d.lastY) / dt
    if (dy > DISMISS_DISTANCE || velocity > DISMISS_VELOCITY) {
      const exitY = Math.max(dy, window.innerHeight)
      gestureExitRef.current = true
      setGestureExit(true)
      setDragY(exitY)
      onOpenChange(false)
      return
    }
    setDragY(0)
  }

  if (!mounted) return null

  const showEmpty = !streamsSearching && streamCandidates.length === 0

  return (
    <Sheet
      open={open}
      onOpenChange={(next) => {
        if (!next && !gestureExitRef.current) {
          setDragY(0)
          setGestureExit(false)
        }
        onOpenChange(next)
      }}
    >
      <SheetContent
        side="bottom"
        overlayClassName={cn(
          (dragging || gestureExit) && '![animation:none] !duration-0',
          dragY > 0 && !dragging && !gestureExit && 'duration-200'
        )}
        overlayStyle={{
          opacity: overlayOpacity,
          transition:
            dragging || gestureExit
              ? 'none'
              : 'opacity 200ms cubic-bezier(0.16, 1, 0.3, 1)'
        }}
        className={cn(
          'pointer-events-auto flex max-h-[88dvh] flex-col gap-0 overflow-hidden rounded-t-2xl border-border/60 bg-background p-0',
          (dragging || gestureExit) &&
            '![animation:none] !transition-none data-[side=bottom]:data-open:![animation:none] data-[side=bottom]:data-closed:![animation:none] data-closed:![animation:none] data-closed:!opacity-0',
          !dragging &&
            !gestureExit &&
            'transition-[transform,opacity] duration-300 ease-[cubic-bezier(0.16,1,0.3,1)]'
        )}
        style={{ transform: sheetTransform }}
        onOpenAutoFocus={(e) => e.preventDefault()}
      >
        <div
          className="flex shrink-0 touch-none flex-col"
          onPointerDown={(e) => beginDrag(e, true)}
          onPointerMove={moveDrag}
          onPointerUp={endDrag}
          onPointerCancel={endDrag}
        >
          <div className="flex justify-center pb-1 pt-2.5" aria-hidden>
            <div className="h-1 w-10 rounded-full bg-white/25" />
          </div>
          <SheetHeader className="border-b border-border/50 pb-3 pt-1">
            <SheetTitle className="text-page-title pr-10">
              {episode ? `Episode ${episode.number}` : 'Episode'}
            </SheetTitle>
            <SheetDescription className="line-clamp-2 text-foreground/90">
              {title}
            </SheetDescription>
          </SheetHeader>
        </div>

        <div
          ref={scrollRef}
          className="min-h-0 flex-1 overflow-y-auto overscroll-contain px-4 pb-4 [-webkit-overflow-scrolling:touch]"
          onPointerDown={(e) => beginDrag(e, false)}
          onPointerMove={moveDrag}
          onPointerUp={endDrag}
          onPointerCancel={endDrag}
        >
          {episode ? (
            <div className="space-y-3 pt-3">
              {(episode.thumbnail || synopsis || durationLabel) && (
                <div className="flex items-center gap-3">
                  {episode.thumbnail && (
                    <img src={episode.thumbnail} alt="" className="aspect-video w-[30%] max-w-36 shrink-0 rounded-lg object-cover" referrerPolicy="no-referrer" />
                  )}
                  <div className="min-w-0 text-[0.8125rem] leading-snug text-muted-foreground">
                    {durationLabel && <span>{durationLabel}</span>}
                    {synopsis && <p className="line-clamp-3">{synopsis}</p>}
                  </div>
                </div>
              )}
              {status && <p role="status" className="text-sm text-muted-foreground">{status}</p>}
              {streamsSearching && !current && <Skeleton className="h-14 rounded-lg" />}
              {showEmpty && (
                <Link className="flex min-h-11 items-center text-sm text-primary" href="/app/modules/" onClick={() => onOpenChange(false)}>
                  Manage modules
                </Link>
              )}
              {current && (
                <fieldset disabled={playing}>
                  <legend className="text-section">Choose a stream</legend>
                  {streamCandidates.map((candidate) => (
                    <label key={`${candidate.moduleId}:${candidate.url}:${candidate.title}`} className="flex min-h-14 cursor-pointer items-center gap-3 border-b border-border/50 py-2">
                      <input type="radio" name="stream" className="size-4 shrink-0 accent-primary"
                        checked={candidate === current} onChange={() => setChoice(candidate)} />
                      <span className="min-w-0 flex-1">
                        <strong className="block truncate text-[0.9375rem]">{moduleNames[candidate.moduleId] || candidate.moduleId}</strong>
                        <span className="block truncate text-[0.8125rem] text-muted-foreground">
                          {[streamKindLabel(candidate.kind), candidate.title?.replace(/\b\d{3,4}p\b/gi, '').replace(/[ ·•|-]+$/, ''), candidate.subtitle && 'Captions'].filter(Boolean).join(' · ')}
                        </span>
                        {candidate.incomplete && <span className="block text-xs text-muted-foreground">Some episodes are missing</span>}
                      </span>
                      <span className={cn('text-sm', candidate === current && 'text-primary')}>{candidate.quality}</span>
                    </label>
                  ))}
                </fieldset>
              )}
            </div>
          ) : null}
        </div>
        {current && (
          <div className="flex shrink-0 gap-2 border-t border-border/50 px-4 pt-3 pb-[calc(0.75rem+var(--safe-bottom))]">
            {onPlayStream && (
              <Button className="min-h-11 flex-1" disabled={playing} haptic="medium" onClick={() => onPlayStream(current)}>
                <Play className="size-4 fill-current" />{playing ? 'Opening…' : `Play episode ${episode?.number}`}
              </Button>
            )}
            {onSaveStream && (
              <Button variant="outline" className="min-h-11" disabled={playing} onClick={() => onSaveStream(current)}>
                <Download className="size-4" />Save
              </Button>
            )}
          </div>
        )}
      </SheetContent>
    </Sheet>
  )
}

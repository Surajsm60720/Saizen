'use client'

import { useEffect, useMemo, useState } from 'react'
import { toast } from 'sonner'
import { PageHeader, SettingsGroup, SettingsRow } from '@/components/saizen'
import { Button } from '@/components/ui/button'
import { Switch } from '@/components/ui/switch'
import Link from 'next/link'
import { ChevronDown, ChevronLeft, Pause, Play, X, RotateCw } from 'lucide-react'
import getNative from '@/lib/native'
import { getWatchSettings } from '@/lib/watch/settings'
import { resumePosition } from '@/lib/watch/playback'
import { getWatchProgress } from '@/lib/watch/progress'
import { nextSavedEpisode } from '@/lib/watch/upNext'
import { setActivePlayback } from '@/lib/watch/activePlayback'
import { onPlayerAction, consumePendingPlayerAction } from '@/lib/watch/playerActions'
import { cn } from '@/lib/utils'
import {
  formatBytes,
  formatFolderLabel,
  formatJobProgress,
  jobSourceLabel,
  statusLabel
} from '@/lib/downloads/format'
import {
  getDownloadSettings,
  setDownloadSettings,
  type DownloadUiSettings
} from '@/lib/downloads/settings'
import { useDownloadActions, useDownloadStore } from '@/lib/downloads/store'
import {
  isIncognitoMode,
  subscribeIncognitoMode
} from '@/lib/privacy/incognito'
import {
  isAdultModeOn,
  subscribeAdultMode
} from '@/lib/privacy/adult'
import type { DownloadQuality, LibraryEntry } from '@saizen/shared'

const QUALITIES: DownloadQuality[] = ['2160p', '1080p', '720p', '480p']

export default function DownloadsPage() {
  const native = getNative()
  const { jobs, library, usage, folder, started } = useDownloadStore()
  const actions = useDownloadActions()
  const [settings, setSettings] = useState<DownloadUiSettings>(() => getDownloadSettings())
  const [offline, setOffline] = useState(false)
  useEffect(() => {
    const refresh = () => setOffline(!navigator.onLine)
    refresh()
    window.addEventListener('online', refresh)
    window.addEventListener('offline', refresh)
    return () => {
      window.removeEventListener('online', refresh)
      window.removeEventListener('offline', refresh)
    }
  }, [])
  const [busy, setBusy] = useState<string | null>(null)
  const [incognito, setIncognito] = useState(false)
  const [adultMode, setAdultMode] = useState(false)

  useEffect(() => {
    setIncognito(isIncognitoMode())
    return subscribeIncognitoMode(setIncognito)
  }, [])

  useEffect(() => {
    setAdultMode(isAdultModeOn())
    return subscribeAdultMode(setAdultMode)
  }, [])

  useEffect(() => {
    const onVis = () => {
      if (document.visibilityState === 'visible') void actions.refreshAll()
    }
    document.addEventListener('visibilitychange', onVis)
    window.addEventListener('focus', onVis)
    return () => {
      document.removeEventListener('visibilitychange', onVis)
      window.removeEventListener('focus', onVis)
    }
  }, [actions])

  function patch(next: Partial<DownloadUiSettings>) {
    setSettings(setDownloadSettings(next))
  }

  async function runAction(key: string, fn: () => Promise<void>) {
    if (busy) return
    setBusy(key)
    try {
      await fn()
    } catch (e) {
      toast.error(e instanceof Error ? e.message : String(e))
    } finally {
      setBusy(null)
    }
  }

  const grouped = useMemo(() => {
    const map = new Map<string, LibraryEntry[]>()
    for (const item of library) {
      if (item.isIncognito && !incognito) continue
      if (item.isAdult && !adultMode) continue
      const key = item.seriesTitle || `Media ${item.mediaId}`
      const list = map.get(key) ?? []
      list.push(item)
      map.set(key, list)
    }
    return [...map.entries()]
  }, [library, incognito, adultMode])

  const active = jobs.filter((j) => {
    if (j.status === 'completed') return false
    if (j.isIncognito && !incognito) return false
    if (j.isAdult && !adultMode) return false
    return true
  })

  const visibleLibraryBytes = useMemo(() => {
    const hidden = library
      .filter(
        (item) =>
          (item.isIncognito && !incognito) || (item.isAdult && !adultMode)
      )
      .reduce((sum, item) => sum + (item.size || 0), 0)
    if (incognito && adultMode) return usage.libraryBytes
    return Math.max(0, usage.libraryBytes - hidden)
  }, [usage.libraryBytes, library, incognito, adultMode])

  const visibleEpisodeCount = useMemo(
    () =>
      library.filter(
        (item) =>
          !(item.isIncognito && !incognito) && !(item.isAdult && !adultMode)
      ).length,
    [library, incognito, adultMode]
  )

  const visible = grouped.flatMap(([, items]) => items)
  function playSaved(item: LibraryEntry) {
    const { mediaId, episode } = item
    const progress = getWatchProgress(mediaId, episode)
    setActivePlayback({ anilistId: mediaId, episode })
    void getNative().playLibraryItem?.(item.id, {
      resumeSec: resumePosition(progress),
      isIncognito: incognito || item.isAdult || item.isIncognito,
      hasNextEpisode: Boolean(nextSavedEpisode(visible, item)),
      autoplayNext: getWatchSettings().autoplayNext
    }).catch(() => toast.error('Could not open this download.'))
  }

  useEffect(() => onPlayerAction(action => {
    if (action.action !== 'nextEpisode') return
    const next = nextSavedEpisode(visible, { mediaId: action.anilistId, episode: action.episode })
    if (next) {
      consumePendingPlayerAction()
      playSaved(next)
    }
  }), [visible])

  if (!started) return <p role="status" className="text-meta py-6">Checking downloads…</p>

  return (
    <>
      <Link href="/app/settings/" className="inline-flex min-h-11 items-center gap-1 text-sm text-muted-foreground">
        <ChevronLeft className="size-4" /> Settings
      </Link>
      <PageHeader
        title="Downloads"
        action={native.isApp && usage.freeBytes > 0 ? (
          <span className="text-meta pt-1">{formatBytes(usage.freeBytes)} free</span>
        ) : null}
        description={incognito ? 'Incognito downloads are visible in this session.' : undefined}
      />

      {!native.isApp ? (
        <p className="mb-5 text-meta">Save and watch episodes offline in the iOS app.</p>
      ) : null}

      <div className="space-y-6">
        {offline && <p role="status" className="text-sm text-muted-foreground">Offline · Play saved episodes below.</p>}
        {active.length > 0 && !offline ? (
          <SettingsGroup title="Queue">
            {active.map((job) => {
              const resume = job.status === 'paused' || job.status === 'failed'
              const control = job.status === 'failed' ? 'Retry' : resume ? 'Resume' : 'Pause'
              const ControlIcon = job.status === 'failed' ? RotateCw : resume ? Play : Pause
              const label = `${job.seriesTitle} · Episode ${job.episode}`
              return (
                <div key={job.id} className="space-y-2 border-t border-border/60 py-3 first:border-t-0">
                  <div className="flex items-center gap-2">
                    {job.poster ? (
                      <img src={job.poster} alt="" className="h-14 w-10 shrink-0 rounded-md object-cover" />
                    ) : null}
                    <div className="min-w-0 flex-1">
                      <h3 className="break-words text-[15px] font-semibold">{label}</h3>
                      <p className="text-meta break-words">{statusLabel(job.status)} · {jobSourceLabel(job)}</p>
                      <p className="text-meta tabular-nums">{formatJobProgress(job)}</p>
                    </div>
                    <Button
                      size="icon"
                      variant="secondary"
                      className="size-11 rounded-full"
                      aria-label={`${control} ${label}`}
                      disabled={!!busy}
                      onClick={() => void runAction(job.id, () =>
                        resume ? actions.resumeDownload(job.id) : actions.pauseDownload(job.id)
                      )}
                    >
                      <ControlIcon className="size-4" />
                    </Button>
                    <Button
                      size="icon"
                      variant="ghost"
                      className="size-11"
                      aria-label={`Cancel download of ${label}`}
                      disabled={!!busy}
                      onClick={() => {
                        if (window.confirm(`Cancel download of ${label}?`)) {
                          void runAction(job.id, () => actions.cancelDownload(job.id))
                        }
                      }}
                    >
                      <X className="size-4" />
                    </Button>
                  </div>
                  <progress
                    className="block h-1 w-full overflow-hidden rounded-full accent-[var(--primary)]"
                    aria-label={label}
                    value={Math.min(1, Math.max(0, job.progress))}
                    max={1}
                  />
                  {job.error ? <p className="break-words text-sm text-destructive">{job.error}</p> : null}
                </div>
              )
            })}
          </SettingsGroup>
        ) : null}

        <SettingsGroup
          title="Saved on device"
          description={
            grouped.length
              ? `${visibleEpisodeCount} episode${visibleEpisodeCount === 1 ? '' : 's'} · ${formatBytes(visibleLibraryBytes)}`
              : undefined
          }
        >
          {grouped.length === 0 ? (
            <div className="space-y-1 text-sm text-muted-foreground">
              <p>Choose Download on a series to save episodes here.</p>
              <Link href="/app/search/" className="inline-flex min-h-11 items-center text-primary">
                Browse anime
              </Link>
            </div>
          ) : (
            grouped.map(([title, items]) => (
              <LibraryShow
                key={title}
                title={title}
                items={items}
                busy={busy}
                onPlay={(id) => {
                  const item = items.find(entry => entry.id === id)
                  if (item) playSaved(item)
                }}
                onDelete={(ids) => {
                  const target = ids.length === 1 ? 'this episode' : `all ${ids.length} episodes`
                  if (!window.confirm(`Delete ${target} of ${title} from this device?`)) return
                  void runAction(`delete:${ids.join(',')}`, () => actions.deleteLibraryItems(ids))
                }}
              />
            ))
          )}
        </SettingsGroup>

        {offline && active.length > 0 && (
          <p className="text-meta">{active.length} pending downloads. Connect to manage your queue.</p>
        )}
        <SettingsGroup
          title="Storage"
        >
          <div className="py-2.5">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <div className="text-sm font-medium">Download folder</div>
              <div className="flex shrink-0 gap-2">
                <Button
                  size="sm"
                  variant="outline"
                  disabled={!native.isApp || busy === 'folder'}
                  onClick={() => {
                    void runAction('folder', async () => {
                      await actions.pickDownloadFolder()
                      toast.success('Folder updated')
                    })
                  }}
                >
                  Change
                </Button>
                <Button
                  size="sm"
                  variant="ghost"
                  disabled={!native.isApp || busy === 'folder'}
                  onClick={() => {
                    void runAction('folder', async () => {
                      await actions.resetDownloadFolder()
                      toast.success('Folder reset')
                    })
                  }}
                >
                  Reset
                </Button>
              </div>
            </div>
            <p className="text-meta break-words leading-snug text-muted-foreground" title={folder}>
              {formatFolderLabel(folder)}
            </p>
          </div>
          <SettingsRow
            label="Clear cache"
            hint={`${formatBytes(usage.cacheBytes)} · Saved episodes stay on this device`}
            showSeparator
          >
            <Button
              size="sm"
              variant="secondary"
              disabled={!native.isApp || busy === 'cache'}
              onClick={() => {
                void runAction('cache', async () => {
                  await actions.clearCache()
                  toast.success('Cache cleared')
                })
              }}
            >
              Clear
            </Button>
          </SettingsRow>
        </SettingsGroup>

        <SettingsGroup
          title="Preferences"
        >
          <SettingsRow label="Wi‑Fi only" hint="Pause on cellular">
            <Switch
              checked={settings.wifiOnly}
              onCheckedChange={(v) => patch({ wifiOnly: v })}
              aria-label="Wi-Fi only downloads"
            />
          </SettingsRow>
          <SettingsRow label="Parallel downloads" showSeparator>
            <div className="flex items-center gap-2">
              <input
                type="range"
                min={1}
                max={3}
                step={1}
                value={settings.maxParallelDownloads}
                onChange={(e) => patch({ maxParallelDownloads: Number(e.target.value) })}
                className="w-24 accent-[var(--primary)]"
                aria-label="Max parallel downloads"
              />
              <span className="w-4 text-sm tabular-nums">{settings.maxParallelDownloads}</span>
            </div>
          </SettingsRow>
          <SettingsRow label="Preferred quality" hint="Use the closest available quality" showSeparator>
            <select
              value={settings.preferredQuality}
              onChange={(e) => patch({ preferredQuality: e.target.value as DownloadQuality })}
              className="h-11 rounded-lg border border-border/60 bg-background px-2.5 py-1 text-base"
              aria-label="Preferred download quality"
            >
              {QUALITIES.map((q) => (
                <option key={q} value={q}>
                  {q}
                </option>
              ))}
            </select>
          </SettingsRow>
        </SettingsGroup>
      </div>
    </>
  )
}

function LibraryShow({
  title,
  items,
  busy,
  onPlay,
  onDelete
}: {
  title: string
  items: LibraryEntry[]
  busy: string | null
  onPlay: (id: string) => void
  onDelete: (ids: string[]) => void
}) {
  const [open, setOpen] = useState(items.length <= 4)
  const poster = items.find((item) => item.poster)?.poster
  const total = items.reduce((sum, item) => sum + (item.size || 0), 0)
  const seasons = useMemo(() => {
    const map = new Map<string, LibraryEntry[]>()
    for (const item of items) {
      const key = item.seasonLabel?.trim() || 'Season 1'
      const list = map.get(key) ?? []
      list.push(item)
      map.set(key, list)
    }
    return [...map.entries()].map(([label, eps]) => ({
      label,
      eps: eps.slice().sort((a, b) => a.episode - b.episode)
    }))
  }, [items])

  return (
    <div className="border-t border-border/50 first:border-t-0">
      <div className="flex items-center gap-2 py-2.5">
        <button
          type="button"
          className="flex min-w-0 flex-1 items-center gap-3 text-left"
          onClick={() => setOpen((value) => !value)}
          aria-expanded={open}
        >
          {poster ? (
            // eslint-disable-next-line @next/next/no-img-element
            <img src={poster} alt="" className="h-14 w-10 shrink-0 rounded-md object-cover" />
          ) : (
            <div className="h-14 w-10 shrink-0 rounded-md bg-muted" />
          )}
          <div className="min-w-0 flex-1">
            <div className="truncate text-[15px] font-medium">{title}</div>
            <div className="text-meta">
              {items.length} episode{items.length === 1 ? '' : 's'} · {formatBytes(total)}
            </div>
          </div>
          <ChevronDown
            className={cn(
              'size-4 shrink-0 text-muted-foreground transition-transform',
              open && 'rotate-180'
            )}
          />
        </button>
      </div>
      {open
        ? seasons.map((season) => (
            <div key={season.label}>
              {seasons.length > 1 ? (
                <div className="pb-1 pt-1 text-[11px] font-medium uppercase tracking-wide text-muted-foreground">
                  {season.label}
                </div>
              ) : null}
              {season.eps.map((item) => {
                const deleteKey = `delete:${item.id}`
                const deleting = busy === deleteKey
                return (
                  <SettingsRow
                    key={item.id}
                    label={item.episodeTitle?.trim() ? `${item.episode} · ${item.episodeTitle}` : `Episode ${item.episode}`}
                    hint={`${formatBytes(item.size)}${
                      item.resolution ? ` · ${item.resolution}` : ''
                    }${item.sourceLabel ? ` · ${item.sourceLabel}` : ''}`}
                    showSeparator
                  >
                    <div className="flex gap-1.5">
                      <Button
                        size="icon"
                        variant="secondary"
                        className="size-11 rounded-full"
                        disabled={!!busy}
                        aria-label={`Play ${title} episode ${item.episode}`}
                        onClick={() => onPlay(item.id)}
                      >
                        <Play className="size-4 fill-current" />
                      </Button>
                      <Button
                        size="sm"
                        variant="ghost"
                        disabled={!!busy}
                        onClick={() => onDelete([item.id])}
                      >
                        {deleting ? '…' : 'Delete'}
                      </Button>
                    </div>
                  </SettingsRow>
                )
              })}
            </div>
          ))
        : null}
      {open && items.length > 1 ? (
        <div className="flex justify-end border-t border-border/40 py-2">
          <Button
            size="sm"
            variant="ghost"
            disabled={!!busy}
            onClick={() => onDelete(items.map((item) => item.id))}
          >
            Delete show
          </Button>
        </div>
      ) : null}
    </div>
  )
}

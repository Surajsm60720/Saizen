import { memo, useEffect, useMemo, useState } from 'react'
import type { DownloadJob, DownloadQuality, LibraryEntry } from '@saizen/shared'
import { useAdultMode, useDownloadSettings, useIncognitoMode } from '@/lib/app/hooks'
import { getPlaybackController } from '@/lib/app/playbackController'
import { formatBytes, formatFolderLabel, formatJobProgress, jobSourceLabel } from '@/lib/downloads/format'
import { setDownloadSettings } from '@/lib/downloads/settings'
import { useDownloadActions, useDownloadStore } from '@/lib/downloads/store'
import { activeJobs, groupLibrary, jobStatusLine, savedEpisodeLabel, type SavedShow } from '@/lib/downloads/view'
import getNative from '@/lib/native'
import { openSearch, useNav } from '@/nav/routes'
import { SplitRow } from '../SplitRow'
import {
  Button, EmptyState, Icon, IconButton, PickerRow, Row, Screen, Section, Spinner, StepperRow, Text, Thumbnail,
  ToggleRow, View, alert, confirm, toast, useTheme,
} from '@/ui'

const QUALITIES: DownloadQuality[] = ['2160p', '1080p', '720p', '480p']

const JobRow = memo(function JobRow({ job, busy, onToggle, onCancel }: {
  job: DownloadJob
  busy: boolean
  onToggle: (job: DownloadJob) => void
  onCancel: (job: DownloadJob) => void
}) {
  const label = `${job.seriesTitle} · Episode ${job.episode}`
  const action = job.status === 'failed' ? 'Retry' : job.status === 'paused' ? 'Resume' : 'Pause'
  const symbol = job.status === 'failed' ? 'arrow.clockwise' : job.status === 'paused' ? 'play.fill' : 'pause.fill'
  const detail = [jobStatusLine(job), job.status === 'failed' ? null : formatJobProgress(job), jobSourceLabel(job)].filter(Boolean).join(' · ')
  return (
    <Row title={label} subtitle={detail} subtitleLines={3} separatorInset={64}
      leading={<Thumbnail uri={job.poster} progress={Math.max(0.02, Math.min(1, job.progress))} />}
      trailing={
        <View layout={{ flexDirection: 'row', gap: 4, alignItems: 'center' }}>
          <IconButton symbol={symbol} variant="soft" size={36} disabled={busy} accessibilityLabel={`${action} ${label}`} onPress={() => onToggle(job)} />
          <IconButton symbol="xmark" variant="plain" size={36} disabled={busy} accessibilityLabel={`Cancel ${label}`} onPress={() => onCancel(job)} />
        </View>
      } />
  )
})

const ShowRows = memo(function ShowRows({ show, open, busy, adult, onToggleOpen, onPlay, onDelete, onOpenTitle }: {
  show: SavedShow
  open: boolean
  busy: boolean
  adult: boolean
  onToggleOpen: (key: string) => void
  onPlay: (item: LibraryEntry) => void
  onDelete: (show: SavedShow, items: LibraryEntry[]) => void
  onOpenTitle: (id: number) => void
}) {
  const theme = useTheme()
  const count = show.episodes.length
  const isAdult = adult && show.episodes.some(item => item.isAdult)
  return (
    <>
      <Row title={show.title} subtitle={`${count} episode${count === 1 ? '' : 's'} · ${formatBytes(show.bytes)}`} separatorInset={64}
        leading={<Thumbnail uri={show.poster} />} onPress={() => onToggleOpen(show.key)}
        trailing={<Icon symbol={open ? 'chevron.up' : 'chevron.down'} size={14} color={theme.text3} weight="semibold" />} />
      {open && show.episodes.map(item => (
        <SplitRow key={item.id} first={false} symbol="play.fill" title={savedEpisodeLabel(item)}
          subtitle={[formatBytes(item.size), item.resolution, item.sourceLabel].filter(Boolean).join(' · ')}
          accessibilityLabel={`Play ${show.title}, ${savedEpisodeLabel(item)}`} disabled={busy} onPress={() => onPlay(item)}
          accessory={<IconButton symbol="trash" variant="plain" size={40} color={theme.red} disabled={busy}
            accessibilityLabel={`Delete ${show.title} episode ${item.episode}`} onPress={() => onDelete(show, [item])} />} />
      ))}
      {open && show.mediaId > 0 && !isAdult && (
        <Row title="Open title" tone="accent" onPress={() => onOpenTitle(show.mediaId)} />
      )}
      {open && count > 1 && (
        <Row title={`Delete all ${count} episodes`} tone="destructive" disabled={busy} onPress={() => onDelete(show, show.episodes)} />
      )}
    </>
  )
})

export function Downloads() {
  const nav = useNav()
  const theme = useTheme()
  const native = getNative()
  const store = useDownloadStore()
  const actions = useDownloadActions()
  const settings = useDownloadSettings()
  const incognito = useIncognitoMode()
  const adult = useAdultMode()
  const [busy, setBusy] = useState<string | null>(null)
  const [open, setOpen] = useState<Set<string>>(() => new Set())

  useEffect(() => {
    void actions.refreshAll()
    const onForeground = () => void actions.refreshAll()
    window.addEventListener('saizen:foreground', onForeground)
    return () => window.removeEventListener('saizen:foreground', onForeground)
  }, [actions])

  const queue = useMemo(() => activeJobs(store.jobs, incognito, adult), [store.jobs, incognito, adult])
  const shows = useMemo(() => groupLibrary(store.library, incognito, adult), [store.library, incognito, adult])
  const savedCount = shows.reduce((sum, show) => sum + show.episodes.length, 0)
  const savedBytes = shows.reduce((sum, show) => sum + show.bytes, 0)

  const run = async (key: string, work: () => Promise<void>, done?: string) => {
    if (busy) return
    setBusy(key)
    try {
      await work()
      if (done) toast(done)
    } catch (e) {
      await alert('That didn’t work', e instanceof Error ? e.message : String(e))
    } finally {
      setBusy(null)
    }
  }

  const onToggleJob = (job: DownloadJob) => void run(job.id, () =>
    job.status === 'paused' || job.status === 'failed' ? actions.resumeDownload(job.id) : actions.pauseDownload(job.id))

  const onCancelJob = async (job: DownloadJob) => {
    if (!await confirm('Cancel this download?', `${job.seriesTitle}, episode ${job.episode}. What’s downloaded so far is removed.`,
      { confirmTitle: 'Cancel download', cancelTitle: 'Keep', destructive: true })) return
    await run(job.id, () => actions.cancelDownload(job.id), 'Download canceled')
  }

  const onPlay = (item: LibraryEntry) => {
    void getPlaybackController().playSaved(item).catch(() =>
      alert('Couldn’t open this episode', 'The file may have moved or been deleted. Pull down to check again.'))
  }

  const onDelete = async (show: SavedShow, items: LibraryEntry[]) => {
    const one = items.length === 1
    const title = one ? 'Delete this episode?' : `Delete all ${items.length} episodes?`
    const message = one ? `${show.title}, episode ${items[0]!.episode} will be removed from this iPhone.` :
      `Every saved episode of ${show.title} will be removed from this iPhone.`
    if (!await confirm(title, message, { confirmTitle: 'Delete', destructive: true })) return
    await run(`delete:${show.key}`, () => actions.deleteLibraryItems(items.map(item => item.id)), one ? 'Episode deleted' : 'Episodes deleted')
  }

  const toggleOpen = (key: string) => setOpen(current => {
    const next = new Set(current)
    if (next.has(key)) next.delete(key)
    else next.add(key)
    return next
  })

  const onFolder = async (id: string) => {
    if (id === 'change') await run('folder', async () => { await actions.pickDownloadFolder() }, 'Folder updated')
    if (id === 'reset' && await confirm('Use the default folder?', 'New downloads go to Saizen on this iPhone. Saved episodes stay where they are.',
      { confirmTitle: 'Use default' })) await run('folder', async () => { await actions.resetDownloadFolder() }, 'Folder reset')
  }

  const onClearCache = async () => {
    if (!await confirm('Clear the cache?', 'Saved episodes stay on this iPhone.', { confirmTitle: 'Clear', destructive: true })) return
    await run('cache', () => actions.clearCache(), 'Cache cleared')
  }

  if (!native.isApp) {
    return (
      <Screen title="Downloads" largeTitle={false}>
        <EmptyState symbol="arrow.down.circle" title="Downloads aren’t available" message="Saving episodes needs the iPhone app." />
      </Screen>
    )
  }

  if (!store.started) {
    return (
      <Screen title="Downloads" largeTitle={false}>
        <View layout={{ paddingVertical: 60, alignItems: 'center', gap: 12 }}>
          <Spinner />
          <Text variant="subhead" color={theme.text2}>Checking downloads…</Text>
        </View>
      </Screen>
    )
  }

  const header = [store.usage.freeBytes > 0 ? `${formatBytes(store.usage.freeBytes)} free` : null,
    incognito ? 'Incognito downloads show in this session.' : null].filter(Boolean).join(' · ')

  return (
    <Screen title="Downloads" largeTitle={false} onRefresh={() => void actions.refreshAll()} refreshing={store.refreshing}>
      {Boolean(header) && <Text variant="subhead" color={theme.text2} layout={{ marginHorizontal: 32, marginTop: 8, marginBottom: 14 }}>{header}</Text>}
      {queue.length > 0 && (
        <Section header={`Queue · ${queue.length}`} footer={settings.wifiOnly ? 'Downloads pause when you’re not on Wi‑Fi.' : undefined}>
          {queue.map(job => <JobRow key={job.id} job={job} busy={busy !== null} onToggle={onToggleJob} onCancel={job => void onCancelJob(job)} />)}
        </Section>
      )}
      {shows.length > 0 ? (
        <Section header={`Saved on this iPhone · ${savedCount} · ${formatBytes(savedBytes)}`}>
          {shows.map(show => (
            <ShowRows key={show.key} show={show} open={open.has(show.key) || shows.length === 1} busy={busy !== null} adult={adult}
              onToggleOpen={toggleOpen} onPlay={onPlay} onDelete={(s, items) => void onDelete(s, items)}
              onOpenTitle={id => nav.push('Anime', { id })} />
          ))}
        </Section>
      ) : queue.length === 0 ? (
        <EmptyState symbol="arrow.down.circle" title="No saved episodes"
          message={store.lastError ? 'Couldn’t read your downloads. Pull down to try again.' : 'Open a title and tap Download to watch without a connection.'}
          action={<Button title="Find something to watch" variant="tinted" onPress={() => openSearch(nav)} />} />
      ) : null}
      <Section header="Storage" footer="Clearing the cache keeps saved episodes.">
        <Row title="Download folder" subtitle={formatFolderLabel(store.folder)} disabled={busy !== null}
          trailing={busy === 'folder' ? <Spinner /> : <Icon symbol="ellipsis.circle" size={20} color={theme.accent} />}
          menu={[{ id: 'change', title: 'Choose folder', symbol: 'folder' }, { id: 'reset', title: 'Use default folder', symbol: 'arrow.counterclockwise' }]}
          onMenuSelect={id => void onFolder(id)} />
        <Row title="Clear cache" value={formatBytes(store.usage.cacheBytes)} disabled={busy !== null || store.usage.cacheBytes <= 0}
          trailing={busy === 'cache' ? <Spinner /> : undefined} onPress={() => void onClearCache()} />
      </Section>
      <Section header="Preferences" footer="Downloads use the closest quality a source offers.">
        <ToggleRow title="Wi‑Fi only" subtitle="Pause on cellular" value={settings.wifiOnly}
          onValueChange={wifiOnly => setDownloadSettings({ wifiOnly })} />
        <StepperRow title="At the same time" value={settings.maxParallelDownloads} min={1} max={3}
          format={value => String(value)} onValueChange={maxParallelDownloads => setDownloadSettings({ maxParallelDownloads })} />
        <PickerRow title="Preferred quality" value={settings.preferredQuality}
          options={QUALITIES.map(value => ({ value, label: value }))}
          onChange={value => setDownloadSettings({ preferredQuality: value as DownloadQuality })} />
      </Section>
    </Screen>
  )
}

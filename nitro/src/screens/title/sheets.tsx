import { useEffect, useMemo, useRef, useState } from 'react'
import type { StreamCandidate } from '@saizen/shared'
import { displayTitle, type AnimeMedia } from '@/lib/anilist'
import type { EpisodeItem } from '@/lib/app/episodes'
import { useCollections, useDownloadSettings, usePlayback } from '@/lib/app/hooks'
import {
  LIST_STATUSES, clampListProgress, deleteListEdit, loadListEdit, saveListEdit, type ListEditValues,
} from '@/lib/app/listEdit'
import { getPlaybackController, type PlaybackTitleContext } from '@/lib/app/playbackController'
import { stableOrder } from '@/lib/app/sourceOrder'
import { createCollection, saveCollections, toggleTitle, type CollectionItem } from '@/lib/watch/collections'
import { useNav, useSheetPayload } from '@/nav/routes'
import { SplitRow } from '../SplitRow'
import {
  Button, EmptyState, FieldRow, IconButton, PickerRow, Row, Section, SegmentedControl, SheetAction, SheetScreen,
  Spinner, StepperRow, Text, View, alert, confirm, toast, useTheme,
} from '@/ui'

/* ───────────── Sources ───────────── */

function candidateDetail(candidate: StreamCandidate): string {
  return [candidate.quality, candidate.kind === 'hls' ? 'HLS' : candidate.kind?.toUpperCase(), candidate.subtitle ? 'Subtitles' : null,
    candidate.incomplete ? 'Some episodes missing' : null].filter(Boolean).join(' · ')
}

export function Sources() {
  const nav = useNav()
  const theme = useTheme()
  const playback = usePlayback()
  const controller = getPlaybackController()
  const order = useRef<string[]>([])
  const episode = playback.selected
  useEffect(() => () => controller.dismissSheet(), [controller])
  const rows = useMemo(() => {
    const next = stableOrder(order.current, playback.candidates)
    order.current = next.order
    return next.rows
  }, [playback.candidates])

  const close = () => controller.dismissSheet()
  const save = async (candidate: StreamCandidate) => {
    if (!episode) return
    try {
      await controller.enqueueStreamCandidate(candidate, episode)
      toast(`Downloading episode ${episode.number}`)
    } catch (e) {
      await alert('Couldn’t start the download', e instanceof Error ? e.message : String(e))
    }
  }
  const adult = Boolean(playback.media?.isAdult)
  const count = rows.length
  const searching = playback.searching
  const progress = searching ?
    (count ? `Still checking other sources · ${count} ready` : 'Checking your sources…') :
    playback.playing ? (playback.status || 'Opening player…') :
    count ? `${playback.stopped ? 'Stopped checking' : 'Checked every source'} · ${count} ready` : ''

  return (
    <SheetScreen title={episode ? `Episode ${episode.number}` : 'Sources'} onClose={close}>
      {playback.media !== null && (
        <Text variant="subhead" color={theme.text2} numberOfLines={2} layout={{ marginHorizontal: 32, marginBottom: 10 }}>
          {[displayTitle(playback.media), episode?.title && episode.title !== `Episode ${episode.number}` ? episode.title : null].filter(Boolean).join(' · ')}
        </Text>
      )}
      {Boolean(progress) && (
        <Section footer={!searching && !playback.playing && playback.status ? playback.status : undefined}>
          <Row title={progress} leading={searching || playback.playing ? <Spinner /> : undefined}
            symbol={searching || playback.playing ? undefined : 'checkmark'} symbolBackground="#30a46c" />
          {playback.stopped && !searching && !playback.playing && episode !== null && (
            <Row title="Check other sources" symbol="arrow.clockwise" onPress={() => void controller.searchSources(episode)} />
          )}
        </Section>
      )}
      {count > 0 && (
        <Section header="Choose a source" footer={!searching ? undefined : playback.autoPlay ? 'Saizen will play the first source that works.' :
          'New sources are added at the end.'}>
          {rows.map(({ key, candidate }, index) => {
            const name = playback.moduleNames[candidate.moduleId] ?? candidate.title ?? candidate.moduleId
            const detail = candidateDetail(candidate)
            return (
              <SplitRow key={key} first={index === 0} symbol="play.fill" title={name} subtitle={detail || undefined}
                accessibilityLabel={`Play from ${name}${detail ? ', ' + detail : ''}`} disabled={playback.playing}
                onPress={() => void controller.playCandidate(candidate)}
                accessory={adult ? undefined : <IconButton symbol="arrow.down.circle" variant="plain" size={40} color={theme.accent}
                  disabled={playback.playing} accessibilityLabel={`Download from ${name}`} onPress={() => void save(candidate)} />} />
            )
          })}
        </Section>
      )}
      {!searching && !playback.playing && count === 0 && (
        <EmptyState title="No sources found" symbol="puzzlepiece.extension"
          message={playback.status || 'None of your sources had this episode. Try turning on more sources.'}
          action={<Button title="Manage sources" variant="tinted" onPress={() => { close(); nav.push('Modules', undefined) }} />} />
      )}
    </SheetScreen>
  )
}

/* ───────────── List edit ───────────── */

export type ListEditPayload = {
  media: AnimeMedia
  hint: ListEditValues | null
  connected: boolean
  onSaved: (values: ListEditValues | null) => void
}

const SCORES = [{ value: '0', label: 'No score' }, ...Array.from({ length: 10 }, (_, i) => ({ value: String(10 - i), label: String(10 - i) }))]

export function ListEdit() {
  const nav = useNav()
  const theme = useTheme()
  const { media, hint, connected, onSaved } = useSheetPayload<ListEditPayload>()
  const [values, setValues] = useState<ListEditValues | null>(hint)
  const [state, setState] = useState<{ ready: boolean; isNew: boolean; note: string; loading: boolean }>(
    { ready: false, isNew: hint === null, note: '', loading: true })
  const [saving, setSaving] = useState(false)
  const changed = useRef<Partial<ListEditValues>>({})
  const total = media.episodes ?? media.nextAiringEpisode?.episode ?? null

  useEffect(() => {
    if (!connected) return
    let active = true
    void loadListEdit(media.id, hint).then(result => {
      if (!active) return
      // Keep what was changed while the saved entry was loading.
      setValues(result.values ? { ...result.values, ...changed.current } : result.values)
      setState({ ready: result.ready, isNew: result.isNew, note: result.loadError, loading: false })
    }).catch(() => {
      if (active) setState({ ready: hint !== null, isNew: hint === null, note: 'Couldn’t load your list entry. Check your connection.', loading: false })
    })
    return () => { active = false }
  }, [media.id, connected])

  const patch = (next: Partial<ListEditValues>) => {
    changed.current = { ...changed.current, ...next }
    setValues(current => current ? { ...current, ...next } : current)
  }

  const save = async () => {
    if (!values || !state.ready || saving) return
    setSaving(true)
    try {
      const saved = await saveListEdit({ mediaId: media.id, idMal: media.idMal, totalEpisodes: media.episodes, values, isNew: state.isNew, media })
      onSaved(saved)
      toast(state.isNew ? 'Added to your list' : 'List updated')
      nav.goBack()
    } catch (e) {
      await alert('Couldn’t save', e instanceof Error ? e.message : String(e))
    } finally {
      setSaving(false)
    }
  }

  const remove = async () => {
    if (!await confirm('Remove from your list?', 'This removes the entry from your connected lists and Continue Watching.',
      { confirmTitle: 'Remove', destructive: true })) return
    setSaving(true)
    try {
      await deleteListEdit({ mediaId: media.id, idMal: media.idMal, entryId: values?.entryId })
      onSaved(null)
      toast('Removed from your list')
      nav.goBack()
    } catch (e) {
      await alert('Couldn’t remove', e instanceof Error ? e.message : String(e))
    } finally {
      setSaving(false)
    }
  }

  if (!connected) {
    return (
      <SheetScreen title="Your list" onClose={() => nav.goBack()}>
        <EmptyState symbol="person.crop.circle" title="Sign in to keep a list" message="Connect AniList or MyAnimeList to track what you watch."
          action={<Button title="Accounts" variant="tinted" onPress={() => { nav.goBack(); nav.push('Accounts') }} />} />
      </SheetScreen>
    )
  }

  const title = state.isNew ? 'Add to list' : 'Edit list entry'
  return (
    <SheetScreen title={title} onClose={() => nav.goBack()} confirmTitle={saving ? 'Saving…' : 'Save'}
      confirmDisabled={!state.ready || !values || saving} onConfirm={() => void save()}>
      <Text variant="subhead" color={theme.text2} numberOfLines={2} layout={{ marginHorizontal: 32, marginBottom: 10 }}>{displayTitle(media)}</Text>
      {state.loading && values === null ? <View layout={{ paddingVertical: 40 }}><Spinner /></View> : values === null ? (
        <EmptyState symbol="exclamationmark.triangle" title="Couldn’t load your entry" message={state.note || 'Try again in a moment.'} />
      ) : (
        <>
          <Section footer={state.note || (state.loading ? 'Checking your list…' : undefined)}>
            <PickerRow title="Status" value={values.status} options={LIST_STATUSES}
              onChange={status => patch({ status: status as ListEditValues['status'] })} />
            <PickerRow title="Score" value={String(values.score)} options={SCORES} onChange={score => patch({ score: Number(score) })} />
            <StepperRow title="Episodes watched" value={values.progress} min={0} max={total ?? 9999}
              format={value => total ? `${value} of ${total}` : String(value)}
              onValueChange={progress => patch({ progress: clampListProgress(progress, total) })} />
            <StepperRow title="Times rewatched" value={values.repeat} min={0} max={99} onValueChange={repeat => patch({ repeat })} />
          </Section>
          {!state.isNew && (
            <Section>
              <Row title="Remove from list" tone="destructive" disabled={saving || !state.ready} onPress={() => void remove()} />
            </Section>
          )}
        </>
      )}
    </SheetScreen>
  )
}

/* ───────────── Collections ───────────── */

export function Collections() {
  const nav = useNav()
  const { item } = useSheetPayload<{ item: CollectionItem }>()
  const lists = useCollections()
  const [name, setName] = useState('')

  const create = () => {
    const trimmed = name.trim()
    if (!trimmed) return
    if (lists.some(list => list.name.toLowerCase() === trimmed.toLowerCase())) {
      toast('You already have a collection with that name')
      return
    }
    const next = createCollection(lists, trimmed)
    saveCollections(toggleTitle(next, trimmed, item))
    setName('')
    toast(`Added to ${trimmed}`)
  }

  return (
    <SheetScreen title="Collections" onClose={() => nav.goBack()} onConfirm={() => nav.goBack()}>
      <Section header="New collection">
        <FieldRow align="left" placeholder="Collection name" value={name} onChange={value => setName(value.slice(0, 40))} onSubmit={create} />
        <Row title="Create and add" tone="accent" disabled={!name.trim()} onPress={create} />
      </Section>
      {lists.length > 0 ? (
        <Section header={item.title} footer="Collections are kept on this iPhone.">
          {lists.map(list => {
            const has = list.items.some(entry => entry.id === item.id)
            return (
              <Row key={list.name} title={list.name} subtitle={`${list.items.length} title${list.items.length === 1 ? '' : 's'}`} checked={has}
                onPress={() => saveCollections(toggleTitle(lists, list.name, item))} />
            )
          })}
        </Section>
      ) : (
        <EmptyState symbol="rectangle.stack" title="No collections yet" message="Name a collection above to start one with this title." />
      )}
    </SheetScreen>
  )
}

/* ───────────── Download picker ───────────── */

type PickMode = 'Choose' | 'Range' | 'All'
const PAGE = 50

export function DownloadPicker() {
  const nav = useNav()
  const theme = useTheme()
  const { context } = useSheetPayload<{ context: PlaybackTitleContext }>()
  const settings = useDownloadSettings()
  const released = useMemo(() => context.episodes.filter(ep => !ep.unreleased), [context.episodes])
  const available = useMemo(() => released.filter(ep => !context.unavailableEps.has(ep.number)), [released, context.unavailableEps])
  const first = released[0]?.number ?? 1
  const last = released[released.length - 1]?.number ?? 1
  const [mode, setMode] = useState<PickMode>('Choose')
  const [picked, setPicked] = useState<number[]>([])
  const [from, setFrom] = useState(available[0]?.number ?? first)
  const [to, setTo] = useState(Math.min(last, (available[0]?.number ?? first) + 11))
  const [shown, setShown] = useState(PAGE)

  const chosen: EpisodeItem[] = mode === 'All' ? available :
    mode === 'Range' ? available.filter(ep => ep.number >= Math.min(from, to) && ep.number <= Math.max(from, to)) :
    available.filter(ep => picked.includes(ep.number))

  const queue = () => {
    const targets = chosen
    if (!targets.length) return
    nav.goBack()
    toast(`Finding streams for ${targets.length} episode${targets.length === 1 ? '' : 's'}…`)
    void getPlaybackController().queueEpisodes(context, targets).then(result => {
      if (result.ok && !result.failed) toast(result.message || 'Downloads queued')
      else void alert(result.ok ? 'Some episodes weren’t queued' : 'Couldn’t queue downloads',
        result.message || 'No source had these episodes. Try turning on more sources.')
    })
  }

  const toggle = (n: number) => setPicked(current => current.includes(n) ? current.filter(x => x !== n) : [...current, n])
  const label = (ep: EpisodeItem) => ep.title && ep.title !== `Episode ${ep.number}` ? `${ep.number}. ${ep.title}` : `Episode ${ep.number}`
  const blockedLabel = (n: number) => context.downloadedByEp.has(n) ? 'Saved' : 'In queue'

  return (
    <SheetScreen title="Download episodes" onClose={() => nav.goBack()}
      footer={
        <View layout={{ flex: 1, gap: 10 }}>
          <Text variant="caption" color={theme.text2} layout={{ alignSelf: 'center' }}>
            {`${chosen.length} of ${available.length} chosen · ${settings.preferredQuality} preferred`}
          </Text>
          <SheetAction title={chosen.length ? `Download ${chosen.length} episode${chosen.length === 1 ? '' : 's'}` : 'Choose episodes'}
            disabled={!chosen.length} onPress={queue} />
        </View>
      }>
      <Text variant="subhead" color={theme.text2} numberOfLines={2} layout={{ marginHorizontal: 32, marginBottom: 10 }}>{displayTitle(context.media)}</Text>
      {available.length === 0 ? (
        <EmptyState symbol="checkmark.circle" title={released.length ? 'Everything is saved' : 'No episodes yet'}
          message={released.length ? 'Every released episode is saved or downloading.' : 'Check back when this title airs.'} />
      ) : (
        <>
          <View layout={{ marginHorizontal: 16, marginBottom: 14 }}>
            <SegmentedControl options={['Choose', 'Range', 'All']} value={mode} onChange={value => setMode(value as PickMode)} />
          </View>
          {mode === 'Range' && (
            <Section footer="Saved and queued episodes are skipped.">
              <StepperRow title="From episode" value={from} min={first} max={last} onValueChange={setFrom} />
              <StepperRow title="To episode" value={to} min={first} max={last} onValueChange={setTo} />
            </Section>
          )}
          {mode === 'All' && (
            <Section footer="Saved and queued episodes are skipped.">
              <Row title={`All ${available.length} available episode${available.length === 1 ? '' : 's'}`} symbol="square.stack.3d.down.right" />
            </Section>
          )}
          {mode === 'Choose' && (
            <>
              <Section footer={picked.length ? undefined : 'Tap episodes to choose them.'}>
                {released.slice(0, shown).map(ep => {
                  const blocked = context.unavailableEps.has(ep.number)
                  return (
                    <Row key={ep.number} title={label(ep)} subtitle={blocked ? blockedLabel(ep.number) : ep.meta || undefined}
                      disabled={blocked} checked={picked.includes(ep.number)} onPress={() => toggle(ep.number)} />
                  )
                })}
              </Section>
              {shown < released.length && (
                <View layout={{ marginHorizontal: 16, marginBottom: 20 }}>
                  <Button title={`Show more episodes`} variant="secondary" onPress={() => setShown(shown + PAGE)} />
                </View>
              )}
            </>
          )}
        </>
      )}
    </SheetScreen>
  )
}

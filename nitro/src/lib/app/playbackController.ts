import { displayTitle, fetchAnime, type AnimeMedia } from '@/lib/anilist'
import { fetchSkipTimes } from '@/lib/aniskip'
import { fetchAniZipEpisodes } from '@/lib/anizip/episodes'
import getNative from '@/lib/native'
import { whenBridgeReady } from '@/lib/native/ready'
import { recordContinueWatching } from '@/lib/watch/continue'
import { getWatchProgress } from '@/lib/watch/progress'
import { resumePosition, chooseSource, sourceKey } from '@/lib/watch/playback'
import { setActivePlayback, getActivePlayback } from '@/lib/watch/activePlayback'
import { getWatchSettings } from '@/lib/watch/settings'
import { getDownloadSettings } from '@/lib/downloads/settings'
import { seasonFolderLabel } from '@/lib/downloads/season'
import { isIncognitoMode } from '@/lib/privacy/incognito'
import { pickStreamForQuality } from '@/lib/downloads/resolve'
import { shouldSaveNext } from '@/lib/watch/network'
import { nextSavedEpisode } from '@/lib/watch/upNext'
import { downloadStore } from '@/lib/downloads/store'
import {
  consumePendingPlayerAction,
  onPlayerAction
} from '@/lib/watch/playerActions'
import type {
  LibraryEntry,
  NativePlayerAction,
  PlayStreamOptions,
  StreamCandidate
} from '@saizen/shared'
import {
  buildEpisodeItems,
  enrichEpisodeItems,
  isAdultMedia,
  streamMetadata,
  type EpisodeItem
} from './episodes'

export type PlaybackTitleContext = {
  media: AnimeMedia
  episodes: EpisodeItem[]
  downloadedByEp: Map<number, string>
  autoSave: boolean
  unavailableEps: Set<number>
}

export type PlaybackSnapshot = {
  media: AnimeMedia | null
  selected: EpisodeItem | null
  candidates: StreamCandidate[]
  searching: boolean
  /** Playing a source ended the search before every source was checked. */
  stopped: boolean
  playing: boolean
  status: string
  sheetOpen: boolean
  autoPlay: boolean
  moduleNames: Record<string, string>
}

type Listener = () => void

const emptySnapshot = (): PlaybackSnapshot => ({
  media: null,
  selected: null,
  candidates: [],
  searching: false,
  stopped: false,
  playing: false,
  status: '',
  sheetOpen: false,
  autoPlay: false,
  moduleNames: {}
})

function isEpisodeItem(value: unknown): value is EpisodeItem {
  return Boolean(value && typeof value === 'object' && typeof (value as EpisodeItem).number === 'number')
}

function isTitleContext(value: unknown): value is PlaybackTitleContext {
  return Boolean(value && typeof value === 'object' && (value as PlaybackTitleContext).media)
}

class PlaybackController {
  private listeners = new Set<Listener>()
  private snapshot: PlaybackSnapshot = emptySnapshot()
  private browseContext: PlaybackTitleContext | null = null
  private playingContext: PlaybackTitleContext | null = null
  private playingLibrary: LibraryEntry | null = null
  private requestId = 0
  private failedSources = new Set<string>()
  private lastSource: string | null = null
  private savingNext = false
  private started = false
  private unsubActions: (() => void) | null = null

  subscribe = (listener: Listener): (() => void) => {
    this.listeners.add(listener)
    return () => {
      this.listeners.delete(listener)
    }
  }

  getSnapshot = (): PlaybackSnapshot => this.snapshot

  private emit() {
    for (const listener of this.listeners) listener()
  }

  private patch(partial: Partial<PlaybackSnapshot>) {
    this.snapshot = { ...this.snapshot, ...partial }
    this.emit()
  }

  start() {
    if (this.started) return
    this.started = true
    const pending = consumePendingPlayerAction()
    if (pending) this.handlePlayerAction(pending)
    this.unsubActions = onPlayerAction(() => {
      const action = consumePendingPlayerAction()
      if (action) this.handlePlayerAction(action)
    })
  }

  stop() {
    this.unsubActions?.()
    this.unsubActions = null
    this.started = false
  }

  bindTitle(context: PlaybackTitleContext) {
    this.browseContext = context
    this.patch({ media: context.media })
  }

  /** Leaves the connection to whatever comes next, on slow networks above all. */
  private stopSearching() {
    if (this.snapshot.searching) void getNative().stopResolving?.().catch(() => {})
  }

  cancel() {
    this.requestId += 1
    this.stopSearching()
    this.patch({
      selected: null,
      candidates: [],
      searching: false,
      playing: false,
      status: '',
      sheetOpen: false,
      autoPlay: false
    })
  }

  dismissSheet() {
    if (this.snapshot.playing || this.playingContext || this.playingLibrary) {
      this.patch({ sheetOpen: false })
      return
    }
    this.requestId += 1
    this.stopSearching()
    this.patch({
      sheetOpen: false,
      searching: false,
      autoPlay: false,
      candidates: [],
      status: ''
    })
  }

  handlePlayerAction(action: NativePlayerAction) {
    if (action.action === 'nextEpisode' && this.playingLibrary) {
      void this.playNextSaved(action)
      return
    }
    const context = this.playingContext ?? this.browseContext
    if (!context || action.anilistId !== context.media.id) return
    if (action.action === 'nextEpisode') {
      const next = context.episodes.find((e) => e.number === action.episode + 1 && !e.unreleased)
      if (next) void this.searchSources(context, next, true)
      return
    }
    if (action.action === 'changeSource' || action.action === 'resume' || action.action === 'retrySource') {
      const current = context.episodes.find((e) => e.number === action.episode && !e.unreleased)
      const retry = action.action === 'retrySource'
      if (retry && this.lastSource) this.failedSources.add(this.lastSource)
      if (current) void this.searchSources(context, current, action.action !== 'changeSource', retry)
    }
  }

  async searchSources(ep: EpisodeItem, automatic?: boolean, retry?: boolean): Promise<void>
  async searchSources(
    context: PlaybackTitleContext,
    ep: EpisodeItem,
    automatic?: boolean,
    retry?: boolean
  ): Promise<void>
  async searchSources(
    contextOrEp: PlaybackTitleContext | EpisodeItem,
    epOrAuto?: EpisodeItem | boolean,
    automaticOrRetry?: boolean,
    retryMaybe?: boolean
  ): Promise<void> {
    let context: PlaybackTitleContext | null
    let ep: EpisodeItem
    let automatic = false
    let retry = false
    if (isTitleContext(contextOrEp) && isEpisodeItem(epOrAuto)) {
      context = contextOrEp
      ep = epOrAuto
      automatic = Boolean(automaticOrRetry)
      retry = Boolean(retryMaybe)
    } else if (isEpisodeItem(contextOrEp)) {
      context = this.browseContext
      ep = contextOrEp
      automatic = Boolean(epOrAuto)
      retry = Boolean(automaticOrRetry)
    } else {
      return
    }
    if (!context || ep.unreleased) return
    this.browseContext = context
    if (!retry) this.failedSources.clear()
    else if (this.lastSource) this.failedSources.add(this.lastSource)
    const request = ++this.requestId
    this.patch({
      media: context.media,
      selected: ep,
      sheetOpen: true,
      candidates: [],
      searching: true,
      stopped: false,
      autoPlay: automatic,
      status: `Checking streams for episode ${ep.number}…`
    })

    const media = context.media
    const query = media.title.romaji || media.title.english || displayTitle(media)

    try {
      await whenBridgeReady()
      if (request !== this.requestId) return
      const native = getNative()
      const saved = automatic && !retry && context.downloadedByEp.get(ep.number)
      if (saved && native.playLibraryItem) {
        const totalEpisodes = media.episodes ?? null
        this.playingContext = context
        this.playingLibrary = null
        setActivePlayback({
          anilistId: media.id,
          episode: ep.number,
          idMal: media.idMal,
          totalEpisodes,
          privateContent: isAdultMedia(media)
        })
        this.lastSource = null
        this.patch({ status: 'Opening saved episode…', playing: true })
        await native.playLibraryItem(saved, {
          resumeSec: resumePosition(getWatchProgress(media.id, ep.number)),
          totalEpisodes,
          isIncognito: isIncognitoMode(),
          hasNextEpisode: context.episodes.some((e) => e.number === ep.number + 1 && !e.unreleased),
          autoplayNext: getWatchSettings().autoplayNext
        })
        if (request === this.requestId) {
          recordContinueWatching(media, ep.number)
          void this.saveNextEpisode(context, ep.number)
          this.patch({ sheetOpen: false, autoPlay: false, searching: false, playing: false })
        }
        return
      }
      if (!native.isApp || !native.resolveStreams || !native.listModules) {
        this.patch({
          candidates: [],
          status: 'Sources need the iPhone app.',
          searching: false
        })
        return
      }
      const modules = await native.listModules()
      if (request !== this.requestId) return
      const names: Record<string, string> = {}
      for (const m of modules) names[m.id] = m.name
      this.patch({ moduleNames: names })
      const enabled = modules.filter((m) => m.enabled && !m.nsfw)
      if (!enabled.length) {
        this.patch({
          candidates: [],
          status: 'Add a source in Settings → Modules.',
          searching: false
        })
        return
      }
      const candidates = await native.resolveStreams({
        ...streamMetadata(media),
        title: displayTitle(media),
        anilistId: media.id,
        episode: ep.number,
        idMal: media.idMal ?? null,
        query,
        allowNsfw: false
      }, (ready) => {
        if (request !== this.requestId || !ready.length) return
        this.patch({ candidates: ready, status: 'Checking other sources…' })
        void this.maybeAutoPlay(request)
      })
      if (request !== this.requestId) return
      const list = candidates ?? []
      this.patch({
        candidates: list,
        status: list.length ? '' : 'None of your sources had this episode.',
        searching: false
      })
      await this.maybeAutoPlay(request)
    } catch (e) {
      if (request !== this.requestId) return
      this.patch({
        candidates: [],
        status: `Streams unavailable: ${e instanceof Error ? e.message : String(e)}`,
        searching: false
      })
    }
  }

  private async maybeAutoPlay(request: number) {
    if (request !== this.requestId) return
    if (!this.snapshot.autoPlay || !this.snapshot.sheetOpen || !this.snapshot.candidates.length || this.snapshot.playing) {
      return
    }
    const candidate = chooseSource(
      this.snapshot.candidates,
      this.failedSources,
      this.failedSources.size > 0 || getWatchSettings().lowData
    )
    if (!candidate && this.snapshot.searching) return
    this.patch({ autoPlay: false })
    if (candidate) await this.playCandidate(candidate)
    else this.patch({ status: 'No other source found. Choose a source to retry.' })
  }

  async playCandidate(candidate: StreamCandidate): Promise<boolean> {
    this.lastSource = sourceKey(candidate)
    const label =
      candidate.title ||
      candidate.quality ||
      this.snapshot.moduleNames[candidate.moduleId] ||
      candidate.moduleId
    const ok = await this.playWithOptions(label, {
      url: candidate.url,
      headers: candidate.headers,
      resolution: candidate.quality,
      sourceLabel: this.snapshot.moduleNames[candidate.moduleId] || candidate.title || candidate.moduleId,
      subtitle: candidate.subtitle
    })
    const media = this.playingContext?.media ?? this.browseContext?.media
    if (!ok || !media) return ok
    try {
      await getNative().recordModuleSuccess?.({
        moduleId: candidate.moduleId,
        anilistId: media.id
      })
    } catch {
      /* playback already started */
    }
    return ok
  }

  private async buildPlayStreamOptions(opts: {
    url: string
    headers?: Record<string, string>
    resolution?: string
    sourceLabel?: string
    subtitle?: string
  }): Promise<PlayStreamOptions> {
    const context = this.playingContext ?? this.browseContext
    const selected = this.snapshot.selected
    if (!context || !selected) throw new Error('No episode selected')
    const media = context.media
    const watch = getWatchSettings()
    const totalEpisodes = media.episodes ?? null
    const hasNextEpisode = context.episodes.some((e) => e.number === selected.number + 1 && !e.unreleased)

    let skipTimes = undefined as PlayStreamOptions['skipTimes']
    if (media.idMal) {
      skipTimes =
        (await Promise.race([
          fetchSkipTimes(media.idMal, selected.number, 0).catch(() => null),
          new Promise<null>((resolve) => setTimeout(() => resolve(null), 1200))
        ])) ?? undefined
    }

    setActivePlayback({
      anilistId: media.id,
      privateContent: isAdultMedia(media),
      episode: selected.number,
      idMal: media.idMal ?? null,
      totalEpisodes
    })

    return {
      url: opts.url,
      headers: opts.headers,
      playerHint: 'avplayer',
      title: `${displayTitle(media)} · Ep ${selected.number}`,
      episode: selected.number,
      anilistId: media.id,
      idMal: media.idMal ?? null,
      resolution: opts.resolution,
      sourceLabel: opts.sourceLabel,
      subtitle: opts.subtitle,
      totalEpisodes,
      hasNextEpisode,
      autoSkipOpEd: watch.autoSkipOpEd,
      gestureSeekEnabled: watch.gestureSeekEnabled,
      doubleTapSeekSec: watch.doubleTapSeekSec,
      tripleTapSeekSec: watch.tripleTapSeekSec,
      resumeSec: resumePosition(getWatchProgress(media.id, selected.number)),
      isIncognito: isIncognitoMode(),
      autoplayNext: watch.autoplayNext,
      lowData: watch.lowData,
      bufferAhead: watch.bufferAhead,
      skipTimes
    }
  }

  private async playWithOptions(
    startLabel: string,
    opts: {
      url: string
      headers?: Record<string, string>
      resolution?: string
      sourceLabel?: string
      subtitle?: string
    }
  ): Promise<boolean> {
    const context = this.browseContext
    const selected = this.snapshot.selected
    if (!context || !selected) return false
    const request = ++this.requestId
    this.playingContext = context
    this.playingLibrary = null
    this.patch({
      stopped: this.snapshot.stopped || this.snapshot.searching,
      searching: false, playing: true, status: `Starting: ${startLabel}`
    })
    try {
      const native = getNative()
      if (!native.isApp || !native.playStream) {
        throw new Error('CDN Watch requires the iOS app')
      }
      const playOpts = await this.buildPlayStreamOptions(opts)
      if (request !== this.requestId) return false
      this.patch({ status: 'Opening player…' })
      await native.playStream(playOpts)
      if (request !== this.requestId) return false
      recordContinueWatching(context.media, selected.number)
      void this.saveNextEpisode(context, selected.number)
      this.patch({ sheetOpen: false, playing: false, status: '' })
      return true
    } catch (e) {
      if (request !== this.requestId) return false
      const msg = e instanceof Error ? e.message : String(e)
      this.patch({ status: msg, playing: false })
      return false
    }
  }

  async playSaved(entry: LibraryEntry): Promise<void> {
    const native = getNative()
    if (!native.playLibraryItem) throw new Error('Downloads require the iOS app')
    this.playingLibrary = entry
    this.playingContext = null
    setActivePlayback({ anilistId: entry.mediaId, episode: entry.episode })
    const progress = getWatchProgress(entry.mediaId, entry.episode)
    const library = await this.visibleLibrary()
    await native.playLibraryItem(entry.id, {
      resumeSec: resumePosition(progress),
      isIncognito: isIncognitoMode() || Boolean(entry.isAdult) || Boolean(entry.isIncognito),
      hasNextEpisode: Boolean(nextSavedEpisode(library, entry)),
      autoplayNext: getWatchSettings().autoplayNext
    })
  }

  private async visibleLibrary(): Promise<LibraryEntry[]> {
    const snap = downloadStore.getSnapshot().library
    if (snap.length) return snap
    try {
      return (await getNative().library()) ?? []
    } catch {
      return []
    }
  }

  private async playNextSaved(action: NativePlayerAction) {
    const library = await this.visibleLibrary()
    const next = nextSavedEpisode(library, { mediaId: action.anilistId, episode: action.episode })
    if (next) await this.playSaved(next)
  }

  async resume(anilistId: number, episode: number): Promise<void> {
    await whenBridgeReady()
    const media = await fetchAnime(anilistId)
    if (!media) throw new Error('Anime not found')
    let aniZipByEp = new Map()
    try {
      const bundle = await fetchAniZipEpisodes(anilistId)
      aniZipByEp = bundle.episodes
    } catch {
      /* optional metadata */
    }
    const base = buildEpisodeItems({
      episodeCount: media.episodes,
      duration: media.duration,
      status: media.status,
      nextAiringEpisode: media.nextAiringEpisode,
      streamingEpisodes: media.streamingEpisodes
    })
    const episodes = enrichEpisodeItems(base, {
      mediaId: media.id,
      aniZipByEp,
      jikanByEp: new Map(),
      listProgress: null,
      incognito: isIncognitoMode()
    })
    const downloadedByEp = new Map<number, string>()
    const unavailableEps = new Set<number>()
    for (const item of downloadStore.getSnapshot().library) {
      if (item.mediaId !== media.id) continue
      if (item.status === 'completed' || item.progress >= 1) {
        downloadedByEp.set(item.episode, item.id)
        unavailableEps.add(item.episode)
      }
    }
    const context: PlaybackTitleContext = {
      media,
      episodes,
      downloadedByEp,
      autoSave: !isIncognitoMode() && localStorage.getItem(`saizen:auto-save:${media.id}`) === '1',
      unavailableEps
    }
    this.bindTitle(context)
    const ep = episodes.find((item) => item.number === episode) ?? episodes[0]
    if (ep) await this.searchSources(context, ep, true)
  }

  async saveNextEpisode(contextOrNumber: PlaybackTitleContext | number, maybeNumber?: number) {
    const context = typeof contextOrNumber === 'number' ? this.playingContext ?? this.browseContext : contextOrNumber
    const number = typeof contextOrNumber === 'number' ? contextOrNumber : maybeNumber
    if (!context || number == null || !context.autoSave || isIncognitoMode() || isAdultMedia(context.media) || this.savingNext) return
    const next = context.episodes.find((item) => item.number === number + 1 && !item.unreleased)
    if (!next || context.unavailableEps.has(next.number)) return
    const native = getNative()
    if (!native.storageUsage || !native.resolveStreams) return
    this.savingNext = true
    try {
      const usage = await native.storageUsage()
      if (!shouldSaveNext({
        enabled: context.autoSave,
        wifi: usage.wifiAvailable === true,
        freeBytes: usage.freeBytes,
        episode: next.number,
        blocked: context.unavailableEps
      })) return
      const candidates = await native.resolveStreams({
        ...streamMetadata(context.media),
        title: displayTitle(context.media),
        anilistId: context.media.id,
        episode: next.number,
        query: context.media.title.romaji || displayTitle(context.media),
        fast: true,
        allowNsfw: false
      })
      const candidate = pickStreamForQuality(candidates, getDownloadSettings().preferredQuality)
      if (!candidate || isIncognitoMode() || localStorage.getItem(`saizen:auto-save:${context.media.id}`) !== '1') return
      await this.enqueueStreamCandidate(candidate, next, true, context)
    } catch {
      this.patch({ status: 'Could not save the next episode. Check Downloads.' })
    } finally {
      this.savingNext = false
    }
  }

  async enqueueStreamCandidate(
    candidate: StreamCandidate,
    episode: EpisodeItem,
    autoSave = false,
    context = this.browseContext
  ) {
    if (!context) return
    const native = getNative()
    if (!native.isApp || !native.enqueueDownload) {
      throw new Error('Downloads require the iOS app')
    }
    const url = candidate.url?.trim()
    if (!url) throw new Error('Stream candidate has no url')
    await native.enqueueDownload({
      autoSave,
      source: url,
      kind: candidate.kind === 'hls' ? 'hls' : 'http',
      headers: candidate.headers,
      mediaId: context.media.id,
      episode: episode.number,
      seriesTitle: displayTitle(context.media),
      episodeTitle: episode.title,
      poster: context.media.coverImage?.large ?? context.media.coverImage?.medium ?? undefined,
      resolution: candidate.quality,
      sourceLabel: candidate.title || candidate.quality || candidate.moduleId,
      seasonLabel: seasonFolderLabel(context.media),
      isIncognito: isIncognitoMode()
    })
  }

  async queueEpisodes(targets: EpisodeItem[]): Promise<{ ok: number; failed: number; message: string }>
  async queueEpisodes(
    context: PlaybackTitleContext,
    targets: EpisodeItem[]
  ): Promise<{ ok: number; failed: number; message: string }>
  async queueEpisodes(
    contextOrTargets: PlaybackTitleContext | EpisodeItem[],
    maybeTargets?: EpisodeItem[]
  ): Promise<{ ok: number; failed: number; message: string }> {
    const context = Array.isArray(contextOrTargets) ? this.browseContext : contextOrTargets
    const targets = Array.isArray(contextOrTargets) ? contextOrTargets : maybeTargets ?? []
    if (!context || !targets.length) return { ok: 0, failed: 0, message: '' }
    const native = getNative()
    if (!native.isApp || !native.enqueueDownload) {
      return { ok: 0, failed: 0, message: 'Downloads require the iOS app with modules' }
    }
    const quality = getDownloadSettings().preferredQuality
    const query = context.media.title.romaji || context.media.title.english || displayTitle(context.media)
    const pending = targets.filter((ep) => !context.unavailableEps.has(ep.number))
    if (!pending.length) return { ok: 0, failed: 0, message: 'Episodes already saved or queued' }

    let ok = 0
    let failed = 0
    try {
      if (native.resolveStreamsBatch) {
        const batch = await native.resolveStreamsBatch({
          ...streamMetadata(context.media),
          title: displayTitle(context.media),
          anilistId: context.media.id,
          episodes: pending.map((ep) => ep.number),
          idMal: context.media.idMal ?? null,
          query,
          allowNsfw: false
        })
        const byEp = new Map(batch.map((row) => [row.episode, row.candidates]))
        for (const ep of pending) {
          const pick = pickStreamForQuality(byEp.get(ep.number) ?? [], quality)
          if (!pick) {
            failed += 1
            continue
          }
          try {
            await this.enqueueStreamCandidate(pick, ep, false, context)
            ok += 1
          } catch {
            failed += 1
          }
        }
      } else if (native.resolveStreams) {
        for (const ep of pending) {
          try {
            const candidates =
              (await native.resolveStreams({
                ...streamMetadata(context.media),
                title: displayTitle(context.media),
                anilistId: context.media.id,
                episode: ep.number,
                idMal: context.media.idMal ?? null,
                query,
                fast: true,
                allowNsfw: false
              })) ?? []
            const pick = pickStreamForQuality(candidates, quality)
            if (!pick) {
              failed += 1
              continue
            }
            await this.enqueueStreamCandidate(pick, ep, false, context)
            ok += 1
          } catch {
            failed += 1
          }
        }
      } else {
        return { ok: 0, failed: 0, message: 'Downloads require stream modules' }
      }
    } catch (e) {
      return { ok, failed, message: e instanceof Error ? e.message : String(e) }
    }

    const parts: string[] = []
    if (ok) parts.push(`Queued ${ok} episode${ok === 1 ? '' : 's'}`)
    if (failed) parts.push(`${failed} episode${failed === 1 ? '' : 's'} had no stream`)
    return { ok, failed, message: parts.join('. ') }
  }
}

let controller: PlaybackController | null = null

export function getPlaybackController(): PlaybackController {
  if (!controller) controller = new PlaybackController()
  return controller
}

export function resetPlaybackControllerForTests() {
  controller?.stop()
  controller = null
}

export { getActivePlayback }

import type {
  AuthResponse,
  ClientSettings,
  DownloadJob,
  EnqueueDownloadOptions,
  ExtraModuleCatalog,
  InstallModuleFromUrlOptions,
  InstallModuleOptions,
  InstalledModule,
  LibraryEntry,
  MalAuthCodeResponse,
  ModuleCatalogEntry,
  NativePlaybackProgress,
  NativePlayerAction,
  PlayStreamOptions,
  RecordModuleSuccessOptions,
  ResolveAndPlayOptions,
  ResolveStreamsBatchEntry,
  ResolveStreamsBatchOptions,
  ResolveStreamsOptions,
  SaizenNative,
  SpawnPlayerOptions,
  StorageUsage,
  StreamCandidate,
  TorrentFile
} from '@saizen/shared'
import { updateWatchProgress } from '@/lib/watch/progress'
import { getActivePlayback } from '@/lib/watch/activePlayback'
import { dispatchPlayerAction } from '@/lib/watch/playerActions'
import { getCore, getHostBindings, setHostOnline, type CoreBinding } from '@/host/install'

type Json = Record<string, unknown>

function asObject(value: unknown): Json {
  return value && typeof value === 'object' && !Array.isArray(value) ? (value as Json) : {}
}

function asArray<T>(value: unknown): T[] {
  return Array.isArray(value) ? (value as T[]) : []
}

async function invoke<T = Json>(
  core: CoreBinding,
  plugin: string,
  method: string,
  args: Json = {}
): Promise<T> {
  const raw = await core.invoke(plugin, method, JSON.stringify(args))
  if (!raw) return {} as T
  try {
    return JSON.parse(raw) as T
  } catch {
    return {} as T
  }
}

function modulesFrom(result: unknown): InstalledModule[] {
  if (Array.isArray(result)) return result as InstalledModule[]
  const obj = asObject(result)
  return asArray<InstalledModule>(obj.modules)
}

let sourceRequestId = 0
let eventsBound = false
const sourceWaiters = new Map<string, (candidates: StreamCandidate[]) => void>()
const downloadListeners = new Set<(jobs: DownloadJob[], library?: LibraryEntry[]) => void>()
const progressListeners = new Set<(progress: NativePlaybackProgress) => void>()
const actionListeners = new Set<(action: NativePlayerAction) => void>()

function bindCoreEvents(core: CoreBinding) {
  eventsBound = true
  core.setEventHandler((event, payloadJson) => {
    let payload: unknown = {}
    try {
      payload = payloadJson ? JSON.parse(payloadJson) : {}
    } catch {
      payload = {}
    }
    if (event === 'networkStatus') {
      const data = asObject(payload)
      if (typeof data.online === 'boolean') setHostOnline(data.online)
      return
    }
    if (event === 'sourcesReady') {
      const data = asObject(payload)
      const requestId = String(data.requestId ?? '')
      const waiter = sourceWaiters.get(requestId)
      if (waiter) waiter(asArray<StreamCandidate>(data.candidates))
      return
    }
    if (event === 'downloadProgress') {
      const data = asObject(payload)
      const jobs = asArray<DownloadJob>(data.jobs)
      const library = Array.isArray(data.library) ? (data.library as LibraryEntry[]) : undefined
      for (const listener of downloadListeners) listener(jobs, library)
      return
    }
    if (event === 'playbackProgress') {
      const progress = payload as NativePlaybackProgress
      const session = getActivePlayback()
      const active = session?.anilistId === Number(progress.anilistId) ? session : null
      updateWatchProgress({
        anilistId: Number(progress.anilistId),
        episode: Number(progress.episode),
        idMal: progress.idMal ?? active?.idMal ?? null,
        positionSec: Number(progress.positionSec),
        durationSec: Number(progress.durationSec),
        totalEpisodes: active?.totalEpisodes,
        privateContent: active?.privateContent
      })
      for (const listener of progressListeners) listener(progress)
      return
    }
    if (event === 'playerAction') {
      const action = payload as NativePlayerAction
      if (action?.action === 'nextEpisode' || action?.action === 'changeSource' || action?.action === 'retrySource' || action?.action === 'resume') {
        dispatchPlayerAction(action)
      }
      for (const listener of actionListeners) listener(action)
    }
  })
}

/**
 * Install window.saizen over the Core contract.
 * Safe no-op when Core is absent (unit tests without a fake core).
 */
export async function installSaizenBridge(): Promise<void> {
  if (typeof window === 'undefined') return
  const core = getCore()
  if (!core) return

  bindCoreEvents(core)

  const bridge: Partial<SaizenNative> & {
    chooseSyncFolder?: () => Promise<{ connected: boolean }>
    disconnectSync?: () => Promise<void>
    syncHistory?: (data: { payload: string }) => Promise<{ connected: boolean; payload?: string }>
  } = {
    isApp: true,
    async version() {
      return '0.1.0-nitro'
    },
    async playTorrent(id, mediaId, episode) {
      const source = typeof id === 'string' ? id : ''
      const { files } = await invoke<{ files: TorrentFile[] }>(core, 'SaizenTorrent', 'playTorrent', {
        source,
        mediaId,
        episode
      })
      return files ?? []
    },
    async spawnPlayer(options: SpawnPlayerOptions) {
      await invoke(core, 'SaizenPlayer', 'spawnPlayer', options as unknown as Json)
    },
    async playStream(options: PlayStreamOptions) {
      await invoke(core, 'SaizenPlayer', 'playStream', options as unknown as Json)
    },
    async stopPlayer() {
      await invoke(core, 'SaizenPlayer', 'stopPlayer')
    },
    async runModuleDay0Spike() {
      return invoke(core, 'SaizenPlayer', 'runModuleDay0Spike') as Promise<{
        moduleId: string
        sourceName: string
        streamUrl: string
        quality?: string | null
      }>
    },
    async listModules() {
      return modulesFrom(await invoke(core, 'SaizenModules', 'listModules'))
    },
    async browseModuleCatalog() {
      const { entries } = await invoke<{ entries: ModuleCatalogEntry[] }>(core, 'SaizenModules', 'browseModuleCatalog')
      return entries ?? []
    },
    async listExtraModuleCatalogs() {
      const { catalogs } = await invoke<{ catalogs: ExtraModuleCatalog[] }>(core, 'SaizenModules', 'listExtraModuleCatalogs')
      return catalogs ?? []
    },
    async addExtraModuleCatalog(url) {
      const result = await invoke<{ catalogs: ExtraModuleCatalog[]; entries: ModuleCatalogEntry[] }>(
        core,
        'SaizenModules',
        'addExtraModuleCatalog',
        { url }
      )
      return { catalogs: result.catalogs ?? [], entries: result.entries ?? [] }
    },
    async removeExtraModuleCatalog(url) {
      const { catalogs } = await invoke<{ catalogs: ExtraModuleCatalog[] }>(
        core,
        'SaizenModules',
        'removeExtraModuleCatalog',
        { url }
      )
      return catalogs ?? []
    },
    async installModule(options: InstallModuleOptions) {
      return modulesFrom(await invoke(core, 'SaizenModules', 'installModule', options as unknown as Json))
    },
    async installModuleFromUrl(options: InstallModuleFromUrlOptions) {
      return modulesFrom(await invoke(core, 'SaizenModules', 'installModuleFromUrl', options as unknown as Json))
    },
    async testModule(options) {
      return invoke(core, 'SaizenModules', 'testModule', options as unknown as Json) as Promise<{
        ok: boolean
        message: string
        searchResults?: number
      }>
    },
    async setModuleEnabled(id, enabled) {
      await invoke(core, 'SaizenModules', 'setModuleEnabled', { id, enabled })
    },
    async reorderModules(ids) {
      return modulesFrom(await invoke(core, 'SaizenModules', 'reorderModules', { ids }))
    },
    async removeModule(id) {
      return modulesFrom(await invoke(core, 'SaizenModules', 'removeModule', { id }))
    },
    async resolveStreams(options: ResolveStreamsOptions, onReady) {
      const requestId = onReady ? String(++sourceRequestId) : undefined
      if (onReady && requestId) sourceWaiters.set(requestId, onReady)
      try {
        const { candidates } = await invoke<{ candidates: StreamCandidate[] }>(
          core,
          'SaizenModules',
          'resolveStreams',
          { ...options, requestId } as unknown as Json
        )
        return candidates ?? []
      } finally {
        if (requestId) sourceWaiters.delete(requestId)
      }
    },
    async prepareStreams(options) {
      await invoke(core, 'SaizenModules', 'prepareStreams', options as unknown as Json)
    },
    async stopPreparing() {
      await invoke(core, 'SaizenModules', 'stopPreparing')
    },
    async stopResolving() {
      await invoke(core, 'SaizenModules', 'stopResolving')
    },
    async resolveStreamsBatch(options: ResolveStreamsBatchOptions) {
      const { results } = await invoke<{ results: ResolveStreamsBatchEntry[] }>(
        core,
        'SaizenModules',
        'resolveStreamsBatch',
        options as unknown as Json
      )
      return results ?? []
    },
    async resolveAndPlay(options: ResolveAndPlayOptions) {
      const { candidate } = await invoke<{ candidate: StreamCandidate }>(
        core,
        'SaizenModules',
        'resolveAndPlay',
        options as unknown as Json
      )
      return candidate
    },
    async recordModuleSuccess(options: RecordModuleSuccessOptions) {
      await invoke(core, 'SaizenModules', 'recordModuleSuccess', options as unknown as Json)
    },
    async browseAdultHome(options) {
      const res = await invoke<{ sections: unknown[]; genres?: unknown[] }>(
        core,
        'SaizenModules',
        'browseAdultHome',
        options as unknown as Json
      )
      return {
        sections: (res.sections ?? []) as import('@saizen/shared').AdultHomeSection[],
        genres: (res.genres ?? []) as import('@saizen/shared').AdultGenre[]
      }
    },
    async searchAdult(options) {
      const { results } = await invoke<{ results: unknown[] }>(
        core,
        'SaizenModules',
        'searchAdult',
        options as unknown as Json
      )
      return { results: (results ?? []) as import('@saizen/shared').AdultSearchHit[] }
    },
    async adultExtractEpisodes(options) {
      const { episodes } = await invoke<{ episodes: unknown[] }>(
        core,
        'SaizenModules',
        'adultExtractEpisodes',
        options as unknown as Json
      )
      return { episodes: (episodes ?? []) as import('@saizen/shared').AdultEpisode[] }
    },
    async adultExtractStreams(options) {
      const { candidates } = await invoke<{ candidates: StreamCandidate[] }>(
        core,
        'SaizenModules',
        'adultExtractStreams',
        options as unknown as Json
      )
      return { candidates: candidates ?? [] }
    },
    async onPlaybackProgress(cb) {
      progressListeners.add(cb)
      return () => {
        progressListeners.delete(cb)
      }
    },
    async onPlayerAction(cb) {
      actionListeners.add(cb)
      return () => {
        actionListeners.delete(cb)
      }
    },
    async authAnilist(url, options) {
      return invoke<AuthResponse | MalAuthCodeResponse>(core, 'SaizenAuth', 'authAnilist', {
        url,
        callbackScheme: 'saizen',
        clientId: options?.clientId,
        redirectUri: options?.redirectUri
      })
    },
    async authMAL(url) {
      return invoke<MalAuthCodeResponse>(core, 'SaizenAuth', 'authMAL', {
        url,
        callbackScheme: 'saizen'
      })
    },
    async exchangeMalToken(options) {
      return invoke(core, 'SaizenAuth', 'exchangeMalToken', options as unknown as Json)
    },
    async refreshMalToken(options) {
      return invoke(core, 'SaizenAuth', 'refreshMalToken', options as unknown as Json)
    },
    async getSecureItem(key) {
      const { value } = await invoke<{ value: string | null }>(core, 'SaizenAuth', 'getSecureItem', { key })
      return value ?? null
    },
    async setSecureItem(key, value) {
      await invoke(core, 'SaizenAuth', 'setSecureItem', { key, value })
    },
    async deleteSecureItem(key) {
      await invoke(core, 'SaizenAuth', 'deleteSecureItem', { key })
    },
    async chooseSyncFolder() {
      return invoke<{ connected: boolean }>(core, 'SaizenAuth', 'chooseSyncFolder')
    },
    async disconnectSync() {
      await invoke(core, 'SaizenAuth', 'disconnectSync')
    },
    async syncHistory(data) {
      return invoke<{ connected: boolean; payload?: string }>(core, 'SaizenAuth', 'syncHistory', data)
    },
    async torrentInfo(hash) {
      return (await invoke(core, 'SaizenTorrent', 'torrentInfo', { hash })) as never
    },
    async checkAvailableSpace() {
      const { bytes } = await invoke<{ bytes: number }>(core, 'SaizenTorrent', 'checkAvailableSpace')
      return bytes ?? 0
    },
    async deleteTorrents(hashes?: string[]) {
      const ids = (hashes ?? []).map((h) => h.trim()).filter(Boolean)
      if (!ids.length) return
      await invoke(core, 'SaizenTorrent', 'deleteTorrents', { hashes: ids, ids })
    },
    async cachedTorrents() {
      const { hashes } = await invoke<{ hashes: string[] }>(core, 'SaizenTorrent', 'cachedTorrents')
      return hashes ?? []
    },
    async library() {
      const { entries } = await invoke<{ entries: LibraryEntry[] }>(core, 'SaizenTorrent', 'library')
      return entries ?? []
    },
    async updateSettings(settings: Partial<ClientSettings>) {
      await invoke(core, 'SaizenTorrent', 'updateSettings', settings as unknown as Json)
    },
    async enqueueDownload(options: EnqueueDownloadOptions) {
      return invoke<{ id: string }>(core, 'SaizenTorrent', 'enqueueDownload', options as unknown as Json)
    },
    async downloadQueue() {
      const { jobs } = await invoke<{ jobs: DownloadJob[] }>(core, 'SaizenTorrent', 'downloadQueue')
      return jobs ?? []
    },
    async onDownloadProgress(cb) {
      downloadListeners.add(cb)
      return () => {
        downloadListeners.delete(cb)
      }
    },
    async pauseDownload(id) {
      await invoke(core, 'SaizenTorrent', 'pauseDownload', { id })
    },
    async resumeDownload(id) {
      await invoke(core, 'SaizenTorrent', 'resumeDownload', { id })
    },
    async cancelDownload(id) {
      await invoke(core, 'SaizenTorrent', 'cancelDownload', { id })
    },
    async playLibraryItem(id, options) {
      await invoke(core, 'SaizenTorrent', 'playLibraryItem', { id, ...options })
    },
    async storageUsage() {
      return invoke<StorageUsage>(core, 'SaizenTorrent', 'storageUsage')
    },
    async clearCache() {
      await invoke(core, 'SaizenTorrent', 'clearCache')
    },
    async pickDownloadFolder() {
      return invoke<{ path: string }>(core, 'SaizenTorrent', 'pickDownloadFolder')
    },
    async resetDownloadFolder() {
      return invoke<{ path: string }>(core, 'SaizenTorrent', 'resetDownloadFolder')
    },
    async downloadFolder() {
      return invoke<{ path: string }>(core, 'SaizenTorrent', 'downloadFolder')
    },
    async openURL(url) {
      try {
        const u = new URL(url)
        if (u.protocol !== 'https:' && u.protocol !== 'http:') {
          throw new Error('Only http(s) URLs can be opened')
        }
        const open = getHostBindings()?.openURL
        if (open) await open(u.toString())
        else window.open(u.toString(), '_blank')
      } catch (e) {
        console.warn('[saizen] openURL rejected', url, e)
      }
    },
    async share() {},
    async getDeviceInfo() {
      return { platform: getHostBindings()?.platform ?? 'ios' }
    }
  }

  window.saizen = Object.assign({}, window.saizen, bridge)
}

export function resetBridgeEventsForTests() {
  eventsBound = false
  sourceWaiters.clear()
  downloadListeners.clear()
  progressListeners.clear()
  actionListeners.clear()
}

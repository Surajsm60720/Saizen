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

/**
 * Install window.saizen when running inside Capacitor.
 * Safe no-op on plain web — Capacitor global may be absent.
 */
export async function installSaizenBridge(): Promise<void> {
  if (typeof window === 'undefined') return

  let Capacitor: { isNativePlatform(): boolean; getPlatform(): string } | null = null
  let registerPlugin: (<T>(name: string) => T) | undefined

  try {
    const core = await import('@capacitor/core')
    Capacitor = core.Capacitor
    registerPlugin = core.registerPlugin as unknown as <T>(name: string) => T
  } catch {
    return
  }

  if (!Capacitor?.isNativePlatform() || !registerPlugin) return

  const SaizenTorrent = registerPlugin<{
    playTorrent(o: {
      source: string
      mediaId: number
      episode: number
    }): Promise<{ files: TorrentFile[] }>
    torrentInfo(o: { hash: string }): Promise<Record<string, unknown>>
    stop(): Promise<void>
    checkAvailableSpace(): Promise<{ bytes: number }>
    enqueueDownload(o: EnqueueDownloadOptions): Promise<{ id: string }>
    downloadQueue(): Promise<{ jobs: DownloadJob[] }>
    pauseDownload(o: { id: string }): Promise<void>
    resumeDownload(o: { id: string }): Promise<void>
    cancelDownload(o: { id: string }): Promise<void>
    library(): Promise<{ entries: LibraryEntry[] }>
    deleteTorrents(o: { hashes?: string[]; ids?: string[] }): Promise<void>
    cachedTorrents(): Promise<{ hashes: string[] }>
    updateSettings(o: Partial<ClientSettings>): Promise<void>
    storageUsage(): Promise<StorageUsage>
    clearCache(): Promise<void>
    pickDownloadFolder(): Promise<{ path: string }>
    resetDownloadFolder(): Promise<{ path: string }>
    downloadFolder(): Promise<{ path: string }>
    playLibraryItem(o: { id: string; resumeSec?: number; hasNextEpisode?: boolean; autoplayNext?: boolean; totalEpisodes?: number | null }): Promise<void>
    addListener(
      event: 'downloadProgress',
      cb: (p: { jobs: DownloadJob[]; library?: LibraryEntry[] }) => void
    ): Promise<{ remove: () => Promise<void> }>
  }>('SaizenTorrent')

  type PlayerPlugin = {
    spawnPlayer(o: SpawnPlayerOptions): Promise<void>
    playStream(o: PlayStreamOptions): Promise<void>
    stopPlayer(): Promise<void>
    runModuleDay0Spike?(): Promise<{
      moduleId: string
      sourceName: string
      streamUrl: string
      quality?: string | null
    }>
    addListener(
      event: 'playbackProgress',
      cb: (p: NativePlaybackProgress) => void
    ): Promise<{ remove: () => Promise<void> }>
    addListener(
      event: 'playerAction',
      cb: (p: NativePlayerAction) => void
    ): Promise<{ remove: () => Promise<void> }>
  }

  const SaizenPlayer = registerPlugin<PlayerPlugin>('SaizenPlayer')

  const SaizenAuth = registerPlugin<{
    authAnilist(o: {
      url: string
      callbackScheme?: string
      clientId?: string
      redirectUri?: string
    }): Promise<AuthResponse | MalAuthCodeResponse>
    authMAL(o: { url: string; callbackScheme?: string }): Promise<MalAuthCodeResponse>
    exchangeMalToken(o: {
      clientId: string
      code: string
      codeVerifier: string
      redirectUri: string
    }): Promise<{
      ok?: boolean
      expires_in?: number
      token_type?: string
    }>
    refreshMalToken(o: {
      clientId: string
      refreshToken: string
    }): Promise<{
      ok?: boolean
      expires_in?: number
      token_type?: string
    }>
    getSecureItem(o: { key: string }): Promise<{ value: string | null }>
    setSecureItem(o: { key: string; value: string }): Promise<void>
    deleteSecureItem(o: { key: string }): Promise<void>
  }>('SaizenAuth')

  let sourceRequestId = 0
  const SaizenModules = registerPlugin<{
    listModules(): Promise<{ modules: InstalledModule[] }>
    browseModuleCatalog(): Promise<{ entries: ModuleCatalogEntry[] }>
    listExtraModuleCatalogs(): Promise<{ catalogs: ExtraModuleCatalog[] }>
    addExtraModuleCatalog(o: { url: string }): Promise<{ catalogs: ExtraModuleCatalog[]; entries: ModuleCatalogEntry[] }>
    removeExtraModuleCatalog(o: { url: string }): Promise<{ catalogs: ExtraModuleCatalog[] }>
    installModule(o: InstallModuleOptions): Promise<{ modules: InstalledModule[] }>
    installModuleFromUrl(o: InstallModuleFromUrlOptions): Promise<{ modules: InstalledModule[] }>
    testModule(o: { id: string; query?: string; aliases?: string[]; format?: string; anilistId?: number }): Promise<{
      ok: boolean
      message: string
      searchResults?: number
    }>
    setModuleEnabled(o: { id: string; enabled: boolean }): Promise<{ ok?: boolean }>
    reorderModules(o: { ids: string[] }): Promise<{ modules: InstalledModule[] }>
    removeModule(o: { id: string }): Promise<{ modules: InstalledModule[] }>
    addListener(
      event: 'sourcesReady',
      cb: (data: { requestId: string; candidates: StreamCandidate[] }) => void
    ): Promise<{ remove: () => Promise<void> }>
    resolveStreams(o: ResolveStreamsOptions & { requestId?: string }): Promise<{ candidates: StreamCandidate[] }>
    resolveStreamsBatch(
      o: ResolveStreamsBatchOptions
    ): Promise<{ results: ResolveStreamsBatchEntry[] }>
    resolveAndPlay(o: ResolveAndPlayOptions): Promise<{ candidate: StreamCandidate }>
    recordModuleSuccess(o: RecordModuleSuccessOptions): Promise<{ ok?: boolean }>
    browseAdultHome(o: {
      moduleId: string
      allowNsfw: boolean
      railQueries?: string[]
      railTitles?: string[]
    }): Promise<{ sections: unknown[]; genres?: unknown[] }>
    searchAdult(o: {
      moduleId: string
      query: string
      allowNsfw: boolean
    }): Promise<{ results: unknown[] }>
    adultExtractEpisodes(o: {
      moduleId: string
      showUrl: string
      allowNsfw: boolean
    }): Promise<{ episodes: unknown[] }>
    adultExtractStreams(o: {
      moduleId: string
      episodeUrl: string
      allowNsfw: boolean
    }): Promise<{ candidates: StreamCandidate[] }>
  }>('SaizenModules')

  void SaizenPlayer.addListener('playbackProgress', (progress) => {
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
  }).catch(() => {})

  void SaizenPlayer.addListener('playerAction', (p) => {
    if (p?.action !== 'nextEpisode' && p?.action !== 'changeSource' && p?.action !== 'retrySource') return
    dispatchPlayerAction({
      action: p.action,
      anilistId: Number(p.anilistId),
      episode: Number(p.episode)
    })
  }).catch(() => {})

  const bridge: Partial<SaizenNative> = {
    isApp: true,
    async version() {
      return '0.1.0-ios'
    },
    async playTorrent(id, mediaId, episode) {
      const source = typeof id === 'string' ? id : ''
      const { files } = await SaizenTorrent.playTorrent({ source, mediaId, episode })
      return files
    },
    async spawnPlayer(options) {
      await SaizenPlayer.spawnPlayer(options)
    },
    async playStream(options) {
      await SaizenPlayer.playStream(options)
    },
    async stopPlayer() {
      await SaizenPlayer.stopPlayer()
    },
    async runModuleDay0Spike() {
      if (!SaizenPlayer.runModuleDay0Spike) {
        throw new Error('Day 0 spike is only available in a DEBUG iOS build')
      }
      return SaizenPlayer.runModuleDay0Spike()
    },
    async listModules() {
      const { modules } = await SaizenModules.listModules()
      return modules ?? []
    },
    async browseModuleCatalog() {
      const { entries } = await SaizenModules.browseModuleCatalog()
      return entries ?? []
    },
    async listExtraModuleCatalogs() {
      const { catalogs } = await SaizenModules.listExtraModuleCatalogs()
      return catalogs ?? []
    },
    async addExtraModuleCatalog(url) {
      const { catalogs, entries } = await SaizenModules.addExtraModuleCatalog({ url })
      return { catalogs: catalogs ?? [], entries: entries ?? [] }
    },
    async removeExtraModuleCatalog(url) {
      const { catalogs } = await SaizenModules.removeExtraModuleCatalog({ url })
      return catalogs ?? []
    },
    async installModule(options) {
      const res = await SaizenModules.installModule(options)
      const modules = Array.isArray(res?.modules)
        ? res.modules
        : Array.isArray(res)
          ? res
          : []
      return modules as InstalledModule[]
    },
    async installModuleFromUrl(options) {
      const res = await SaizenModules.installModuleFromUrl(options)
      const modules = Array.isArray(res?.modules)
        ? res.modules
        : Array.isArray(res)
          ? res
          : []
      return modules as InstalledModule[]
    },
    async testModule(options) {
      return SaizenModules.testModule(options)
    },
    async setModuleEnabled(id, enabled) {
      await SaizenModules.setModuleEnabled({ id, enabled })
    },
    async reorderModules(ids) {
      const { modules } = await SaizenModules.reorderModules({ ids })
      return modules ?? []
    },
    async removeModule(id) {
      const { modules } = await SaizenModules.removeModule({ id })
      return modules ?? []
    },
    async resolveStreams(options, onReady) {
      const requestId = onReady ? String(++sourceRequestId) : undefined
      let active = true
      const listener = onReady && requestId
        ? await SaizenModules.addListener('sourcesReady', (data) => {
            if (active && data.requestId === requestId) onReady(data.candidates)
          }).catch(() => undefined)
        : undefined
      try {
        const { candidates } = await SaizenModules.resolveStreams({ ...options, requestId })
        return candidates ?? []
      } finally {
        active = false
        await listener?.remove().catch(() => undefined)
      }
    },
    async resolveStreamsBatch(options) {
      const { results } = await SaizenModules.resolveStreamsBatch(options)
      return results ?? []
    },
    async resolveAndPlay(options) {
      const { candidate } = await SaizenModules.resolveAndPlay(options)
      return candidate
    },
    async recordModuleSuccess(options) {
      await SaizenModules.recordModuleSuccess(options)
    },
    async browseAdultHome(options) {
      const res = await SaizenModules.browseAdultHome(options)
      return {
        sections: (res.sections ?? []) as import('@saizen/shared').AdultHomeSection[],
        genres: (res.genres ?? []) as import('@saizen/shared').AdultGenre[]
      }
    },
    async searchAdult(options) {
      const { results } = await SaizenModules.searchAdult(options)
      return { results: (results ?? []) as import('@saizen/shared').AdultSearchHit[] }
    },
    async adultExtractEpisodes(options) {
      const { episodes } = await SaizenModules.adultExtractEpisodes(options)
      return { episodes: (episodes ?? []) as import('@saizen/shared').AdultEpisode[] }
    },
    async adultExtractStreams(options) {
      const { candidates } = await SaizenModules.adultExtractStreams(options)
      return { candidates: candidates ?? [] }
    },
    async onPlaybackProgress(cb) {
      const handle = await SaizenPlayer.addListener('playbackProgress', cb)
      return () => {
        void handle.remove()
      }
    },
    async onPlayerAction(cb) {
      const handle = await SaizenPlayer.addListener('playerAction', cb)
      return () => {
        void handle.remove()
      }
    },
    async authAnilist(url, options) {
      return SaizenAuth.authAnilist({
        url,
        callbackScheme: 'saizen',
        clientId: options?.clientId,
        redirectUri: options?.redirectUri
      })
    },
    async authMAL(url) {
      return SaizenAuth.authMAL({ url, callbackScheme: 'saizen' })
    },
    async exchangeMalToken(options) {
      return SaizenAuth.exchangeMalToken(options)
    },
    async refreshMalToken(options) {
      return SaizenAuth.refreshMalToken(options)
    },
    async getSecureItem(key) {
      const { value } = await SaizenAuth.getSecureItem({ key })
      return value ?? null
    },
    async setSecureItem(key, value) {
      await SaizenAuth.setSecureItem({ key, value })
    },
    async deleteSecureItem(key) {
      await SaizenAuth.deleteSecureItem({ key })
    },
    async torrentInfo(hash) {
      return (await SaizenTorrent.torrentInfo({ hash })) as never
    },
    async checkAvailableSpace() {
      const { bytes } = await SaizenTorrent.checkAvailableSpace()
      return bytes
    },
    async deleteTorrents(hashes?: string[]) {
      const ids = (hashes ?? []).map((h) => h.trim()).filter(Boolean)
      if (!ids.length) return
      await SaizenTorrent.deleteTorrents({ hashes: ids, ids })
    },
    async cachedTorrents() {
      const { hashes } = await SaizenTorrent.cachedTorrents()
      return hashes
    },
    async library() {
      const { entries } = await SaizenTorrent.library()
      return entries
    },
    async updateSettings(settings) {
      await SaizenTorrent.updateSettings(settings)
    },
    async enqueueDownload(options) {
      return SaizenTorrent.enqueueDownload(options)
    },
    async downloadQueue() {
      const { jobs } = await SaizenTorrent.downloadQueue()
      return jobs
    },
    async onDownloadProgress(cb) {
      const handle = await SaizenTorrent.addListener('downloadProgress', (p) => {
        const jobs = p.jobs ?? []
        const library = Array.isArray(p.library) ? p.library : undefined
        cb(jobs, library)
      })
      return () => {
        void handle.remove()
      }
    },
    async pauseDownload(id) {
      await SaizenTorrent.pauseDownload({ id })
    },
    async resumeDownload(id) {
      await SaizenTorrent.resumeDownload({ id })
    },
    async cancelDownload(id) {
      await SaizenTorrent.cancelDownload({ id })
    },
    async playLibraryItem(id, options) {
      await SaizenTorrent.playLibraryItem({ id, ...options })
    },
    async storageUsage() {
      return SaizenTorrent.storageUsage()
    },
    async clearCache() {
      await SaizenTorrent.clearCache()
    },
    async pickDownloadFolder() {
      return SaizenTorrent.pickDownloadFolder()
    },
    async resetDownloadFolder() {
      return SaizenTorrent.resetDownloadFolder()
    },
    async downloadFolder() {
      return SaizenTorrent.downloadFolder()
    },
    async openURL(url) {
      try {
        const u = new URL(url)
        if (u.protocol !== 'https:' && u.protocol !== 'http:') {
          throw new Error('Only http(s) URLs can be opened')
        }
        window.open(u.toString(), '_blank')
      } catch (e) {
        console.warn('[saizen] openURL rejected', url, e)
      }
    },
    async share() {},
    async getDeviceInfo() {
      return { platform: Capacitor!.getPlatform() }
    }
  }

  window.saizen = Object.assign({}, window.saizen, bridge)
}

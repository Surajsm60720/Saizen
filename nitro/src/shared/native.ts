import type {
  AdultEpisode,
  AdultGenre,
  AdultHomeSection,
  AdultSearchHit,
  ExtraModuleCatalog,
  InstallModuleFromUrlOptions,
  InstallModuleOptions,
  InstalledModule,
  ModuleCatalogEntry,
  PlayStreamOptions,
  RecordModuleSuccessOptions,
  ResolveAndPlayOptions,
  ResolveStreamsBatchEntry,
  ResolveStreamsBatchOptions,
  ResolveStreamsOptions,
  StreamCandidate
} from './stream'
import type {
  ClientSettings,
  DownloadJob,
  EnqueueDownloadOptions,
  LibraryEntry,
  PlayerHint,
  StorageUsage,
  TorrentFile,
  TorrentInfo
} from './torrent'

export interface AuthResponse {
  /** Native wrote the access token to Keychain — never returned over the bridge. */
  ok?: boolean
  expires_in: string
  token_type?: 'Bearer'
  /** OAuth `state` echoed from the authorize request. */
  state?: string
}

export interface MalAuthCodeResponse {
  code: string
  state: string
}

/** AniSkip opening/ending interval in seconds. */
export interface SkipInterval {
  start: number
  end: number
}

export interface SkipTimes {
  op?: SkipInterval
  ed?: SkipInterval
}

export interface SpawnPlayerOptions {
  url: string
  playerHint?: PlayerHint
  title?: string
  episode?: number
  /** AniList media id — required for native watch-progress events */
  anilistId?: number
  idMal?: number | null
  /** Current source resolution label (e.g. "1080p"), display-only */
  resolution?: string
  /** Short source / release title for the quality chip */
  sourceLabel?: string
  totalEpisodes?: number | null
  hasNextEpisode?: boolean
  /** From watch settings — when true, seek past OP/ED once on enter */
  autoSkipOpEd?: boolean
  gestureSeekEnabled?: boolean
  doubleTapSeekSec?: number
  tripleTapSeekSec?: number
  autoplayNext?: boolean
  resumeSec?: number
  lowData?: boolean
  bufferAhead?: boolean
  isIncognito?: boolean
  skipTimes?: SkipTimes
}

/** Emitted by SaizenPlayer `playbackProgress` (native → JS). */
export interface NativePlaybackProgress {
  anilistId: number
  episode: number
  positionSec: number
  durationSec: number
  idMal?: number | null
}

/** Emitted by SaizenPlayer `playerAction` (native → JS). */
export type NativePlayerAction =
  | { action: 'nextEpisode'; episode: number; anilistId: number }
  | { action: 'changeSource' | 'resume' | 'retrySource'; episode: number; anilistId: number }

/**
 * Native bridge contract (window.saizen), backed by Core.invoke.
 * Implement incrementally — stubs must never throw.
 */
export interface SaizenNative {
  isApp: boolean
  version(): Promise<string>
  openURL(url: string): Promise<void>
  share(data: ShareData): Promise<void>
  getDeviceInfo(): Promise<Record<string, unknown>>

  authAnilist(
    url: string,
    options?: { clientId: string; redirectUri?: string }
  ): Promise<AuthResponse | MalAuthCodeResponse>
  authMAL(url: string): Promise<MalAuthCodeResponse>
  /** Native MAL token exchange (URLSession form POST + Basic auth). Persists to Keychain. */
  exchangeMalToken?(options: {
    clientId: string
    code: string
    codeVerifier: string
    redirectUri: string
  }): Promise<{
    ok?: boolean
    expires_in?: number
    token_type?: string
  }>
  /** Native MAL refresh (same URLSession + Basic auth as code exchange). Persists to Keychain. */
  refreshMalToken?(options: {
    clientId: string
    refreshToken: string
  }): Promise<{
    ok?: boolean
    expires_in?: number
    token_type?: string
  }>
  getSecureItem?(key: string): Promise<string | null>
  setSecureItem?(key: string, value: string): Promise<void>
  deleteSecureItem?(key: string): Promise<void>

  playTorrent(
    id: string | ArrayBufferView,
    mediaId: number,
    episode: number
  ): Promise<TorrentFile[]>
  spawnPlayer(options: SpawnPlayerOptions): Promise<void>
  /** CDN HTTPS stream → native player (default hint avplayer). */
  playStream(options: PlayStreamOptions): Promise<void>
  stopPlayer(): Promise<void>
  runModuleDay0Spike?(): Promise<{
    moduleId: string
    sourceName: string
    streamUrl: string
    quality?: string | null
  }>

  /** Installed CDN stream modules (native ModuleStore). */
  listModules?(): Promise<InstalledModule[]>
  browseModuleCatalog?(): Promise<ModuleCatalogEntry[]>
  listExtraModuleCatalogs?(): Promise<ExtraModuleCatalog[]>
  addExtraModuleCatalog?(url: string): Promise<{ catalogs: ExtraModuleCatalog[]; entries: ModuleCatalogEntry[] }>
  removeExtraModuleCatalog?(url: string): Promise<ExtraModuleCatalog[]>
  installModule?(options: InstallModuleOptions): Promise<InstalledModule[]>
  installModuleFromUrl?(options: InstallModuleFromUrlOptions): Promise<InstalledModule[]>
  testModule?(options: {
    id: string
    query?: string
    /** The title's other names, so a source that lists one of them still matches. */
    aliases?: string[]
    format?: string
    anilistId?: number
  }): Promise<{
    ok: boolean
    message: string
    searchResults?: number
  }>
  setModuleEnabled?(id: string, enabled: boolean): Promise<void>
  reorderModules?(ids: string[]): Promise<InstalledModule[]>
  removeModule?(id: string): Promise<InstalledModule[]>
  /** Looks a title up on a few sources before an episode is chosen, so the scan that follows is shorter. */
  prepareStreams?(options: Omit<ResolveStreamsOptions, 'episode'>): Promise<void>
  stopPreparing?(): Promise<void>
  /** Ends the running source search. Its promise resolves with what it found so far. */
  stopResolving?(): Promise<void>
  /** Ranked CDN stream candidates from enabled modules. */
  resolveStreams?(options: ResolveStreamsOptions, onReady?: (streams: StreamCandidate[]) => void): Promise<StreamCandidate[]>
  /** Batch resolve for offline queue — one show lookup, many episodes. */
  resolveStreamsBatch?(
    options: ResolveStreamsBatchOptions
  ): Promise<ResolveStreamsBatchEntry[]>
  /** Resolve + native AVPlayer fallback; records lastGoodModule on success. */
  resolveAndPlay?(options: ResolveAndPlayOptions): Promise<StreamCandidate>
  /** After successful CDN `playStream`, record module success + lastGoodModule. */
  recordModuleSuccess?(options: RecordModuleSuccessOptions): Promise<void>

  /** Adult Mode browse — NSFW module home sections (+ optional genres). Requires allowNsfw. */
  browseAdultHome?(options: {
    moduleId: string
    allowNsfw: boolean
    /** Genre/tag/order queries fetched in the same native session (avoids N× cold starts). */
    railQueries?: string[]
    /** Optional display titles parallel to railQueries. */
    railTitles?: string[]
  }): Promise<{
    sections: AdultHomeSection[]
    genres?: AdultGenre[]
  }>
  searchAdult?(options: {
    moduleId: string
    query: string
    allowNsfw: boolean
  }): Promise<{ results: AdultSearchHit[] }>
  adultExtractEpisodes?(options: {
    moduleId: string
    showUrl: string
    allowNsfw: boolean
  }): Promise<{ episodes: AdultEpisode[] }>
  adultExtractStreams?(options: {
    moduleId: string
    episodeUrl: string
    allowNsfw: boolean
  }): Promise<{ candidates: StreamCandidate[] }>

  /** Subscribe to native player position updates. Returns unsubscribe. */
  onPlaybackProgress?(
    cb: (progress: NativePlaybackProgress) => void
  ): Promise<() => void> | (() => void)
  /** Subscribe to native player UI actions (next ep / change source). */
  onPlayerAction?(
    cb: (action: NativePlayerAction) => void
  ): Promise<() => void> | (() => void)

  torrentInfo(hash: string): Promise<TorrentInfo>
  library(): Promise<LibraryEntry[]>
  deleteTorrents(hashes?: string[]): Promise<void>
  cachedTorrents(): Promise<string[]>
  updateSettings(settings: Partial<ClientSettings>): Promise<void>
  checkAvailableSpace(): Promise<number>

  enqueueDownload?(options: EnqueueDownloadOptions): Promise<{ id: string }>
  downloadQueue?(): Promise<DownloadJob[]>
  onDownloadProgress?(
    cb: (jobs: DownloadJob[], library?: LibraryEntry[]) => void
  ): Promise<() => void> | (() => void)
  pauseDownload?(id: string): Promise<void>
  resumeDownload?(id: string): Promise<void>
  cancelDownload?(id: string): Promise<void>
  playLibraryItem?(id: string, options?: Pick<SpawnPlayerOptions, 'resumeSec' | 'isIncognito' | 'hasNextEpisode' | 'autoplayNext' | 'totalEpisodes'>): Promise<void>
  storageUsage?(): Promise<StorageUsage>
  clearCache?(): Promise<void>
  pickDownloadFolder?(): Promise<{ path: string }>
  resetDownloadFolder?(): Promise<{ path: string }>
  downloadFolder?(): Promise<{ path: string }>

  setMediaSession?(title: string, description: string, image: string): Promise<void>
}

declare global {
  interface Window {
    saizen?: Partial<SaizenNative>
  }
}

export type {
  ClientSettings,
  DownloadJob,
  EnqueueDownloadOptions,
  LibraryEntry,
  PlayerHint,
  StorageUsage,
  TorrentFile,
  TorrentInfo
}

export type {
  InstallModuleFromUrlOptions,
  InstallModuleOptions,
  InstalledModule,
  ModuleCatalogEntry,
  RecordModuleSuccessOptions,
  ResolveAndPlayOptions,
  ResolveStreamsBatchEntry,
  ResolveStreamsBatchOptions,
  ResolveStreamsOptions,
  StreamCandidate
} from './stream'

# Torrent & Libtorrent Removal Plan (A8)

Saizen now uses direct HTTPS CDN video and downloadable HLS/MP4 media exclusively. The Swift engine and NitroUI build scripts still carry leftover BitTorrent/libtorrent code and link `libtorrent.a` when present in `nitro/vendor/libtorrent-ios/`.

Because the **normal CDN download queue** (`enqueueDownload`, `downloadQueue`, `library`, `pauseDownload`, `resumeDownload`, `cancelDownload`, `playLibraryItem`, `storageUsage`, `clearCache`, `pickDownloadFolder`, `resetDownloadFolder`, `downloadFolder`, `checkAvailableSpace`, `updateSettings`) is currently exposed through the `SaizenTorrent` plugin name, removal must be phased so downloads keep working without interruption.

## Phase 1: Rename / Split the Download Bridge (Zero Downtime)
1. **Create `SaizenDownloadsPlugin`** (in `ios/App/Plugins/SaizenDownloads/` and `nitro/Modules/Core/engine/Plugins/SaizenDownloads/`) containing only the CDN download queue, library, storage, and folder methods backed by `DownloadCoordinator.shared`.
2. **Keep `SaizenTorrentPlugin` as a thin forwarding alias** for download methods for one release cycle, while rejecting `playTorrent`, `torrentInfo`, `cachedTorrents`, and `deleteTorrents` (or mapping `deleteTorrents` -> `deleteLibrary`) with a clear error: `"Direct HTTPS media only; torrents are not supported."`
3. **Switch JS callers** in `nitro/src/lib/native/bridge.ts` and `apps/web/src/lib/native/` to call `SaizenDownloads` instead of `SaizenTorrent`, and remove `playTorrent`, `torrentInfo`, `cachedTorrents`, `TorrentFile`, and torrent-specific fields from `packages/shared/src/native.ts` and `nitro/src/shared/native.ts`.

## Phase 2: Strip Libtorrent from `DownloadCoordinator` & `SaizenCore`
1. **Remove `LibtorrentEngine` usage in `DownloadCoordinator.swift`** (both `ios/App/SaizenCore/Downloads/DownloadCoordinator.swift` and `nitro/Modules/Core/engine/SaizenCore/Downloads/DownloadCoordinator.swift`):
   - Remove `private var engines: [String: LibtorrentEngine] = [:]` and `private var libraryStore: PieceStore?`.
   - Remove any `.torrent` / `magnet:` branches in `enqueue` and `pumpQueue` (already rejected by policy; remove dead code).
   - Remove `torrentPersist`, `torrentStreamedDownload`, `torrentSpeed`, `maxConns` from `SaizenDownloadSettings` (keep `Codable` decoding tolerant of old manifests by ignoring unknown keys).
2. **Delete torrent engine files**:
   - `ios/App/SaizenCore/Torrent/LibtorrentBridge.cpp`
   - `ios/App/SaizenCore/Torrent/LibtorrentBridge.h`
   - `ios/App/SaizenCore/Torrent/LibtorrentEngine.swift`
   - `ios/App/SaizenCore/Torrent/PieceStore.swift`
   - `ios/App/SaizenCore/Torrent/TorrentEngine.swift` (move `SaizenStorage` out to `SaizenCore/Downloads/SaizenStorage.swift` before deleting!)
   - Mirror the exact deletions in `nitro/Modules/Core/engine/SaizenCore/Torrent/` (including `module.modulemap`).
   - Run `bash scripts/sync-swift-into-cap.sh`.

## Phase 3: Remove Build & Info.plist Artifacts
1. **NitroUI build config**:
   - Remove `nitro/scripts/write-libtorrent-xcconfig.sh` and its invocation in `nitro/scripts/build-ipa.sh`.
   - Remove `Libtorrent.xcconfig` reference from `nitro/ios/NitroUI.xcodeproj/project.pbxproj` (keep `NitroUI.xcconfig`).
   - Remove `SAIZEN_HAS_LIBTORRENT` preprocessor macro and `libtorrent.a` / `libtry_signal.a` linker flags from both `nitro/` and `apps/mobile/`.
2. **Info.plist cleanup**:
   - Remove `_bittorrent._tcp` and `_bittorrent._udp` from `NSBonjourServices` in `nitro/ios/NitroUI/Info.plist` and `apps/mobile/ios/App/App/Info.plist`.
   - Update `NSLocalNetworkUsageDescription` to remove mention of BitTorrent peers.
3. **Scripts & vendor**:
   - Delete `scripts/build-libtorrent-ios.sh` and `ios/spike/LibtorrentSpike/`.
   - Remove `nitro/vendor/libtorrent-ios/` and `ios/vendor/libtorrent-ios/`.

## Verification Gate
- `cd nitro && source scripts/env.sh && bun run typecheck && bun test`
- `apps/macos/build.sh test`
- `bash nitro/scripts/build-ipa.sh` (without `nitro/vendor/libtorrent-ios/` present)
- Simulator & Mac download checks: enqueue MP4 + HLS, pause, quit, reopen, resume, complete, play offline, clear cache, delete.

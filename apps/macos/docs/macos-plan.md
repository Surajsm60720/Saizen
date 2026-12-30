# Saizen for Mac

See the [parity audit](macos-parity.md) for current coverage and the [Mac README](../README.md) for build and sync instructions. The milestones below describe the intended behavior and acceptance checks.

## Starting point

Use [iOS v1.5.3](../../../README.md) as the feature baseline. The [native rewrite](../../../docs/saizen-native-rewrite-plan.md) was deferred. The [CDN design](../../../docs/superpowers/specs/2026-08-11-cdn-watch-keep-ui-design.md) describes the current split between web UI and native playback. The older torrent-first diagram in STRUCTURE.md predates this split.

The [Mac harness](../../../scripts/reliability/latency.sh) already exercises the Swift module resolver and AVPlayer. The [recorded run](../../../docs/RELIABILITY_RESULTS.md) reached a video frame for 10 distinct titles on both passes. It used a temporary module store and a muted player. The first pass took up to 16.17 seconds to find a source, with up to 11.02 more seconds to a frame. The app needs immediate feedback, cancellation and a way to switch sources.

On this Mac, Xcode 27.2 type-checked the nine module files in the harness and HLSSubtitleDiscovery, SaizenNetworkPolicy, SaizenCaptionPolicy and SaizenMediaTrackPicker without SAIZEN_BENCHMARK. ModuleStore.swift lines 330–331 warn about locking in an async context. Move the synchronous mutation into a scoped lock before adopting Swift 6 language mode. This check covered source compatibility, not app linking or playback.

## Proposed architecture

The native app lives in [apps/macos](../). It uses SwiftUI and AppKit for browsing, settings and menus, AVKit for playback and JavaScriptCore for modules. NitroUI currently ships UIKit and Android renderers. The Mac app uses the existing iOS typography, gold accent and glass navigation. Its Swift catalog and progress storage need parity checks against the TypeScript rules as both clients evolve.

- **Shared Swift** — The Mac target compiles canonical module and caption sources from `ios/App/SaizenCore` directly. Run the existing iOS copy script after editing shared files. Check both targets before release.
- **Playback** — One session owns its player, observers, subtitles and resolution task. It starts with the first verified source, preserves the latest position when switching, and ignores cancelled work. Progress is local to the Mac. Private sessions use in-memory history.
- **Accounts** — Build native tracker clients against the existing provider contracts. Share the checkpoint format between clients for the later device handoff.

## First build

See [Mac build and verification](../README.md). The current app includes tracker clients, a shared history file, download management, expanded settings and a separate adult catalog. Validate a full episode from a trusted installed module before treating the first milestone as complete.

## Delivery order

### 1. Watch one episode on the Mac

1. Verify Search → detail → Back retains the query and scroll position after resizing. Keep external module scripts isolated in JavaScriptCore.
2. Connect module listing, catalog installation, resolution and playback. Start with one enabled module. Keep real title aliases and episode selection. Show resolution status, Cancel and Retry. Use the first eligible verified candidate and keep alternatives available.
3. Present AVPlayer in a resizable window with full screen, play/pause, seek, volume, subtitles and source selection. Send progress on pause, seek, exit and periodic checkpoints. Flush the last position before closing the window.

**Done when** a fresh install can play a real HLS episode and an MP4 episode, including a subtitle track and a source requiring headers. Pause at 08:30, quit, reopen and resume within five seconds. Cancel during resolution and verify no late playback starts. Record click-to-frame time, stalls and source switches separately from the existing harness.

### 2. Make watching comfortable on a large screen

- Keep the glass navigation for Home, Search, Schedule and Modules. Add Library and Downloads when those views are ready. Keep Settings under ⌘, and Modules accessible from the source picker. Preserve Saizen’s typography, artwork, accent and glass controls. Make Continue Watching the fastest route back to video.
- Give wide windows a backdrop, series information and an episode list visible together. Keep filters beside results, preserve search state, and show the full week in Schedule. Collapse to a single column in a narrow window. Keep franchise order, characters, staff, songs, list editing, local airing times and catalog fallback.
- Add Space for play/pause, arrows for configurable seeking, F for full screen, M for mute and Esc to exit full screen. Keep shortcuts out of text fields. Add trackpad scrubbing, audio and subtitle selection, WebVTT, aspect, speed, AniSkip markers, optional auto-skip, next episode and cancellable autoplay. Keep the controls visible while paused or using a menu.
- Add Picture in Picture and test external display changes, sleep/wake and audio switching. Keep a failed source’s position when switching. Evaluate a Mac fallback decoder only with a reproducible unsupported stream.

**Done when** a keyboard-only user can find a show, switch subtitles and watch two episodes. Check narrow, laptop and external-display widths, VoiceOver, focus, reduced motion and full-screen transitions. Verify that closing the player stops audio and returns to the same episode list.

### 3. Connect accounts and make list updates reliable

Use the existing AniList and MAL flows with Mac callback handling, state validation, MAL PKCE and per-device Keychain storage. Test each account separately and together. Keep list-backed shelves, edits, deletion, refresh, ID mapping and offline retries.

The current [sync code](../../../apps/web/src/lib/auth/sync.ts) marks a completion synced when either provider succeeds. Track acknowledgements per provider before enabling two-device writes. Preserve existing local records. Reconcile old acknowledgements against remote lists before retrying. Use the existing configurable watched threshold, default 90%. Check remote progress before replaying stale writes and preserve deliberate rewatches and list edits.

**Done when** an offline completion reaches both connected trackers after reconnecting. If MAL fails after AniList succeeds, retry only MAL. Deleting a list entry clears Continue Watching and prevents a queued completion from recreating it. A cancelled login leaves the existing account intact.

### 4. Resume between devices

The current [progress store](../../../apps/web/src/lib/watch/progress.ts) uses localStorage and private session storage. [Continue Watching](../../../apps/web/src/lib/watch/continueReconcile.ts) merges episode numbers with list data. Exact position needs a second channel that both clients can use.

The first implementation uses an opt-in file in a user-selected folder, with security-scoped access and coordinated writes on both devices. Verify actual iCloud Drive propagation and bookmark restoration on the sideloaded phone. Keep the record format transport-independent for Android.

- Use an opt-in, account-scoped checkpoint keyed by canonical title and episode. Include position, duration, completion, playback session, revision and deletion state. Keep a local outbox. Send on pause, seek and exit, plus throttled updates during playback. Pull on foreground and before resume. Show pending or failed sync without blocking playback.
- Within a session, a later explicit seek wins even when it moves backward. Completion supersedes older checkpoints. Keep deletion markers so an offline device cannot resurrect a removed entry. For competing sessions, preserve the active player and offer a choice when the next resume point is ambiguous. Check duration before applying a timestamp from another cut.
- Keep tracker writes tied to local completion events. Applying a remote checkpoint must never trigger a second tracker update. Exclude Incognito and Adult history, credentials, cookies, signed URLs, scripts, downloads and local paths. Clear pending private state when leaving Incognito.

**Done when** the phone pauses at 11:42 and the Mac resumes there within five seconds after the update arrives. Repeat in reverse after seeking backward. Test offline edits, concurrent playback, account switching, deletion, rewatch and a private session. Confirm that private viewing produces no outgoing history or list updates.

### 5. Finish extensions, settings and privacy

Use the [module contract](../../../docs/MODULE_CONTRACT.md) for extensions. Preserve catalog and custom HTTPS installs, extra catalogs, enable/disable, ordering, updates, removal, health, last-good selection and isolated network sessions. Keep script execution in JavaScriptCore. Give users a review screen for importing a list of module IDs and catalog URLs. Require local approval before installing code.

Keep the Adult master switch, separate browsing and search, explicit module opt-in and existing Incognito transitions. Check that disabled content disappears from search, history, menus and cached views. Keep private sessions local and preserve intentionally saved downloads.

Offer optional sync for playback preferences such as the watched threshold, auto-skip, autoplay, speed and caption defaults. Keep keyboard bindings, appearance, network limits, preferred quality, storage and privacy switches device-local by default.

**Done when** the same module catalog works on both devices, a broken module can be disabled during recovery, and an imported configuration cannot silently enable a script or change privacy settings.

### 6. Save and watch offline

Separate folder selection and notifications from [DownloadCoordinator](../../../ios/App/SaizenCore/Downloads/DownloadCoordinator.swift). Reuse batch resolution, queue state and validation where supported. Test Mac HLS persistence early. Use a Mac folder picker and persistent access for an approved external folder. Show queue progress in the window and Dock. Handle a disconnected drive, full disk, interrupted downloads and a revoked folder.

Keep pause, resume, cancel, batch Save, quality selection, offline playback, storage usage and cache cleanup. Use direct CDN video and HLS for streaming and downloads. Reject magnet links and torrent files.

**Done when** a batch survives a relaunch and an episode plays with networking disabled. Verify that removing partial files preserves completed media. Check both the default library and an external drive.

## Release checks

Start with a locally signed Mac build. Run the existing [reliability checks](../../../docs/RELIABILITY_RESULTS.md), exercise the real Mac window and repeat the affected iPhone flows after shared changes. Check packaged assets, OAuth callbacks, module isolation, private browsing and logs for credentials or signed URLs. Keep Mac packaging separate from the IPA pipeline.

Before sharing a build, decide the minimum macOS version, supported architectures and distribution method. Track these separately from the personal build. A shared private cloud container would require a separate signing and entitlement check.

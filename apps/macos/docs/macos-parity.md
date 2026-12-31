# Saizen Mac parity audit

Baseline is the iOS v1.5.3 web routes under `apps/web/src/app`, their components and the Swift plugins in `ios/App/Plugins`. The Mac implementations live in [Sources](../Sources). This is a coverage map. A feature listed here still needs the real-device checks below.

| iOS route or surface | Mac implementation | Remaining work |
| --- | --- | --- |
| Home | Hero controls, Continue Watching from both trackers, session history, collections, Watching, Trending, Popular this season, Top rated, View more | Personalized genre shelves, franchise continuation, cached Home and list-only recommendations |
| Search | Title, multi-genre, year, season, format, status, sort, membership, chips, reset, pagination and saved queries and filters | Match iOS list filtering across pages, handle fallback filters before pagination |
| Schedule | Monday through Sunday, per-day totals, current season, My list, refresh, earlier today and Up next | Verify live schedule data across a week boundary and time zone changes |
| Anime | Synopsis, episode thumbnails and names, range selection, progress, source picker, watched state, collections, edit list, Save and Save next | Episode availability and offline detail cache, full franchise traversal and release ordering |
| Character, staff, manga | Formatted biographies with facts and outside links lifted out, partial birthdays, staff occupation and years active, spoiler controls, anime and manga credits with counts and Load more, voice roles, source material, creators and related titles | Richer source details |
| Theme tracks | Openings and endings with copy actions using the MAL catalog | AnimeThemes metadata and alternate provider lookup |
| Player | AVKit, source switching, retry, speed, fit/fill, audio, embedded and sidecar captions, gesture seek, AniSkip, countdown, local history | Custom transport chrome, timeline markers, stall recovery, source-specific caption selection and fallback decoder |
| Settings, appearance, changelog | In-window settings, accent presets, custom picker, sliders, glass, reset, playback controls, accounts, history sync and release notes | Exact glass behavior and automatic changelog updates |
| Modules | Installed, Browse, Health, filters, test, enable, reorder, update, remove, catalog URLs, batch installation and individual script URLs | Provider diagnostics, module-specific catalog controls and richer health details |
| Adult home, search, settings, title and modules | Separate gated browser, primary module, genre and title search, episode play and save, separate modules and Saizen catalog installation | Catalog-specific rails, multi-tag filtering and source selection |
| Downloads and client | Direct CDN video and HLS queue, batch save, pause, resume, retry, cancel, removal, storage, folder selection and local playback | Queue restoration across quit, seasonal grouping, offline metadata and subtitles |
| AniList and MAL | Native browser sessions, Keychain, list reads and edits, deletion, progress updates and per-provider retry | Verify both providers with real accounts, Conflict handling for manual list changes |
| Device sync | Coordinated JSON file, opt-in folder selection, latest per-title positions, completion and removal markers | Test folder access, propagation, offline conflicts and resume on an actual pair of devices |

## Verification

- Run `apps/macos/build.sh test` for local tests. Use the UI scheme in the [Mac README](../README.md) for native click-through coverage. Set `SAIZEN_LIVE_CHECKS=1` to include live catalog, title and fallback requests. Run the iOS web build, Capacitor copy and Xcode build after changes to shared code.
- Check that a fresh install can select a trusted module, play a full episode, switch sources, pause and resume, including after a cold launch. Check full screen, Picture in Picture, subtitles, seeking, cancellation, a failed stream and a stalled network.
- Confirm account cancellation, sign-in, sign-out, edits, deletions and retries for each provider. Verify that private sessions stay out of both trackers and shared history.
- On a phone and Mac, select the same dedicated iCloud Drive folder. Pause at 11:42, sync, switch devices, seek backward and repeat in reverse. Test a stale device, removed entry and revoked folder access.
- Save an episode, pause and resume the transfer, relaunch, disconnect networking and play the local file. Verify completed downloads and unrelated files survive cache cleanup.

## 1.0.0 candidate checks

The local run on macOS 27.3 with Xcode 27.2 passed 18 XCTest cases with live catalog requests and the loopback fixture enabled. The tests exercised filtered search, metadata, local playback, failure recovery, resume, isolation of private search, module contracts, OAuth callback validation and simulated history exchange. The queue downloaded the sample, rejected a duplicate, paused, resumed, preserved the completed video through cache cleanup and played it from disk. The independent download harness passed 15 validation checks and 27 transfer cases. The web progress and episode tests passed 15 cases. The iOS companion build includes the native and web sync hooks.

An earlier queue run timed out after eight seconds. The test now waits for the transfer to start before pausing and allows up to 30 seconds for the background session. Three consecutive full runs passed all 18 tests. The locally signed universal app passed strict signature verification and includes both arm64 and x86_64. Runtime checks used Apple silicon. The shared download validator still emits AVFoundation deprecation warnings.

The layout checks rendered Home, Search, Downloads, Appearance, Playback and Device sync at 720 × 540 and 1180 × 800 points. The larger layout exposed an 850-point width limit on Downloads. The root view now fills the window and the repeated checks passed.

Xcode reported that this session lacked authorization to perform UI testing actions. The native click-through test, real account writes and a live iCloud Drive handoff between a phone and a Mac remain open. The checks above cover the local build candidate. The 1.0.0 release requires the remaining parity work and device checks.

## 1.0.1 development checks

The 1.0.1 build passed 23 XCTest cases, including live character and voice-actor data, list reconciliation, both AniList request modes, local download pause and resume, and offline playback. The Mac uses an app-managed HTTP session after a background task stalled before the first request. HLS still uses Apple's asset download session. The build passed strict code signature verification. The local AniList credential was provisioned through standard input and stored in Keychain. The sign-in screen opens the browser directly.

Live account authorization, click-through coverage and two-device sync still need verification. The project is a development build.

## iOS look on Mac (development, not released)

Shared tokens and components in [Design.swift](../Sources/Design.swift) follow NitroUI's `tokens.ts`: background `#0a0a0b`, grouped cells `#1c1c1e` with continuous corners, the system font for UI text, Quando only for display titles over artwork and the wordmark, a bold 22-point section header with a quiet trailing action, light rows with hairlines, neutral chips and the accent only on the main action and selection.

| Screen | Change | Verified |
| --- | --- | --- |
| Title detail | Full-bleed hero, centred display title, metadata, Watch with source, save, collections and list actions, Episodes / About / Relations segmented control, episode rows with thumbnails, Information facts, songs, cast rails, watch order and source material | Rendered with Frieren (154587) at 720 × 540, 1180 × 800 and 1180 × 2000 on all three tabs |
| Character, voice actor, staff | Centred portrait, kind and role line, native name, Details group, About with Read more, Links, voice actors, voice roles and credits | Rendered for Frieren (176754), Atsumi Tanezaki (112215) and director Keiichirou Saitou; back from the voice actor returns to the character, then to the title |
| Home | Hero with centred title, Watch and Details, page dots, wide Continue Watching cards, poster rails with View more | Rendered with live trending data; UI test screenshot of the running app |
| Search | Capsule field, round filter button, accent chips, Results header, empty and error states | Rendered with sample data |
| Schedule | Wrapping day chips with counts, Today, refresh, My list or Current season, Coming up and Earlier today rows | Rendered live; the test account's list mode had no entries, so list rows were checked on title detail, which uses the same row |
| Settings | Sidebar on a grouped cell, inset grouped Playback, Appearance, Accounts, Device sync, Privacy and Changelog panes | Rendered Playback, Appearance and Device sync |
| Modules | Large title, search, filter popover (enabled only, working only, stream type by contains, quality), language chips, Installed / Browse / Health. Browse lists English sources that passed the library's daily check first without hiding the rest, shows language, stream type, quality and health in words, and installs only the sources the person selected after one confirmation that names them. Installed: switch, priority, Edit mode to reorder and remove, a Test button on every source, Test all with Stop, a result line that names the step that failed, menu to update, move and remove. Add from URL and Extra catalogs sheets (add, list, remove; adult adds the Saizen catalog) | Rendered at 720 × 540, 1180 × 800 and 1180 × 1600 with the live catalog |
| Source picker | Episode artwork, name and summary; sources appear as each is verified, new ones are appended so rows never move, the first preferred source is chosen once and kept, progress line while others are checked, ↑ ↓ to choose, Return to play, ⌘S to save; the lookup is cancelled when the sheet closes; no-source and failure states link to Modules | Rendered (no enabled sources in the test sandbox, so the streaming list was checked in code, not on screen) |
| Save episodes, list editor, collections | Save episodes: Choose / Range / All, episode names, saved and queued episodes disabled, ⌘A, count and quality. List editor: Status, Score, Progress and Rewatched rows, Delete entry with confirmation. Collections: a sheet with New collection and checkmarked rows instead of a menu | Rendered |
| Downloads | Free space, offline notice, lookup status with Cancel, Queue with progress, size, speed, pause, resume, retry, cancel with confirmation and Pause all, saved episodes grouped by title with play, delete and Delete show confirmations, Storage (folder, saved, cache with Clear), Preferences | Rendered with in-memory fixtures and empty |
| Adult | Same header, search field, tag chips, poster grids, title page with Play episode 1 and episode rows with Save and Play, Choose a source empty state; still a separate catalog, history and search | Rendered (empty state; no adult source in the test sandbox) |
| Player | Custom controls over an AVPlayerLayer: close, title, back and forward 10 seconds, play and pause, timeline with opening and ending ranges, source, quality, speed, audio, subtitles (files and tracks in the video), Picture in Picture, fill, full screen, next episode, Skip opening or ending, autoplay countdown. Controls hide after 3 seconds of playback and stay while paused, loading, failed or hovered. Keys: Space or K, ← → J L, ↑ ↓ volume, M, F, P, S, N, C, [ ], Esc. Loading shows the source being opened; errors offer another source, Try again, Modules and Close | Finding sources, error and paused states rendered with the sample video |

Profile fixes: birthdays show only the known parts and drop impossible days; `__Height:__` lines become facts; a line of outside links becomes a Links row while links inside sentences stay as text; staff show occupation, years active, hometown and date of death when present; credits cover anime and manga, show the number loaded with a "+" while more remain (for example "25+") and load more; the profile identity includes the person kind, and results are dropped if the person changes before they arrive.

The 1.0.1 development run passed 27 XCTest cases with live checks (the loopback queue test was skipped without the fixture) and the native click-through UI test.

## `model-test` verification updates

- **Home & suggestions:** Deterministic 40-title seed ordering for `Prequels & sequels` (`Library.prioritizedSuggestionSeedIDs` + `Catalog.orderedUniqueIDs`), single suggestion reload per list edit (`Trackers.edit` suppresses the pre-write `reload` notification), and sign-out clears saved suggestions from both memory and `home-cache.json`.
- **Unaired & caught-up episodes:** `status` is requested in `Catalog.fields` (without duplicates) and normalized across AniList, MAL v2, and Jikan/Tenrai fallback. Unaired episodes remain visible with air dates but cannot be played, saved, or marked watched; caught-up airing shows disable Watch and hero Source buttons with the next air date (or `Caught up`), while finished shows and explicit episode rewatches work as before. Stale Continue Watching titles refresh online or show a short notice instead of failing silently.
- **AniList franchise batching:** `TitleInfo.loadFranchise` fetches each BFS level in one batched `id_in` request, reuses a 24-hour cache (`franchiseSavedAt`), and stops on HTTP 429 while keeping discovered titles (Attack on Titan 16498: 12 per-node → 3 batched requests; Frieren 154587: 5 → 2).
- **Modules & security:** `ModuleBrowser.healthReasonLabel` maps all 6 real `StreamResolver` outcomes (`ready`, `noMatch`, `missing`, `empty`, `unavailable`, `error`). `ModuleFetchSession` parses IPv4/IPv6 via `inet_pton` (allowing `fcdn.stream`, `fdn.example.com`, `fc2.com` while blocking loopback, ULA, link-local, and IPv4-mapped local addresses) and validates redirects before allowlisting.
- **Playback stall recovery:** `Playback.scheduleStallRecovery` no longer performs unlimited-tolerance seeks; slow loading streams are left alone, paused videos stay paused, and dead streams switch to the next candidate at the current position (proven against the local loopback fixture server).
- **Downloads & offline subtitles:** `DownloadCoordinator.loadManifest()` and `decodeRestoredJobs(from:)` share `loadDecodedManifest(from:)`, proven by a real download quit-and-reopen across two isolated `app.saizen.mac.checks` processes. Offline subtitles are saved in lasting `Application Support` (migrating legacy `Caches` files) and deleted with the episode.
- **Adult rows:** `AdultBrowser` already loads and renders all non-blocked rows from `getHomeSections()` (unchanged).
- **Checks:** `SAIZEN_LIVE_CHECKS=1 apps/macos/build.sh test` passed 59 tests (5 skipped, 0 failures; 64 executed), including `ScreenTests.testWindowLayouts` with an isolated `HomeCache` path.

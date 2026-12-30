# Saizen Mac parity audit

Baseline is the iOS v1.5.3 web routes under `apps/web/src/app`, their components and the Swift plugins in `ios/App/Plugins`. The Mac implementations live in [Sources](../Sources). This is a coverage map. A feature listed here still needs the real-device checks below.

| iOS route or surface | Mac implementation | Remaining work |
| --- | --- | --- |
| Home | Hero controls, Continue Watching from both trackers, session history, collections, Watching, Trending, Popular this season, Top rated, View more | Personalized genre shelves, franchise continuation, cached Home and list-only recommendations |
| Search | Title, multi-genre, year, season, format, status, sort, membership, chips, reset, pagination and saved queries and filters | Match iOS list filtering across pages, handle fallback filters before pagination |
| Schedule | Monday through Sunday, per-day totals, current season, My list, refresh, earlier today and Up next | Verify live schedule data across a week boundary and time zone changes |
| Anime | Synopsis, episode thumbnails and names, range selection, progress, source picker, watched state, collections, edit list, Save and Save next | Episode availability and offline detail cache, full franchise traversal and release ordering |
| Character, staff, manga | Formatted biographies, spoiler controls, linked credits and voice roles, source material, creators and related titles | Richer source details and full credit pagination |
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

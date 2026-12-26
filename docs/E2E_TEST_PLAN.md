# Saizen end-to-end test plan

This is a plan for the next engineering pass. The browser harness, native integration targets and CI jobs below are proposed work. The existing checks at the end run today. Keep cleanup and refactoring separate.

## What to test first

Start with **Home → Continue watching → choose a stream → native playback → progress → Home**. This one journey crosses the UI, catalog, middleware, bridge, player and persistence. Run the same scenario against a controlled device fixture before expanding to live providers.

1. Seed a 28-episode show in an isolated profile. Set local progress to 883 of 1,440 seconds on episode 8. Include a regular episode 8 and a special S8 with different titles. Supply one saved episode 7, an active transfer for 9, and two enabled fixture modules returning distinct qualities.
2. Check Home shows episode 8 with 10 minutes left. Tap the title and check the regular episode, previous saved item and active transfer. Return to the same scroll position, then tap the play icon. Verify a single resolution request for the correct title and episode.
3. Delay one provider and choose the second stream. Inspect the sanitized bridge call for episode, quality, headers, subtitle reference and next-episode flag. Verify the selected stream opens once. On a phone, observe the first frame, audio, captions, scrubbing and dismissal. Record actual start time separately from the episode selection. The current bridge does not promise a seek to the last second.
4. Send progress below and then across the configured completion threshold. Verify one logical completion per connected account, Continue watching advances, and a relaunch keeps the result. Complete the last episode remotely and confirm it disappears locally after sync.
5. Repeat with no sources, a delayed result after changing episodes, and Incognito. Verify retry or module management is reachable, a stale result never wins, and private activity makes no list writes or persistent history changes.

## Boundaries and environments

There is no separately deployed first-party application server in this checkout. The static Next.js UI talks to external APIs and on-device services. Treat the TypeScript adapters, Capacitor boundary and Swift/C++ services as separate test targets.

| Layer | Proposed runner and fixtures | Evidence |
| --- | --- | --- |
| Web UI | Playwright against the static export in Chromium and WebKit, fresh storage per case. Intercept provider responses and supply a typed window.saizen fixture before the app loads. Fail unexpected network calls. | Route, accessible control states, requested IDs, action counts, screenshots and browser errors. |
| Middleware | Node tests for catalog routing, mappings, list reconciliation and download selection. Use a controlled clock, recorded public response shapes and synthetic errors. | Input and output contract, retries, cache invalidation, late-response ordering and write counts. |
| Native services | Swift tests plus integration coverage through the four Capacitor plugins. Use an isolated sandbox, a controlled HTTPS module catalog, owned short HLS/MP4/WebVTT assets and a local small test torrent. | Plugin payload and callback parity with packages/shared/src, file sizes, queue state, range response bytes and teardown. |
| Real app | Signed development build on a physical iPhone using XCUITest for accessible controls, with manual checks for video, audio, system sheets, lock screen, VoiceOver and interruptions. | Device model, iOS version, app revision, sanitized event sequence and pass/fail by case. |
| External providers | Separate opt-in smoke run with dedicated AniList/MAL test accounts, test entries and bounded request counts. | Provider availability, successful read-back and restoration of the original test entries. Distinguish blocked provider checks from passes. |

The current vendored libtorrent archive targets arm64 iOS devices. A successful unsigned build verifies compilation and linking. It cannot establish player, Keychain, background download or simulator behavior.

## Coverage matrix

P0 failures block release. P1 covers compatibility and secondary flows. Promote any data loss, privacy leak, persistent crash or incorrect episode to P0.

| ID | Flow and failure injection | Required outcome |
| --- | --- | --- |
| P0-01 | Cold launch, direct URLs, delayed bridge, app foreground, WebView process restart, missing plugin | Assets load from the Capacitor export, plugins register once, no hydration errors or duplicate listeners. Errors offer a way back. |
| P0-02 | AniList GraphQL success, outage, Jikan/MAL fallback, missing ID, both unavailable, recovery probe | Correct title and provider, no wrong-ID writes, dismissible status, offline library accessible, primary provider restored. Check cached and fresh results separately. |
| P0-03 | Module catalog install, test, enable, reorder, disable, remove. Missing script, redirect rejection, malformed result, timeout and one good provider | Only allowed enabled sources run. Normal and adult catalogs stay separate. Good candidates survive partial failure. Headers reach the chosen player. Successful module preference changes only after success. |
| P0-04 | Source sheet tap, drag, close, reopen, rapid episode changes, duplicate play taps, player failure and next episode | Selected source matches the player request. No stale results, duplicate players or stuck overlays. Back returns to the same show. Last episode offers no nonexistent next episode. |
| P0-05 | AVPlayer HLS/MP4, VLC path, embedded tracks, sidecar WebVTT, hard subtitles, Off, malformed track, missing AniSkip data | One subtitle layer, correct selected language and safe positioning. No auto-skip outside a valid range. Seeking, speed, fit, rotation, lock screen, audio interruption and dismissal retain usable controls. |
| P0-06 | OAuth success, cancel, expired credentials, relaunch, sign out, AniList only, MAL only, both, partial write failure | Keychain persistence and account UI agree. No tokens in web storage or logs. Progress edits, repeats, scores, completion, drop and deletion reconcile after refresh. Failed writes remain visible and recoverable. |
| P0-07 | Incognito on/off, first Adult Mode enable, manual Incognito change, disable Adult Mode from a gated page, relaunch | Session history stays separate. First enable primes Incognito once. Disable hides the tab, routes, modules and saves without deleting files and turns Incognito off. Main search stays safe. Use synthetic titles only. |
| P0-08 | Single save, selected episodes, ranges, all aired, missing source, batch partial failure, active/saved duplicates, repeated submit | Preview count matches actual unique enqueues. No unavailable or unreleased episode enters the queue. Per-episode failure is recoverable. Check source headers, preferred quality and privacy flags. |
| P0-09 | Pause, resume, cancel, Wi-Fi loss, background, relaunch, low disk, folder picker cancel, offline playback, delete and clear cache | Native snapshots and visible queue converge. Completed files play offline. Cache clearing preserves completed media. Deletion changes only the selected sandbox files. |
| P0-10 | Libtorrent fixture, piece prioritization, authenticated loopback HEAD and ranges, concurrent seeks, unavailable piece, stop and restart | Verify exact bytes, Content-Range and 206, invalid range 416, missing authorization 401, bounded waits and release of listeners and files. Use the current native implementation alongside docs/HTTP_RANGE_SERVER.md. |
| P1-01 | Home carousel, rails, Search query, chips, filters, pagination, clear during request, keyboard dismissal, return from detail | Correct result order, active filters and scroll restoration. Slow results cannot replace a newer query. Signed-out and empty states remain actionable. |
| P1-02 | Episodes, About, Relations, long seasons, characters, staff, manga, themes, missing images and spoilers | Correct regular episode metadata, all ranges reachable, no franchise loops, working return links, readable credits and deliberate spoiler reveal. |
| P1-03 | Season and My list schedule, empty list, device timezone change, midnight, DST and week rollover | Each airing lands on the intended local day without duplicates. Signed-out and private sessions have a usable season view. |
| P1-04 | Settings, Appearance, Changelog, Torrent client, player with no stream, unknown URL | Accent and transparency persist and reset. Placeholders show no invented statistics. Recovery links lead somewhere usable. |
| P1-05 | Small and large phone, landscape, tablet width, enlarged text, reduced motion/transparency, VoiceOver, hardware keyboard | Inspect all 19 pages and sheets. No clipped actions, focus traps, unlabeled icons or obscured final row. Check sheet focus return, safe areas, drag versus tap and contrast over bright artwork. |

## Run order and exit criteria

1. **Every change** — Run the existing checks below. Add the first deterministic browser journey and a bridge contract test, then extend to all P0 flows that can run with fixtures. Keep fixtures free of credentials and private histories.
2. **Nightly** — Run both browser engines, multi-provider failure cases, time-controlled schedule tests and native service fixtures. Repeat rapid source switching and interruption cycles. Record startup, time to first frame, memory after dismissal and queue convergence against a measured baseline on the same device.
3. **Before packaging** — Sync, build, run P0 on a signed physical device and exercise the P1 matrix on supported layouts. Use the existing [security test plan](SECURITY_TEST_PLAN.md), [native contract](NATIVE_CONTRACT.md) and [module contract](MODULE_CONTRACT.md). Run the external smoke checks separately.
4. **Record results** — For each case record revision, fixture version, environment, steps, expected and actual results, and pass, fail or blocked. Attach redacted evidence and a regression case for each fix. Remove only test data. Never store signed URLs, cookies, auth callbacks, local secrets or personal catalog screenshots in artifacts.
5. **Release gate** — All P0 cases must pass on the appropriate layer, with no unexplained crashes, hydration errors or privacy violations. Record blocked cases explicitly. Document P1 exceptions with owner and retest date. Rerun affected cases and the first journey after every fix.

## Existing checks

Run from the repository root with the workspace pnpm version, a Node release supporting native TypeScript stripping, Xcode and CocoaPods. The Swift command uses the standalone test entry point. Sync updates the generated mobile copy.

```sh
pnpm --filter @saizen/web check
node --test apps/web/src/lib/watch/continueReconcile.test.ts apps/web/src/lib/anizip/episodes.test.ts
pnpm build
pnpm preflight

test_dir="$(mktemp -d)"
swiftc -D SAIZEN_STANDALONE_TESTS \
  ios/App/SaizenCore/Player/HLSSubtitleDiscovery.swift \
  ios/App/SaizenCore/Player/SaizenCaptionPolicy.swift \
  ios/App/SaizenCore/Player/SaizenMediaTrackPicker.swift \
  ios/App/SaizenCore/Modules/ModuleTypes.swift \
  ios/App/SaizenCore/Modules/ModuleSubtitleHarvest.swift \
  ios/App/SaizenCore/Modules/ModuleSubtitlePicker.swift \
  ios/tests/SaizenMediaTrackPickerTests.swift -o "$test_dir/picker"
"$test_dir/picker"

pnpm sync:ios
xcodebuild -workspace apps/mobile/ios/App/App.xcworkspace -scheme App \
  -configuration Debug -destination 'generic/platform=iOS' \
  -derivedDataPath "$test_dir/build" CODE_SIGNING_ALLOWED=NO build
```

Inspect the sync log for successful web copy, pod installation and plugin registration. The mobile sync script chains commands and its last exit code alone cannot establish that each step passed.

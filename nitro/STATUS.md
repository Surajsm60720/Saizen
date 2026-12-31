# Saizen native app: status

Updated 31 December 2026. Home, Search, Schedule and More now open working screens. Search supports filters and opens anime details, episode selection and the source picker. The About tab links to character, voice actor, staff and manga pages. More covers accounts, modules, downloads, playback, appearance and the changelog. The remaining routes are listed below.

This is the 1.6.0 development baseline. Keep the iOS marketing version at 1.6.0 until the native UI is finalized. The release preflight checks this version.

## Run it

```sh
cd nitro
bash scripts/setup.sh          # once per checkout
source scripts/env.sh          # in every new shell
bun run start                  # dev server, then press i
```

| Task | Command |
|---|---|
| Typecheck | `bun run typecheck` |
| Unit tests | `bun test` |
| Build and open | `bun run ios --device <UDID>` |
| Simulator tests | `bun run nitro-ui test --platform ios --device <UDID> --test-timeout 15000 tests/native` |
| IPA | `bash scripts/build-ipa.sh` |
| Check the secret scan | `bash scripts/test-scan.sh` |

Debug builds need the dev server. NitroUI 0.8 fails on Bun 1.3.14, so setup installs Bun 1.5 under `.work/tools`. Public OAuth client IDs go in `.env.local`.

## What is done

### Project
- A self-contained NitroUI 0.8 app in `nitro/`, outside the pnpm workspace. iOS only.
- Bundle ID `app.saizen.nitro`, so it installs beside the old app. iOS 17+, version 1.6.0, dark appearance, Saizen icon.

### Native engine (`Modules/Core`, `ios/`)
- A copy of the Swift engine: modules, AVPlayer, downloads, auth, sync and torrent.
- The four plugin adapters run on a compatibility layer in `engine/Compat`. Player dismissal releases window ownership before UIKit detaches the root controller. JavaScript reaches them through `Core.invoke` and one event handler.
- The player opens in its own window, so closing a sheet can't take it down.
- Background downloads and OAuth callbacks are wired into the app delegates.
- libtorrent (device only) and VLC link when present in `vendor/`.

### App logic (`src/host`, `src/lib`, `src/shared`)
- The TypeScript logic from `apps/web/src/lib`, with storage on MMKV, session data in memory, and Capacitor calls replaced.
- `bootstrapApp()` handles startup.
- An app-wide playback controller in `src/lib/app/playbackController.ts` covers source search, fallback, next episode, resume and batch downloads.
- Data loaders for Home, Search, Schedule, title, Modules and Adult screens. See `src/lib/app/README.md`.

### UI kit (`Modules/Kit`, `src/ui`)
- UIKit controls: switches, segmented controls, steppers, sliders, pickers, menus, alerts, search, toolbar buttons, haptics, toasts.
- Shared components for screens, sheets, lists, buttons, posters, the hero carousel and empty states, with Liquid Glass on chrome and a runtime accent color. See `src/ui/README.md`.

### Navigation (`src/App.tsx`, `src/nav`)
- Tabs for Home, Search, Schedule and More, plus Adult when enabled. Each tab has its own stack.
- Typed routes, an error boundary per screen, and automatic presentation of the source sheet.

### Packaging
- `scripts/build-ipa.sh` builds a Release IPA, unsigned by default, and scans it for secrets.

## What was verified

| Check | Result |
|---|---|
| `bun run typecheck` | Passes |
| `bun test` | 106 passed (including shared changelog sync and bootstrap checks) |
| Secret scan self-test | Passes |
| Profiles, iPhone 17 and iPhone SE | `tests/ui/scripts/profiles.drive` goes from Search to a character, voice actor, manga, staff member (`Credits (` heading) and back to the same tab, with hidden-keyboard `submit` fallback. `spoilers.drive` checks hidden spoilers and partial dates on iPhone 17 |
| Accounts & sync | `tests/ui/scripts/accounts.drive` opens and cancels both browser sign-ins, then syncs with a folder on the simulator. A history entry written by hand to that file appeared in Continue Watching, and its removal marker took it away |
| Release simulator UI | `tests/ui/scripts/search.drive` exercises Home, Search, filters, Frieren details, the empty source picker, Modules, Schedule and Settings. Not rerun since sources were installed on that simulator |
| Modules, downloads, playback and appearance | `screens.drive` opens each screen. `playback.drive` finds a source and plays it. A 487 MB streamed episode was saved on the simulator |
| Adult screens | `tests/ui/scripts/adult.drive` turns Adult Mode on, then goes through home, search, tags, a title and an episode without a video. Playing a sample stream was checked by hand |
| Sideways scrolling | Banner, posters, cast, staff and recommendations moved with real swipes, and the page still scrolls up and down from a row |
| Long lists | 300 MAL titles refresh in 0.9 s on a simulated poor network, down from 122 s |
| Simulator tests, including live AniList fetch, Keychain and HLS playback | 21 passed on iPhone 17 with iOS 27.2, including the UI kit, player dismissal, and profile retry and stale results |
| Release IPA and device build with libtorrent and VLC | Succeeded with the UI kit and player dismissal fix |

Logs and screenshots are in `.work/evidence/`, which is not tracked by git.

## What is left

### 1. Check with real accounts and sources
Every screen is built. Still to check: My list in Schedule and Search with a real MAL-only account, and the Adult screens with a real source. So far they ran against `tests/ui/fixtures/adult.js`.

### 2. UI test driver
`tests/ui/drive.sh` runs against a Release simulator build. It taps an off-screen item at the nearest visible edge, so scroll to the item first and assert which page opened.

### 3. Fix and verify known gaps
- **UI kit.** Taps, scrolling, menus, alerts, sheets and pull-to-refresh have not been exercised with real touches. Check that the large title collapses correctly on scroll.
- **Sheets.** They now live inside each tab's stack. Confirm they present properly. Wrapping the tabs in an outer stack coincided with a launch crash.
- **Player window.** Check closing the player by hand, rotation, Picture in Picture, and the other hosts presented from `PlayerRouter.swift`.
- **Loaders.** Compare each loader in `src/lib/app` with its old page while building that screen. They were extracted quickly and are lightly tested.
- **Profile credits.** AniList returns the first 25 voice roles and 25 credits. Longer careers need paging.
- **People during an AniList outage.** MAL people use negative ids, because the two catalogs number people separately. A person opened from an AniList page can't load until AniList is back. The legacy web app still mixes the two sets of ids.
- **Accounts.** Real sign-in, expiry and list updates need an account. Sync between an iPhone and a Mac through iCloud Drive needs both devices.
- **Sign-in prompt.** iOS calls the app “NitroUI” there, because the generated bundle name follows the build target.
- **Connectivity.** `navigator.onLine` always reports online.
- **Long lists.** `Rail` renders all children directly without an artificial 24-item cap (no `+1 more` card on 25-item AniList rows and no extra step after `Load more voice roles`). Use recycled lists where long vertical lists matter and measure on a device.
- **Cold-start links.** Dead `AppDelegate` launch-options handling was removed (scenes deliver launch URLs to `SceneDelegate.scene(_:willConnectTo:)`). The JS app ignores launch URLs; `SceneDelegate.scene(_:openURLContexts:)` filters private OAuth callbacks before forwarding to NitroUI.
- **Shared changelog.** `packages/shared/changelog.json` is the single source of truth; `scripts/sync-changelog.mjs` generates `nitro/src/lib/changelog.generated.json` (verified by `bun test` and `--check`) so `nitro/` still builds standalone.
- **Secure connections.** `NSAllowsArbitraryLoads` is removed while keeping `NSAllowsLocalNetworking`. Verified HTTPS images, AniList GraphQL, and HTTPS HLS playback on the `Saizen-Verification` simulator.
- **Large titles.** They are drawn in content because UIKit large titles didn't appear inside NitroUI's nested navigation.

### 4. Review
Follow the Workhorse workflow in `agent-engineering-playbook`: independent code review, regression run, UI review and QA against the acceptance checks in `docs/PLAN.md`, then the judge and the manual review checklist.

### 5. Release
1. Rerun the simulator tests and `bash scripts/build-ipa.sh`.
2. Test on a physical iPhone, including sign-in, real modules and downloads.
3. Verify the final UI and device behavior before publishing a release.

### Later, optional
Moving existing users over from the old app would need the `app.saizen` bundle ID and an importer for its stored data.

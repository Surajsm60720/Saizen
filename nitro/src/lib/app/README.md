# App logic for screen authors

On device, import `src/host/native.ts` first. It installs MMKV, Core, Linking, and app-state bindings and throws if any of those fail. Tests call `installHost(createMemoryBindings())`. Then call `bootstrapApp()`. Screens should stay thin: render state from these APIs and forward user actions.

## Startup

```ts
import { bootstrapApp } from '@/lib/app/bootstrap'

await bootstrapApp()
```

`bootstrapApp()` installs the host, wires `window.saizen` through `Core.invoke`, hydrates Keychain tokens into memory, marks the bridge ready, starts device sync, download store, pending list sync, and the app-scoped playback controller. `whenBridgeReady()` resolves as soon as that finishes. It does not wait five seconds.

Foreground refresh (`syncHistory`, `flushPendingListSync`) runs once on `saizen:foreground` when the host reports the app is active.

## Host

- `localStorage` is synchronous MMKV (`saizen` store) on device, or an injected memory store in tests.
- `sessionStorage` is in-memory only.
- `window` is a minimal event target (`focus`, `online`, `saizen:bridge-ready`, `saizen:auth-changed`, `saizen:playerAction`, `saizen:adult-mode-changed`).
- Haptics: `setHapticHandler(kind => …)` from `@/lib/haptics`. `hapticPress` calls that hook.
- OAuth client IDs come from literal `process.env.NITRO_PUBLIC_ANILIST_CLIENT_ID` and `process.env.NITRO_PUBLIC_MAL_CLIENT_ID`.

## Native bridge

Keep using `getNative()` / `refreshNative()`. The returned `SaizenNative` object is unchanged. Tokens stay in Keychain plus the in-memory cache.

## Playback

The controller is a process singleton. Player next / change source / retry work even if the title screen is unmounted.

```ts
import { usePlayback } from '@/lib/app/hooks'
import { getPlaybackController } from '@/lib/app/playbackController'

const playback = usePlayback()
const controller = getPlaybackController()

const context = { media, episodes, downloadedByEp, autoSave, unavailableEps }
controller.bindTitle(context)
await controller.searchSources(context, episode, true) // automatic = auto-play first source
await controller.playCandidate(candidate)
controller.dismissSheet() // closes the sheet; does not cancel an opening player
controller.cancel() // later resolve results are ignored
await controller.queueEpisodes(context, selected)
await controller.playSaved(libraryEntry)
await controller.resume(anilistId, episode) // Home can resume without a mounted title screen
```

`searchSources`, `queueEpisodes`, and `enqueueStreamCandidate` accept an explicit title context so browsing another screen cannot steal in-flight playback or downloads. Player actions target the title or library item that is actually playing. `usePlayback()` exposes `{ media, selected, candidates, searching, playing, status, sheetOpen, autoPlay, moduleNames }`. Progressive `sourcesReady` events update `candidates` before resolve finishes. Retry skips failed `moduleId` / quality keys.

## Episodes

```ts
import { buildEpisodeItems, enrichEpisodeItems, continueEpisodeFor } from '@/lib/app/episodes'
```

Build rows from AniList metadata, then merge AniZip / Jikan titles and watched flags.

## List editing

```ts
import { loadListEdit, saveListEdit, deleteListEdit, LIST_STATUSES } from '@/lib/app/listEdit'
```

`loadListEdit` never invents `PLANNING` unless AniList confirms the title is missing. Save is blocked when the entry cannot be loaded and there is no hint.

## Search and modules

```ts
import { chipLabels, removeChip, applyListMembership, mergeSearchFilters, consumePendingSearchPreset } from '@/lib/app/searchFilters'
import { filterInstalled, filterCatalog, moduleFilterChips } from '@/lib/app/modules'
```

Main search stays SFW. Adult catalog filtering uses `scope: 'nsfw'`. Catalog `scriptUrl` values must be `https://`.

## Hooks

| Hook | Value |
| --- | --- |
| `useIncognitoMode()` | Incognito flag |
| `useAdultMode()` | Adult Mode flag |
| `useAuthStatus()` | `{ anilist, mal, ready }` |
| `useContinueWatching()` | Continue rail; refreshes on incognito and continue-watching setting changes |
| `useWatchSettings()` | Watch settings snapshot |
| `useDownloadSettings()` | Download settings snapshot |
| `useCollections()` | Local collections |
| `useAppearance()` | Appearance state |
| `usePlayback()` | Playback controller snapshot |
| `useTitle(id)` | Title media, episodes, list, themes, franchise, downloads, auto-save |
| `useHome()` | Home rails, continue watching, personalization |
| `useSearch()` | SFW search session, chips, presets |
| `useSchedule()` | Week schedule and My list / Season mode |
| `useModules(scope)` | Installed modules, catalog, filters, install/test/reorder |
| `useAdultHome()` / `useAdultSearch()` / `useAdultTitle()` | Adult browse, search, episode play/save |

Snapshot getters used by the store hooks keep object identity until the underlying data changes.

Theme math lives in `@/lib/theme/appearance`. Use `appearanceTokens()` for accent, glass, and deep-black colors. There is no DOM theme application.

## Privacy

- Incognito writes continue/progress to `sessionStorage` only. Leaving Incognito clears that session.
- First Adult Mode enable turns Incognito on once. Turning Adult Mode off also turns Incognito off.
- Adult surfaces follow `isAdultModeOn()`. Main search must not pass `includeAdult`.

# Saizen NitroUI build plan

Current progress is in [STATUS.md](../STATUS.md).

Base: `acbbc8b` (v1.5.3) plus the uncommitted working tree present on 2026-12-30. Everything lives in `nitro/`. Nothing outside `nitro/` is edited. Workers do not commit. When the build is finished, the orchestrator sets version 1.6.0, commits `nitro/` and pushes to `origin/main`.

## Decisions

| Decision | Why |
|---|---|
| `nitro/` at repo root, self-contained copies of the Swift engine and TS logic | The Capacitor app stays an untouched backup, and the root pnpm workspace (`apps/*`) is unaffected. |
| Bundle ID `app.saizen.nitro` | Installs beside the existing app without touching its data. |
| Keep the four plugin adapters behind a small compatibility shim, exposed through one Nitro object | Preserves about 1,700 lines of proven validation and marshalling. |
| Keep `src/lib` APIs and back browser storage and events with a host layer | Reuses about 10,000 lines of catalog, progress and sync logic. |
| iOS only, minimum iOS 17 | Matches the existing engine. |
| Bun 1.5 in `.work/tools` | The system Bun 1.3.14 cannot parse the NitroUI 0.8 CLI. |

## Tasks

| Task | Scope | Owns | Depends on |
|---|---|---|---|
| T1 Core | Native engine, bridge, host app config, IPA packaging | `Modules/Core`, `ios/`, `scripts/` | - |
| T2 Kit | Native UIKit controls and the shared design system | `Modules/Kit`, `src/ui` | - |
| T3 Logic | Port `src/lib`, host layer, playback controller, unit tests | `src/lib`, `src/host`, `src/shared`, `tests/` | contract only |
| T4 Browse | Home, Search, Schedule, profiles | `src/screens/browse` | T2, T3 |
| T5 Title | Anime detail and its sheets | `src/screens/title` | T2, T3 |
| T6 More | Settings, Downloads, Modules, Appearance, Adult | `src/screens/more`, `src/screens/adult` | T2, T3 |

## Evaluation suite

| ID | Requirement | Check | Expected | Gate |
|---|---|---|---|---|
| AC-01 | Old codebase untouched | `git diff \| shasum` against baseline; no imports or paths from `nitro/` into `../apps` or `../ios` | Unchanged, self-contained | Required |
| AC-02 | App builds and typechecks | `bun run typecheck`, simulator build | Both succeed | Required |
| AC-03 | Native bridge works | Harness tests in the simulator | Modules, downloads, storage, keychain allowlist and URL rejection behave as specified | Required |
| AC-04 | Logic preserved | `bun test` | Ported and new unit tests pass | Required |
| AC-05 | Privacy | Unit tests for Incognito and Adult Mode | Incognito writes no history to disk; leaving clears the session; Adult off hides adult content | Required |
| AC-06 | Playback flow | Controller unit tests plus simulator playback of a sample stream | Resolve, choose, play, record progress, fall back, next episode | Required |
| AC-07 | Screen coverage | Route inventory against `apps/web/src/app` | Every route and sheet has a native counterpart, except the web player and torrent stub | Required |
| AC-08 | Consistent native design | Simulator screenshots reviewed independently | One design system, Liquid Glass chrome, native controls, no clipped or overlapping content | Required |
| AC-09 | Preferences persist | Change a setting, relaunch | Value retained | Required |
| AC-10 | IPA | `scripts/build-ipa.sh` | Release device IPA with embedded bytecode and a passing secret scan | Required |
| AC-11 | Secrets | Secret scan, including a planted failing fixture | Scan fails closed; tokens only in Keychain and memory | Required |

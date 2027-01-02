# Saizen · iOS v1.6.0 · macOS v1.1.0

Native anime client for **iOS** (NitroUI + UIKit + Liquid Glass) and **macOS** (SwiftUI + AppKit + AVKit), sharing a single Swift media & module engine (`packages/SaizenCore`).

Live Watch resolves installable HTTPS stream modules to **HLS/MP4** and plays them natively in **AVPlayer** (with optional MobileVLCKit fallback on iOS).

Hayase is UX reference only — this repo does **not** fork Hayase.

## Apps

- **iOS (`nitro/`, v1.6.0, `app.saizen`)** — Native NitroUI 0.8 + UIKit app with Liquid Glass chrome, native navigation, AVPlayer window, background downloads, AniList/MAL trackers, Adult Mode, and Incognito. See [nitro/STATUS.md](./nitro/STATUS.md).
- **macOS (`apps/macos/`, v1.1.0, `app.saizen.mac`)** — Native SwiftUI + AppKit app matching the iOS design system, with personalized Home suggestions, offline title & Home cache, full franchise watch order, custom AVPlayer controls with stall/timeout failover, seasonal downloads with lasting subtitles, and keyboard shortcuts. See [apps/macos/README.md](./apps/macos/README.md).

## Repo layout

| Path | Role |
|------|------|
| `nitro/` | Native iOS app (NitroUI 0.8, UIKit kit, TypeScript app logic, IPA packaging) |
| `apps/macos/` | Native macOS app (SwiftUI, AppKit, XcodeGen `project.yml`, DMG packaging) |
| `packages/SaizenCore/` | Shared Swift engine: modules, player policies, downloads, auth, sync |
| `packages/shared/` | Shared TypeScript types and single-source `changelog.json` |
| `scripts/` | Preflight security gate, changelog sync, reliability & latency harnesses |
| `docs/` | Contracts, security test plan, reliability results, architecture notes |

## Quick start

### iOS (NitroUI)

```bash
cd nitro
bash scripts/setup.sh          # once per checkout (installs Bun 1.5 under .work/tools)
source scripts/env.sh          # in every new shell
bun run typecheck && bun test
bash scripts/build-ipa.sh      # preflight + secret-scanned Release IPA → nitro/dist/Saizen-v1.6.0.ipa
```

### macOS

```bash
# Public OAuth client IDs go in apps/macos/.env.local (see apps/macos/.env.example)
apps/macos/build.sh            # Debug build
apps/macos/build.sh test       # Unit tests (isolated sandbox & fake token store)
bash apps/macos/package-release.sh  # Preflight + secret-scanned Release DMG → dist/Saizen-macOS-v1.1.0.dmg
```

## GitHub Release packaging & security

Run the combined preflight before publishing:

```bash
bash scripts/preflight-release.sh
```

- **iOS IPA (`nitro/dist/Saizen-v1.6.0.ipa`):** Unsigned Release IPA with embedded Hermes bytecode (`main.hbc`), secret-scanned end-to-end. Install with Sideloadly or AltStore (free Apple ID, 7-day re-signing) or sign with a paid certificate.
- **macOS DMG (`dist/Saizen-macOS-v1.1.0.dmg`):** Universal (`arm64` + `x86_64`) Release `.dmg`, secret-scanned. Sign with a Developer ID Application certificate and notarize if distributing publicly outside your own Mac.
- **OAuth rules:** Only **public** Client IDs belong in `.env.local` (MAL PKCE public client, AniList implicit/public flow). Never commit `.env.local`, `.ipa`, `.dmg`, or any `*SECRET*` values.

Full security matrix: [docs/SECURITY_TEST_PLAN.md](./docs/SECURITY_TEST_PLAN.md).

## License / intent

Personal sideload project. Do not redistribute copyrighted media. Respect local law and the ToS of any index you query.

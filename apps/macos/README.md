# Saizen for Mac 1.1.0

The personal build needs macOS 26 or later, Xcode 26 or later and XcodeGen. It uses a separate sandbox and bundle identifier (`app.saizen.mac`) with outgoing network access. No web build or CocoaPods setup is needed.

From the repository root:

```sh
apps/macos/build.sh
open apps/macos/build/Build/Products/Debug/Saizen.app
apps/macos/build.sh test
xcodebuild -project apps/macos/Saizen.xcodeproj -scheme SaizenUI -destination 'platform=macOS' -derivedDataPath apps/macos/build/ui SAIZEN_BUNDLE_SUFFIX=.uitest test
SAIZEN_LIVE_CHECKS=1 apps/macos/build.sh test
SAIZEN_CONFIGURATION=Release apps/macos/build.sh
open apps/macos/build/Build/Products/Release/Saizen.app
bash apps/macos/package-release.sh
```

The script generates the Xcode project from `project.yml` and reads the two public client IDs from `apps/macos/.env.local` (falling back to `nitro/.env.local`) when present. Open `apps/macos/Saizen.xcodeproj` to work in Xcode. The script signs with the first Apple Development certificate it finds, or with `SAIZEN_SIGN_IDENTITY`. Keep using the same one: macOS ties saved sign-ins and app data to it, and an ad-hoc build asks for access again after every change.

## Accounts

Open Settings → Accounts and choose Sign in. Both providers use a browser session. The app stores access tokens in Keychain. Continue Watching combines local progress with the next episode from each connected list. Enable it under Settings → Playback.

For a local developer build, set `SAIZEN_CONFIGURE_ANILIST=1` when running the release build script to provision the existing local AniList credential in Keychain. This keeps the credential out of the app bundle. Without that configuration the app uses AniList’s public token flow.

## First watch

Open Modules → Browse, review the script URL and install a module you trust. If the library is out of reach, Browse shows the last saved copy. Use Refresh (⌘R) in Browse to fetch the catalog again. You can also add your own HTTPS script. Search for a title, pick an episode and select a different source from the player if needed. The player uses AVKit for audio, embedded subtitles, full screen and Picture in Picture. Sidecar subtitles and source switching are in the player header.

### Test a source

Open Modules → Installed and press Test next to a source, or Test all (⌘R). Saizen looks for the title in “Test with” and tries to open episode 1. The result under each source says whether it worked, or which step failed. If a source doesn't have the title, type another one. The Health tab has the same buttons and shows the last 20 checks. Sources that are turned off can still be tested one at a time.

### History

Home shows local Continue Watching entries. Use Settings to change the completion threshold, autoplay and automatic opening and ending skips. Incognito keeps playback history in memory until you leave the mode. It skips AniSkip requests and persistent module health and last-good updates.

| Shortcut | Action |
| --- | --- |
| ⌘1 | Home |
| ⌘F | Search |
| ⌘2 | Schedule |
| ⌘3 | Modules |
| ⌘⇧I | Toggle Incognito |
| ⌘[ | Back |
| ⌘, | Settings |

## Device sync

Install the updated builds on both devices. On Mac, open Settings → Device sync. On iPhone, open Settings → Device sync. Choose the same dedicated folder in iCloud Drive on both. The app writes `Saizen-watch-history.json` there. Use Sync now after iCloud Drive has finished transferring the file. Both clients also check on foreground. The Mac pushes when playback closes, and the phone schedules a push while watching.

Each title has one latest checkpoint. The newest timestamp wins, including a deliberate backward seek. Removal markers keep older devices from restoring hidden entries. The file contains title metadata and playback progress in plain JSON. Use a private folder. Adult Mode and Incognito pause exchange. Local-only MAL fallback IDs, credentials, downloads and scripts stay out of the file. Disconnecting stops exchange and leaves the existing file in place.

## Verification

Run the UI test in an unlocked desktop session with UI testing enabled for Xcode. The test build uses a separate application identifier and sandbox. The local tests use the repository’s sample MP4 and a JavaScript fixture. To include the queue test, start `python3 scripts/reliability/fixtures.py assets/sample-test.mp4 apps/macos/build/port` in a second terminal. Run `SAIZEN_TEST_PORT="$(cat apps/macos/build/port)" SAIZEN_LIVE_CHECKS=1 apps/macos/build.sh test` and stop the fixture after the test. They cover playback, resume, cancellation, module response parsing and subtitle timing. The Mac target compiles the canonical module engine and caption policy from `packages/SaizenCore`. After changing shared Swift files, mirror updates into `nitro/Modules/Core/engine/SaizenCore` and check both builds.

The [parity audit](docs/macos-parity.md) tracks the iOS routes and remaining gaps. See the [Mac plan](docs/macos-plan.md) for release checks.

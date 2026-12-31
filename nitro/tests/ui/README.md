# Simulator UI driver

Standalone XCUITest runner that attaches to an already installed iOS app by bundle id and runs a script of real touches. Simulator.app and Computer Use are not required.

## Command

From `nitro/`:

```bash
tests/ui/drive.sh <udid> <bundle-id> <script-file> <outdir>
```

Example:

```bash
tests/ui/drive.sh 98EC5589-AC86-4957-A8BF-4322B3E813A1 com.example.saizen tests/ui/scripts/gallery.drive .work/evidence/driver
```

The first run generates `tests/ui/UIDriver.xcodeproj` with xcodegen and builds the runner into `.work/uidriver/`. Later runs reuse that build with `xcodebuild test-without-building`. Pass `--rebuild` as a fifth argument to force a rebuild.

Find a bundle id with:

```bash
xcrun simctl listapps <udid>
```

On failure the runner writes `failure.png`, `failure.tree.txt`, and `failure.txt` into `<outdir>` and `drive.sh` exits nonzero.

Build products stay out of git: `.work/` is ignored, and `tests/ui/.gitignore` drops the generated Xcode project.

## Script format

One step per line. Empty lines and `#` comments are ignored. Labels with spaces can be quoted.

| Step | Meaning |
|---|---|
| `launch` | Launch or restart the app by bundle id |
| `relaunch` | Terminate, then launch |
| `terminate` | Terminate the app |
| `tap <target>` | Tap by accessibility label or text |
| `tapxy <x> <y>` | Tap screen coordinates in points |
| `longpress <target>` | Long-press a matching element |
| `longpressxy <x> <y>` | Long-press coordinates |
| `type <text>` | Type into the focused field, or the first field |
| `type into:<target> <text>` | Tap a field, then type |
| `submit` / `return` | Tap Return/Search/Done, or send a newline |
| `swipe up\|down\|left\|right` | Swipe the app |
| `wait <seconds>` | Sleep |
| `waitfor <target> [seconds]` | Wait until text exists |
| `assert <target>` | Fail if text is missing |
| `assert-absent <target>` | Fail if text is present |
| `screenshot <name>` | Save `<name>.png` in `<outdir>` |
| `dump [name]` | Save the accessibility tree |
| `back` | Navigation back, Close/Done, or a left-edge swipe |

### Targets

- Exact match (default): `tap Library`, `tap exact:Home`, `tap "Search titles"`
- Contains: `tap contains:Frieren`, `assert contains:quiet journey`

Matching checks accessibility label, identifier, title, placeholder, and string value. Alerts and menus on SpringBoard are included.

## Gallery proof script

`tests/ui/scripts/gallery.drive` exercises the kit gallery (`com.example.saizen`): tab switching, scrolling, pushing Title, a switch, a menu, and an alert.

## Adult screens

`scripts/adult.drive` needs the stand-in source in `fixtures/adult.js`: made-up titles, landscape photos and Apple's sample stream. With the app closed, add it to a simulator you use only for checks:

```bash
bash tests/ui/fixtures/install-adult.sh <udid>
```

Run the same command with `remove` as a second argument to take it out again.

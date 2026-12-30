# Stream checks · Saizen 1.5.0 build 3

Tested December 26, 2026. The default Cufiy hostname did not resolve. Browse merges successful catalogs independently and includes optional [pinned community scripts](https://github.com/xdfkenny/Sora-Modules/tree/73f865c537ce23fdfd723a60c780ed64f3fca687). The three script URLs were fetched and compared with the tested copies. No module is installed automatically.

## Episode 1 results

The table shows the highest video height reported by AVFoundation for each ready stream in one run. A dash means no verified candidate. Search used AniList titles and aliases, including localized names. The harness ran the Swift resolver, JavaScriptCore and AVPlayer on macOS using a temporary module store. UIKit presentation and the physical phone were outside this run.

| Title | AnimeGG | AniZone | AnimeUnity (Italian) |
|---|---:|---:|---:|
| Hyouge Mono | 360 | — | — |
| Fuujin Monogatari | 360 | — | 360 |
| Gosenzo-sama Banbanzai! | — | 480 | 480 |
| Nekojiru Gekijou Jirujiru ORIGINAL | 360 | — | — |
| Kaze no Youjinbou | — | 528 | — |
| Yomigaeru Sora: Rescue Wings | 432 | — | 360 |
| Shion no Ou: The Flowers of Hard Blood | 360 | — | — |
| Mouryou no Hako | — | — | 720 |
| Porphy no Nagai Tabi | — | — | 720 |
| Kurau Phantom Memory | 360 | 480 | 720 |

All ten had at least one ready source in that run. This measures startup only. Full checks across providers took 4–43 seconds per title. The UI now accepts partial results while slower providers finish. The earlier eight-second MP4 cutoff rejected working videos, so MP4 gets 18 seconds. Source availability varies with network, region and time.

AniZone listed only 24 of 25 episodes for Kaze no Youjinbou. AnimeGG listed nine entries for Nekojiru against AniList’s 27. Different packaging may account for some gaps. Verify episode numbering manually before saving a series.

## Private adult catalog

In Adult → Modules → Browse → Extra catalog URL, select **Connect private GitHub catalog**. Enter a fine-grained GitHub token with read-only Contents access to `saizen-modules` in the native prompt. The app checks the catalog before saving the token in the device Keychain. Reconnect to replace an expired token. Removing the catalog clears its credential.

The catalog and four scripts use GitHub's Contents API. The credential is scoped to these five requests and redirects are refused. Module scripts and the web bridge receive no GitHub credential.

## Additional modules

Eleven additional scripts were tried against the ten queries. The initial screen inspected first matches, discarded wrong shows and checked candidate video with FFmpeg. The main table uses the stricter resolver.

- AnimeUnity decoded episode 1, episode 2 and the last listed episode for six titles. For Kurau, FFmpeg decoded 1280×960 while AVFoundation reported 720 lines. These measurements differ. No 1080p video was verified.
- AniHQ produced Windy Tales at 720×404. Re:ANIME (Kuudere) returned player pages instead of directly playable streams. AnimeDefenders returned invalid media. AnimesDigital returned an unavailable or invalid stream for both matching hits.
- An1me, Anime Nexus, AnimeLand, AnimeVost, AniLiberty and AnimeAV1 yielded no verified correct episode in this screen. Some first results were unrelated titles. This does not rule out deeper matches.

The catalog language label describes the provider. Audio language, subtitle availability, sustained playback and the phone's installed versions remain unverified.

## Regression checks

- Run the standalone Swift command in ModuleReliabilityTests.swift for matching, coverage, catalog merging, storage and scoring. The app retains up to 20 outcomes per module. No title, URL or credential is saved in health history. Removing a module clears its history.
- With two installed sources, check a title that one provider lacks. Choose an early result while another is loading. Confirm the radio selection stays on the same stream. Close the sheet and open a different episode before completion to test stale responses.
- Queue a range with a missing middle episode. The next source should receive only the unresolved episodes. Never substitute episode 1 for a missing numbered episode.
- In Settings → Modules → Health, verify the latest check, incomplete lists, disabled modules and no-history state. In Installed, Test uses episode 1 of the title entered in Filters.

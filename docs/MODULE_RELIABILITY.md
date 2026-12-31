# Stream checks

Updated December 31, 2026.

## Where sources come from

`library.cufiy.net` shut down in 2026, so Browse only showed three pinned backup scripts. The apps now read the [community library](https://github.com/xdfkenny/xdfkenny-Modules). Entries it marks as broken, torrent add-ons and non-anime sources are left out. Entries labelled adult appear only in Adult. Two pinned scripts stand in if the library has never loaded. Nothing is installed automatically.

Scripts answer with a plain address, `stream`, a list of names and addresses, or a list of objects. `ModuleRuntime.streamPayload` reads all of them. A stock clip that several scripts return instead of an error is ignored.

## How a scan works

- While a title page is open, the four most reliable sources look the show up. Incognito, low data mode and adult titles skip this.
- Choosing an episode checks up to eight sources at once, most reliable first. Results appear as they arrive. A source gets 40 seconds.
- `StreamProbe` reads the playlist and the first bytes of video. If that last check takes over 1.2 seconds, the stream is offered anyway and the player moves on if it fails.
- All sources share one connection pool. Each keeps its own cookies.
- Playing a video or closing the sheet stops the scan.

## Timings

Ten titles, two pinned sources, December 31, 2026, on a Mac. The poor network adds 400 ms, limits traffic to 1 Mbit/s and drops 2% of connections. Values are medians over titles that had a source.

| | Before | Now | Now, after 5 s on the title page |
|---|---:|---:|---:|
| First source, normal network | 4.7 s | 2.4 s | 2.0 s |
| Whole scan, normal network | 12.5 s | 3.9 s | 2.9 s |
| First source, poor network | 10.8 s | 8.0 s | 6.5 s |
| Whole scan, poor network | 12.8 s | 10.5 s | 7.9 s |

"Before" is two runs and "now" is one run of each kind. The old scanner's player checks bypassed the slow connection, so its poor network numbers are flattering. AnimeGG answered more often in the later runs, which shortens the whole scan.

With 60 made-up sources, of which 10 never answer and 10 fail, the first result came in 0.4 to 1.7 seconds, the main thread never stalled over 10 ms, and memory stayed at 59 MB over three scans. The whole scan took 32 seconds because of the silent ones.

Run `scripts/reliability/latency.sh` for the normal case. For the others, set `SAIZEN_HEAD_START`, and start `slow_proxy.py` and set `SAIZEN_PROXY_PORT`.

# Earlier results · Saizen 1.5.0 build 3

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

## Public adult catalog

In Adult → Modules → Browse → Extra catalog URL, choose **Install Saizen catalog** or paste [index.json](https://saizen.vercel.app/modules/index.json) and select **Add catalog and install**. The app downloads the four scripts over HTTPS and installs only eligible entries from the chosen catalog. Saved v1.5.2 catalog and script URLs migrate to the new host.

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

# Saizen v1.5.2 live playback comparison

The baseline was v1.5.1 at commit `7cbb1ff`. The candidate used the native player controller with a 1.5-second startup threshold, a 3-second rebuffer threshold and one retry for a network timeout. I reran the same episode, provider, quality order and default Auto setting. The module resolver ran at normal network speed and returned fresh URLs. Live CDN responses can differ between runs. The playback figure is the player clock, not a count of decoded frames.

The simulator relay paused response bodies from second 6 to 16 and capped the aggregate bitrate at the stated rate. Each run stopped after 35.9 seconds of playback or 85 seconds elapsed. Startup is the first positive playback position sampled every 250 ms. Stalls are intervals after startup with less than 10 ms of playback progress. A dash means playback never started. Every row represents one run per version.

## Installation

All four anonymous script requests returned HTTP 404 on the original catalog. With an authenticated GitHub Contents API request, the Swift installer downloaded and loaded Hstream, Haho, Hentaimama and HentaiHaven. Each retained its adult flag and had the expected script helpers. The test supplied an authorized credential to the macOS harness in place of iOS Keychain access. The iOS token prompt was compiled but was not exercised on a phone.

## Playback

Each cell shows before → after. Times are in seconds.

| Module | Sample | kbps | Outcome | Startup | Stalls | Played | Elapsed |
| --- | --- | --- | --- | --- | --- | --- | --- |
| AniZone | Gosenzo-sama Banbanzai! | 256 | No start → Partial | — → 21.78 | — → 57.75 | 0.00 → 5.46 | 85.04 → 85.03 |
| AniZone | Gosenzo-sama Banbanzai! | 512 | Partial → Complete | 63.53 → 17.02 | 4.25 → 27.50 | 17.22 → 36.13 | 85.03 → 81.02 |
| AniZone | Gosenzo-sama Banbanzai! | 1000 | Complete → Complete | 27.59 → 4.27 | 0.00 → 14.50 | 36.08 → 36.02 | 63.60 → 54.77 |
| AniZone | Kurau Phantom Memory | 256 | No start → Partial | — → 18.02 | — → 61.25 | 0.00 → 5.86 | 85.02 → 85.02 |
| AniZone | Kurau Phantom Memory | 512 | Complete → Complete | 31.52 → 4.77 | 0.00 → 19.75 | 35.92 → 35.95 | 67.28 → 60.77 |
| AniZone | Kurau Phantom Memory | 1000 | Complete → Complete | 23.77 → 3.27 | 0.00 → 9.50 | 35.98 → 36.06 | 59.52 → 49.02 |
| AnimeUnity | Gosenzo-sama Banbanzai! | 256 | No start → No start | — → — | — → — | 0.00 → 0.00 | 85.04 → 85.03 |
| AnimeUnity | Gosenzo-sama Banbanzai! | 512 | No start → No start | — → — | — → — | 0.00 → 0.00 | 85.03 → 85.02 |
| AnimeUnity | Gosenzo-sama Banbanzai! | 1000 | No start → Partial | — → 5.52 | — → 77.25 | 0.00 → 2.30 | 85.02 → 85.02 |
| AnimeGG | Nekojiru Gekijou | 256 | No start → Partial | — → 26.77 | — → 40.97 | 0.00 → 16.44 | 85.02 → 85.02 |
| AnimeGG | Nekojiru Gekijou | 512 | No start → Complete | — → 22.02 | — → 26.25 | 0.00 → 35.94 | 85.03 → 84.77 |
| AnimeGG | Nekojiru Gekijou | 1000 | Partial → Complete | 67.28 → 19.02 | 0.00 → 0.00 | 17.99 → 36.13 | 85.03 → 55.02 |
| Hstream | Adult test query | 256 | Player error → Partial | — → 45.00 | — → 34.50 | 0.00 → 5.49 | 15.27 → 85.00 |
| Hstream | Adult test query | 512 | Player error → Partial | — → 31.00 | — → 47.25 | 0.00 → 6.75 | 15.27 → 85.00 |
| Hstream | Adult test query | 1000 | No start → Partial | — → 20.00 | — → 43.50 | 0.00 → 20.43 | 85.03 → 85.00 |
| Hentaimama | Adult test query | 256 | Player error → Partial | — → 43.25 | — → 35.50 | 0.00 → 5.88 | 15.27 → 85.00 |
| Hentaimama | Adult test query | 512 | Player error → Partial | — → 31.25 | — → 41.50 | 0.00 → 11.80 | 15.27 → 85.00 |
| Hentaimama | Adult test query | 1000 | No start → Complete | — → 19.50 | — → 28.50 | 0.00 → 36.08 | 85.11 → 84.75 |
| Haho | Adult test query | 256 | No start → Lookup failed | — → — | — → — | 0.00 → — | 85.02 → — |
| Haho | Adult test query | 512 | Player error → Lookup failed | — → — | — → — | 0.00 → — | 15.03 → — |
| Haho | Adult test query | 1000 | Player error → Lookup failed | — → — | — → — | 0.00 → — | 15.03 → — |

## Coverage and limits

Haho installed but live lookups failed before a playable URL was returned. The last diagnostic reproduced a timeout while fetching its episode list. HentaiHaven returned no matches for the original test query. These cases have no after playback timing. The other two adult sources used the same offscreen, muted test setup as the baseline. AnimeUnity had a single 640p rendition. AniZone played 360p variants. The other sampled sources were fixed-quality files.

The final harness recorded the current item after replacement. The original adult runs reported network timeouts at roughly 15 seconds on Hstream and Hentaimama at both lower rates. A network retry can extend the wait without starting playback. Only positive media progress counts as a start.

The full simulator build could not link the device-only libtorrent archive. The controller harness built and ran on iOS 27.2 simulators, and the full iOS device build succeeded. The new adult Low data and Buffer ahead options are separate from the default Auto benchmark. The normal and adult player checks used the release controller in a standalone app, with the simulator receiving media through a loopback relay and the adult tests using a hidden view. No video or audio was recorded.

## Results by rate

| Rate | Started before → after | Completed before → after | Compared streams |
| --- | --- | --- | --- |
| 256 | 0 → 5 | 0 → 0 | 6 |
| 512 | 2 → 5 | 1 → 3 | 6 |
| 1000 | 3 → 6 | 2 → 4 | 6 |

The comparison counts only paired streams. A completed sample covers the 36-second measurement window. It does not measure a full episode. For both AniZone titles at 1 Mbps, the original player began after the outage and the revised player began before it. This shifted some of the wait into mid-playback stalls. At 512 kbps, both AniZone trials completed and the AnimeGG sample completed with less than a second to spare.

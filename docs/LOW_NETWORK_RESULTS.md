# Saizen low-network test results

The iPhone 17 simulator ran the native player controller against a synthetic 36-second HLS clip with 144p, 240p and 360p renditions. A loopback server paced the aggregate response body at the requested rate and withheld data from second 6 to 16. Each cell is one run. Startup is the first positive playback timestamp sampled every 250 ms. Stalls are intervals with less than 10 ms of media progress after startup. The test stopped at 85 seconds. Bytes count the server response bodies, including repeated requests.

| Rate | Build | Startup (s) | Stalls (s) | Elapsed (s) | Played (s) | MB sent |
|---|---|---:|---:|---:|---:|---:|
| 256 kbps | Before | 1.79 | 73.25 | 85.04 | 10.00 | 0.94 |
| 256 kbps | After | 1.55 | 15.50 | 53.05 | 35.91 | 0.77 |
| 512 kbps | Before | 2.29 | 2.25 | 40.79 | 36.01 | 1.10 |
| 512 kbps | After | 1.06 | 4.25 | 41.31 | 36.00 | 1.13 |
| 1000 kbps | Before | 0.79 | 5.25 | 42.04 | 35.98 | 2.55 |
| 1000 kbps | After | 0.79 | 8.75 | 45.54 | 35.98 | 1.35 |

The baseline stopped at 10 seconds at 256 kbps. The verified player switched to the lowest self-contained variant at that position and reached the end. At 1 Mbps it also switched after a stall, using fewer bytes but spending longer stalled. The baseline and verified runs used the same HLS content, pacing and app controller harness. Intermediate runs with a mismatched simulator bundle identifier were discarded.

## Pages

The iPhone 18 Pro simulator loaded each route in a fresh WKWebView. The local static app bundle was served without throttling. Sample API responses shared the rate limit and paused for ten seconds starting at 0.7 seconds. The start of each measurement was the document navigation, excluding OS process launch. The ready marker was visible text for a page or search results. Schedule measures the first visible day header. Settings measures the accounts row. Downloads measures the saved section. A timeout means the marker did not appear within 33 seconds.

| Page | 256 kbps before / after (s) | 512 kbps before / after (s) | 1 Mbps before / after (s) |
|---|---:|---:|---:|
| Home | timeout / 30.07 | timeout / 18.40 | 16.22 / 14.45 |
| Anime | timeout / 15.04 | timeout / 13.29 | 18.04 / 11.96 |
| Search | timeout / 19.82 | 25.13 / 16.07 | 18.29 / 13.39 |
| Schedule | 0.51 / 0.50 | 0.49 / 0.52 | 0.48 / 0.52 |
| Downloads | 5.20 / 5.08 | 5.18 / 5.18 | 5.18 / 5.10 |
| Settings | 0.39 / 0.39 | 0.45 / 0.45 | 0.39 / 0.40 |

## Animation and error checks

Before had 13 callback gaps over 50 ms in 16280 animation frame intervals. The longest was 434 ms. The page checks recorded 0 visible alert states and 5 timeouts across 18 routes.

After had 14 callback gaps over 50 ms in 11203 animation frame intervals. The longest was 449 ms. The page checks recorded 0 visible alert states and 0 timeouts across 18 routes.

The timing includes initialization and transitions. A long callback gap alone does not establish a dropped frame in a specific animation. The simulator used sample catalogue responses and a mock bridge, so these results do not measure a third-party provider, a real cellular modem or a physical iPhone.

## Functional checks

At each rate the iPhone simulator selected the 480p MP4 over the 1080p option in Low data mode and forwarded the Buffer ahead setting. The mock Wi-Fi queue received exactly one request for episode 9. The cellular queue stayed empty. With offline mode forced, a reload showed cached title details and opened the saved episode through the bridge. These checks used simulated connection flags and a mock queue. Full episode transfers on a physical device remain unverified.

The app requests a 45-second forward buffer when Buffer ahead is enabled, compared with 12 seconds by default. These are preferences. The timed comparison used the default setting. The offline cache retains up to 12 titles and stores the full franchise graph after viewing Relations. Sidecar subtitles are cached after successful loading. List updates retry on reconnect. Live account synchronization and native offline subtitle rendering still require verification.

At 512 kbps and 1 Mbps total stall time rose by 2.00 and 3.50 seconds. The 1 Mbps run switched to a lower rendition, so the lower byte count comes with a quality trade-off. The 256 kbps baseline timed out, so its byte count covers only partial playback. These single runs describe the test workload.

## v1.5.1 optimization follow-up

Auto now starts with a 200 kbps bitrate preference. It releases the cap after three consecutive samples with at least 12 seconds of buffered video. Persistent stalls allow six seconds below 300 kbps of observed throughput and nine seconds otherwise for recovery before a self-contained lower variant is tried. Home requests Trending before the other shelves.

The previous comparison above measures the first implementation. The follow-up used the same 36-second clip, default buffer and 10-second interruption. Each after column gives the iPhone 17 and iPhone 18 Pro simulator runs, in that order. The baseline is the verified first implementation on iPhone 17.

| Rate | Startup before → after (s) | Stalls before → after (s) | Elapsed before → after (s) |
|---|---:|---:|---:|
| 256 kbps | 1.55 → 1.53 / 1.52 | 15.50 → 14.75 / 14.50 | 53.05 → 52.28 / 52.27 |
| 512 kbps | 1.06 → 1.04 / 0.77 | 4.25 → 1.50 / 1.75 | 41.31 → 38.54 / 38.52 |
| 1000 kbps | 0.79 → 0.79 / 0.78 | 8.75 → 0.00 / 0.00 | 45.54 → 36.54 / 36.53 |

At 256 kbps, the paired Home check reached Trending in 14.78 seconds, down from 24.21 seconds (39% faster). This was one cold run per build. The first implementation also recorded 30.07 seconds on an earlier cold run. The sample payload and pacing were the same. The timing covers navigation to the visible rail, with other shelves still loading.

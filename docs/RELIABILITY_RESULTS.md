# Saizen 1.5.0 playback and download checks

Measured 26 December 2026 on macOS. The live test used the production Swift resolver, JavaScriptCore modules and AVPlayer. It looked up episode 1 of ten niche titles twice in the same process. The second pass can reuse caches. These are 10 distinct titles, not 20 independent samples.

All ten titles had a source in each pass. AniZone was fastest where available. Keep all three providers enabled. AnimeGG alone covered Hyouge Mono, Nekojiru Gekijou and Shion no Ou. The slowest first pass was Shion no Ou at 16.17 seconds to a ready source and 11.02 more seconds for a frame. On the repeat those fell to 2.05 and 1.06 seconds.

The timer starts after module installation. First ready measures the first result emitted by the resolver. All finished includes waiting for slower providers. The benchmark then starts a muted player for the first source and polls for an available video buffer every 40 ms for up to 15 seconds. Frame delay is a separate measurement. The test does not time a tap on a phone, check every alternate source, verify episode identity by watching it, or measure sustained buffering.

## Live playback

Times show median / p95 in seconds. The p95 uses nearest rank.

| Run | Sources ready | Frames available | First source | All modules finished | Frame after player start |
|---|---|---|---|---|---|
| 1 | 10/10 | 10/10 | 4.17 / 16.17 | 10.69 / 16.17 | 1.41 / 11.02 |
| 2 | 10/10 | 10/10 | 2.69 / 3.85 | 3.44 / 16.09 | 0.87 / 3.46 |
| Total | 20/20 | 20/20 | 3.42 / 15.43 | 5.46 / 16.09 | 1.23 / 8.16 |

| Provider | Ready | First selected | Time to ready | Frames when first | Frame delay | Routes | Other outcomes |
|---|---|---|---|---|---|---|---|
| AnimeGG | 12/20 | 8 | 10.08 / 16.17 | 8/8 | 1.61 / 11.02 | 12 mp4 | 6 noMatch, 2 missing |
| AnimeUnity | 12/20 | 6 | 4.01 / 5.83 | 6/6 | 1.42 / 1.70 | 12 hls | 8 noMatch |
| AniZone | 6/20 | 6 | 1.52 / 3.28 | 6/6 | 0.27 / 0.30 | 6 hls | 14 noMatch |

| Run | Title | First provider | First ready (s) | All finished (s) | Frame delay (s) |
|---|---|---|---|---|---|
| 1 | Hyouge Mono | AnimeGG | 15.426 | 15.426 | 8.161 |
| 1 | Fuujin Monogatari | AnimeUnity | 4.700 | 14.110 | 1.413 |
| 1 | Gosenzo-sama Banbanzai! | AniZone | 2.743 | 5.826 | 0.292 |
| 1 | Nekojiru Gekijou Jirujiru ORIGINAL | AnimeGG | 8.089 | 8.089 | 2.152 |
| 1 | Kaze no Youjinbou | AniZone | 3.278 | 3.683 | 0.289 |
| 1 | Yomigaeru Sora: Rescue Wings | AnimeUnity | 3.818 | 12.176 | 1.397 |
| 1 | Shion no Ou: The Flowers of Hard Blood | AnimeGG | 16.167 | 16.167 | 11.022 |
| 1 | Mouryou no Hako | AnimeUnity | 4.520 | 9.311 | 1.398 |
| 1 | Porphy no Nagai Tabi | AnimeUnity | 3.598 | 7.157 | 1.702 |
| 1 | Kurau Phantom Memory | AniZone | 2.300 | 12.070 | 0.252 |
| 2 | Hyouge Mono | AnimeGG | 2.752 | 2.752 | 0.839 |
| 2 | Fuujin Monogatari | AnimeGG | 3.561 | 3.814 | 0.846 |
| 2 | Gosenzo-sama Banbanzai! | AniZone | 0.749 | 5.101 | 0.305 |
| 2 | Nekojiru Gekijou Jirujiru ORIGINAL | AnimeGG | 2.815 | 2.815 | 3.464 |
| 2 | Kaze no Youjinbou | AniZone | 0.737 | 1.613 | 0.255 |
| 2 | Yomigaeru Sora: Rescue Wings | AnimeGG | 2.629 | 3.074 | 0.889 |
| 2 | Shion no Ou: The Flowers of Hard Blood | AnimeGG | 2.051 | 2.051 | 1.061 |
| 2 | Mouryou no Hako | AnimeUnity | 3.838 | 3.838 | 1.418 |
| 2 | Porphy no Nagai Tabi | AnimeUnity | 3.850 | 3.850 | 1.697 |
| 2 | Kurau Phantom Memory | AniZone | 0.684 | 16.090 | 0.227 |

## Download results

The isolated pre-fix URLSession callback sent all 15 cases to file storage, including an empty body, HTML, HTTP 404, a truncated video and an HLS playlist. Replaying the same requests with the patched callback sent only the ten complete videos to storage. The playlist went to HLS and the four unusable responses failed.

Three consecutive automated rounds each passed 15 validation cases and 27 loopback transfers. The 81 transfers across those rounds included the following outcomes.

| Expected outcome | Count | Verification |
|---|---:|---|
| Playable local MP4 | 42/42 | Matched the 1 MiB sample byte for byte, found audio, decoded frames at 0%, 50% and 95% |
| HLS routing | 12/12 | Recognized playlists including a redirect and misleading MIME type |
| Rejection | 24/24 | Rejected expired, missing, empty, HTML, server error and truncated responses |
| Cancellation | 3/3 | Cancelled a slow URLSession transfer |

Each round included a scripted retry after a 503 and concurrent valid, invalid and playlist requests. The validation cases include simulated complete and invalid 206 responses. They do not interrupt and resume an iOS background session. The loopback fixture tests the production validator with real URLSession transfers and a temporary destination. It does not run the entire app queue.

The 12 AnimeUnity results were all classified as HLS despite extensionless URLs. The live benchmark only tested streaming. Full provider download success rates remain unmeasured. On a signed iPhone build, download one MP4 and one HLS episode, background the app, relaunch in airplane mode, play and seek near the end of each, then delete them. Check that both disappear and that unrelated Library items remain. Repeat with a cancelled transfer and Wi-Fi interrupted.

## Reproduce on macOS

Run from the repository root with Xcode command line tools and Python 3. The downloads suite binds only to loopback. The live test contacts providers and emits JSON Lines without signed media URLs.

```sh
bash scripts/reliability/downloads.sh
bash scripts/reliability/latency.sh 2 > /tmp/saizen-live.jsonl
python3 scripts/reliability/report.py /tmp/saizen-live.jsonl 2
```

The report exits unsuccessfully for incomplete or duplicate rounds, a missing first source or a missing video frame. Individual provider misses remain visible even when another provider succeeds. Percentiles describe this sample only.

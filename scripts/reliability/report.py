"""Summarize complete latency rounds, exiting nonzero on missing sources or frames."""
import json
import math
import statistics
import sys
from collections import Counter
from pathlib import Path

rows = [json.loads(line) for line in Path(sys.argv[1]).read_text().splitlines()]
titles = json.loads(Path(__file__).with_name("titles.json").read_text())
rounds = int(sys.argv[2])
expected = Counter((r, t["title"]["romaji"]) for r in range(1, rounds + 1) for t in titles)
if rounds < 1 or Counter((r["round"], r["title"]) for r in rows) != expected:
    sys.exit("Incomplete or duplicate title/round data")


def times(values):
    data = sorted(values)
    if not data:
        return "—"
    return f"{statistics.median(data):.2f} / {data[math.ceil(.95 * len(data)) - 1]:.2f}"


def name(key):
    return {"backup-animegg": "AnimeGG", "backup-animeunity": "AnimeUnity",
            "backup-anizone": "AniZone"}.get(key, key)


def first_ready(row):
    return row["ready"][row["first"]]


print("## Live playback\n")
print("Times show median / p95 in seconds. The p95 uses nearest rank.\n")
print("| Run | Sources ready | Frames available | First source | All modules finished | Frame after player start |")
print("|---|---|---|---|---|---|")
for n in [*range(1, rounds + 1), 0]:
    group = [r for r in rows if not n or r["round"] == n]
    ready = [first_ready(r) for r in group if r.get("first")]
    frames = [r["frame"] for r in group if r.get("frame") is not None]
    print(f"| {n or 'Total'} | {len(ready)}/{len(group)} | {len(frames)}/{len(group)} | "
          f"{times(ready)} | {times(r['all'] for r in group)} | {times(frames)} |")

print("\n| Provider | Ready | First selected | Time to ready | Frames when first | Frame delay | Routes | Other outcomes |")
print("|---|---|---|---|---|---|---|---|")
for key in sorted(set().union(*(r["status"] for r in rows))):
    ready = [r["ready"][key] for r in rows if key in r["ready"]]
    selected = [r for r in rows if r.get("first") == key]
    frames = [r["frame"] for r in selected if r.get("frame") is not None]
    routes = Counter(r["routes"].get(key, "unknown") for r in rows if key in r["ready"])
    missed = Counter(r["status"].get(key, "unknown") for r in rows if key not in r["ready"])
    print(f"| {name(key)} | {len(ready)}/{len(rows)} | {len(selected)} | {times(ready)} | "
          f"{len(frames)}/{len(selected)} | {times(frames)} | "
          + ", ".join(f"{v} {k}" for k, v in routes.items()) + " | "
          + ", ".join(f"{v} {k}" for k, v in missed.items()) + " |")

print("\n| Run | Title | First provider | First ready (s) | All finished (s) | Frame delay (s) |")
print("|---|---|---|---|---|---|")
for r in rows:
    ready = f"{first_ready(r):.3f}" if r.get("first") else "missing"
    frame = f"{r['frame']:.3f}" if r.get("frame") is not None else "missing"
    print(f"| {r['round']} | {r['title']} | {name(r.get('first', '—'))} | {ready} | {r['all']:.3f} | {frame} |")
if any(not r.get("first") or r.get("frame") is None for r in rows):
    sys.exit("Missing source or video frame")

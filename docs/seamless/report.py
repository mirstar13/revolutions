"""Summarize live frame windows from timing.gd. Reject partial or mismatched runs."""
import argparse
from collections import Counter
import csv
import json
from math import ceil, isfinite
from pathlib import Path
from statistics import median

LINKS = {"clinic.entry": ("clinic.street", "clinic.intake"),
         "court.entry": ("clinic.street", "court.1"),
         "court.stairs": ("court.1", "court.2"),
         "workshop.stairs": ("clinic.street", "workshop.office"),
         "quay.slip": ("clinic.street", "salt.house")}


def read(path):
    lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
    if any("ERROR:" in s or "Movie Maker mode" in s for s in lines):
        raise ValueError(f"{path} contains errors or a capture")
    (run,) = [json.loads(s[7:]) for s in lines if s.startswith("TIMING ")]
    windows = [json.loads(s[7:]) for s in lines if s.startswith("WINDOW ")]
    if not (run["events"] == len(windows) == run["passes"] * 10 and run["rejected"] == 0):
        raise ValueError(f"Incomplete run {path}")
    if run["method"] != "gl_compatibility" or run["campaign"] not in (7, 8):
        raise ValueError(f"Unexpected renderer or campaign in {path}")
    for n in range(1, run["passes"] + 1):
        for link in LINKS:
            pair = [e for e in windows if e["link"] == link and e["pass"] == n]
            a, b = LINKS[link]
            if [(e["from"], e["to"]) for e in pair] != [(a, b), (b, a)]:
                raise ValueError(f"Incomplete round trip {n} for {link}")
            for event in pair:
                if len(event["frames"]) != 9 or any(len(f) != 6 or f[0] <= 0 or f[1] <= 0 or
                                                    not all(map(isfinite, f)) for f in event["frames"]):
                    raise ValueError(f"Invalid frame sample for {link}")
    return run, windows


def stats(run, windows, link, visit):
    selected = [e for e in windows if link in (e["link"], "all")]
    group = [e for e in selected if (e["pass"] == 1) == (visit == "first")]
    frames = [f for e in group for f in e["frames"]]
    ms, draws, active, cast, light, memory = zip(*frames)
    # Compare like endpoints, after the first and last complete round trip.
    growth = selected[-1]["frames"][-1][5] - selected[1]["frames"][-1][5] if link != "all" else None
    crossing = [e["frames"][4][0] for e in group]
    return dict(campaign=int(run["campaign"]), view=run["view"], link=link, visit=visit,
                crossings=len(group), frames=len(ms), median_ms=median(ms),
                p95_ms=sorted(ms)[ceil(.95 * len(ms)) - 1], maximum_ms=max(ms),
                crossing_median_ms=median(crossing), crossing_maximum_ms=max(crossing),
                median_draws=median(draws), peak_draws=max(draws), active_physics_max=max(active),
                physical_cast_max=max(cast), lightweight_max=max(light), static_peak_mib=max(memory),
                repeat_delta_mib=growth if visit == "repeat" else None)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("logs", nargs="+", type=Path)
    parser.add_argument("--csv", type=Path)
    args = parser.parse_args()
    conditions = None
    seen = Counter()
    rows = []
    runs = []
    for path in args.logs:
        run, windows = read(path)
        key = (run["campaign"], run["view"])
        seen[key] += 1
        config = {k: run[k] for k in ("renderer", "method", "scale", "audio", "resolution", "passes")}
        if conditions is not None and conditions != config or seen[key] > 1:
            raise ValueError(f"Mismatched conditions or duplicate run {path}")
        conditions = config
        runs.append({k: round(v, 3) if isinstance(v, float) else v for k, v in run.items()})
        print(json.dumps(run, sort_keys=True))
        for link in ("all", *LINKS):
            for visit in ("first", "repeat"):
                row = stats(run, windows, link, visit)
                rows.append({k: round(v, 3) if isinstance(v, float) else v for k, v in row.items()})
                if link == "all":
                    print("{view} v{campaign} {visit} n={frames} median={median_ms:.2f} "
                          "P95={p95_ms:.2f} max={maximum_ms:.2f} ms draws={median_draws:.0f} "
                          "cast={physical_cast_max} peak={static_peak_mib:.2f} MiB".format(**row))
    if args.csv:
        for path, data in [(args.csv, rows), (args.csv.with_name("runs.csv"), runs)]:
            with path.open("w", newline="", encoding="utf-8") as file:
                table = csv.DictWriter(file, fieldnames=data[0], lineterminator="\n")
                table.writeheader()
                table.writerows(data)


if __name__ == "__main__":
    main()

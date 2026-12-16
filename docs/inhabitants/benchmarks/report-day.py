"""Print and check the recorded distributions of a complete inhabitants_benchmark day."""

import argparse
import json
from pathlib import Path


def report(path):
    raw = path.read_bytes()
    # Windows PowerShell 5 Tee-Object and PowerShell 7 use different encodings.
    encoding = "utf-16" if raw.startswith((b"\xff\xfe", b"\xfe\xff")) else "utf-8-sig"
    lines = raw.decode(encoding).splitlines()
    if "Living inhabitants passed" not in lines or any(
        line.lstrip().startswith(("SCRIPT ERROR:", "ERROR:")) for line in lines
    ):
        raise ValueError("the guided route failed or did not finish")
    days = [json.loads(s.split(" ", 1)[1]) for s in lines if s.startswith("RESIDENT_DAY ")]
    if len(days) != 1:
        raise ValueError("expected one complete RESIDENT_DAY record")
    day = days[0]
    samples = {}
    for line in lines:
        if line.startswith("RESIDENT_SAMPLE "):
            _, key, value = line.split(" ", 2)
            if key in samples:
                raise ValueError(f"duplicate sample {key}")
            samples[key] = json.loads(value)
    floors = ["court.2", "court.1", "clinic.street", "clinic.intake", "workshop.office"]
    frames = day["frames"]
    if day["accepted_batches"] != 80 or any(
        samples[key]["n"] != 80 for key in ["core_residents_us", "bridge_us"]
    ):
        raise ValueError("incomplete clock")
    if day["rejected"] or day["activity"]["failures"]:
        raise ValueError("rejections or activity failures in the recorded day")
    if sum(samples[f + ".physical"]["n"] for f in floors) != frames:
        raise ValueError("floor counts do not cover the day")
    for floor in floors:
        required = ["light", "abstract"]
        if day["rendered"]:
            required.extend(["frame_ms", "draws"])
        count = samples[floor + ".physical"]["n"]
        if any(samples[floor + "." + k]["n"] != count for k in required):
            raise ValueError(f"incomplete counts for {floor}")
    if samples["execution_us"]["n"] != frames or (
        day["rendered"] and samples["frame_ms"]["n"] != frames
    ):
        raise ValueError("incomplete frame sample")

    def pair(key):
        if key not in samples:
            return "-"
        row = samples[key]
        return f'{row["median"]:.2f} / {row["p95"]:.2f}'

    mode = "rendered" if day["rendered"] else "headless"
    print(f'\n{path} ({mode}, {frames} frames)')
    print(f'Commands {int(day["accepted_total"])} accepted, {day["accepted_batches"]} batches, '
          f'{day["rejected"]} rejected, {day["activity_events"]} activity events')
    print(f'Paths {day["paths"]}, physical crossings {day["physical_crossings"]}, '
          f'all crossings {day["activity"]["crossings"]}, completions {day["activity"]["completions"]}')
    print("Median / P95 for each metric")
    print("| Space | Frame ms | Draws | Autonomous | Following | Physical | Light | Abstract |")
    print("|---|---:|---:|---:|---:|---:|---:|---:|")
    for floor in floors:
        keys = ["frame_ms", "draws", "autonomous", "following", "physical", "light", "abstract"]
        print("|", floor, "|", " | ".join(pair(floor + "." + k) for k in keys), "|")
    for key in ["frame_ms", "execution_us", "path_us_per_active_frame", "grid_build_us",
                "projection_us", "bridge_us", "core_residents_us", "core_player_us", "core_settlement_us"]:
        if key in samples:
            row = samples[key]
            print(f'{key}  {pair(key)}  max {row["max"]}  n {row["n"]}')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("logs", nargs="+", type=Path)
    for path in parser.parse_args().logs:
        try:
            report(path)
        except (ValueError, KeyError, OSError) as exc:
            parser.error(f"{path}  {exc}")


if __name__ == "__main__":
    main()

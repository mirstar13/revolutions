#!/usr/bin/env python3
"""Review Velin v7 on the local display. Add --integrated for three doorway walks."""

import argparse
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys
import tempfile


ROOT = Path(__file__).resolve().parents[1]


def measure(command, log):
    env = os.environ.copy()
    for key in ("RESIDENT_SHOTS", "REVOLUTION_INHABITANTS_SMOKE_SAVE"):
        env.pop(key, None)
    print("Running", log.stem, flush=True)
    with log.open("wb") as stream:
        result = subprocess.run(command, cwd=ROOT, env=env, stdout=stream,
                                stderr=subprocess.STDOUT, timeout=1800)
    lines = log.read_text(encoding="utf-8", errors="replace").splitlines()
    if result.returncode or any(line.lstrip().startswith(("SCRIPT ERROR:", "ERROR:")) for line in lines):
        raise ValueError(f"exit {result.returncode} or engine error in {log.name}")
    return lines


def read_metric(lines, prefix):
    matches = [line[len(prefix):] for line in lines if line.startswith(prefix)]
    if len(matches) != 1:
        raise ValueError(f"Expected one {prefix}record, found {len(matches)}")
    return json.loads(matches[0])


def ordinary(label, values):
    return (f"{label} ordinary frames (n={values['n']})   "
            f"median {values['median']:.3f} ms   P95 {values['p95']:.3f} ms")


def review(args, destination, summary):
    steps = ["commit", "rustc", "cargo", "godot", "build", "import", "incident", "district-day", "day-check"]
    probes = ["probe-1", "probe-2", "probe-3"] if args.integrated else []
    steps.extend(probes)
    status = dict.fromkeys(steps, "MISSING")

    def run(name, command):
        status[name] = "FAILED"
        return measure(command, destination / (name + ".log"))

    def version(name, command, expected=""):
        value = " ".join(run(name, command))
        summary.append(f"{name} {value}")
        if not value.startswith(expected) or not value:
            raise ValueError(f"Expected {name} {expected}")
        status[name] = "PASS"

    reference = []

    def settings(data):
        actual = [data[k] for k in ("renderer", "method", "audio", "resolution", "scale")]
        if not reference:
            summary.append(f"{actual[0]}   {actual[1]}   {actual[2]} audio   window {actual[3]}   scale {actual[4]}")
            reference.extend(actual)
        window = "(" + args.resolution.replace("x", ", ") + ")"
        expected = ["gl_compatibility", "Dummy", window, 0.75]
        if actual != reference or not actual[0] or actual[1:] != expected:
            raise ValueError(f"Unexpected or mismatched settings {actual}")

    try:
        if args.integrated or (ROOT / ".git").exists():
            version("commit", ["git", "rev-parse", "HEAD"])
        else:
            status["commit"] = "unavailable in archive"
        version("rustc", ["rustc", "--version"], "rustc 1.100.1 ")
        version("cargo", ["cargo", "--version"])
        version("godot", [args.godot, "--version"], "4.7.2.stable")
        run("build", ["cargo", "build", "--locked", "-p", "godot-extension"])
        status["build"] = "PASS"
        run("import", [sys.executable, "tools/prepare-godot.py", "--godot", args.godot])
        status["import"] = "PASS"
        command = [args.godot, "--path", "frontends/godot", "--rendering-method", "gl_compatibility",
                   "--resolution", args.resolution, "--disable-vsync", "--audio-driver", "Dummy"]
        route = run("incident", [*command, "--fixed-fps", "60", "--script", "incident_review.gd",
                                 "--", "--timing-no-saves"])
        incident = read_metric(route, "INCIDENT ")
        settings(incident)
        if (incident["campaign"] != 7 or incident["capture"] or incident["checkpoint_mode"] != "skipped"
                or set(incident["checkpoints"]) != {"notice", "issued", "seal", "escape"}
                or any(c["write_us"] for c in incident["checkpoints"].values())
                or incident["accepted"] != 20 or incident["rejected"]
                or incident["samples"]["ordinary_frame_ms"]["n"] != 3666
                or incident["samples"]["native_us.residents"]["n"] != 20
                or set(incident["mounts"]) != {"opening_to_street", "salt.house", "clinic.street"}
                or "Velin incident passed []" not in route):
            raise ValueError("Incomplete incident or unexpected timing mode")
        summary.append("Velin v7 rescue and return to work   20 accepted batches   0 rejected   4 writes skipped")
        summary.append(ordinary("Incident (60 Hz)", incident["samples"]["ordinary_frame_ms"]))
        for event, timing in incident["mounts"].items():
            summary.append(f"Incident   {event}   {timing['first_frame_ms']:.3f} ms")
        status["incident"] = "PASS"

        day = run("district-day", [*command, "--fixed-fps", "20", "--script", "inhabitants_benchmark.gd"])
        district = read_metric(day, "RESIDENT_ROUTE ")
        settings(district)
        result = read_metric(day, "RESIDENT_DAY ")
        values = read_metric(day, "RESIDENT_SAMPLE ordinary_frame_ms ")
        if (not result["rendered"] or result["frames"] != 4800 or values["n"] != 4792
                or len(district["transitions"]) != 8 or result["activity"]["completions"] != 8
                or result["activity"]["interruptions"] != 2 or result["activity"]["resumptions"] != 1):
            raise ValueError("Unexpected district coverage or outcome")
        initial = district["initial_interval"]
        if initial["space"] != "court.2" or initial["pre_to_post_us"] <= 0 or any(
                event["pre_to_post_us"] <= 0 for event in district["transitions"]):
            raise ValueError("Missing day draw callback timings")
        status["district-day"] = "PASS"
        run("day-check", [sys.executable, "docs/inhabitants/benchmarks/report-day.py",
                          str(destination / "district-day.log")])
        status["day-check"] = "PASS"
        summary.append(f"Day   {result['accepted_total']} accepted commands   80 batches   0 rejected   {result['activity']}")
        summary.append(ordinary("District day (20 Hz)", values))
        summary.append(f"Day   initial upstairs interval   {initial['first_frame_ms']:.3f} ms")
        for event in district["transitions"]:
            summary.append(f"Day   {event['from']} -> {event['to']}   {event['first_frame_ms']:.3f} ms"
                           f"   pre to post draw {event['pre_to_post_us'] / 1000:.3f} ms")

        for name in probes:
            lines = run(name, [*command, "--fixed-fps", "20", "--script",
                               (ROOT / "docs/acceptance/transitions.gd").as_posix()])
            probe = read_metric(lines, "PROBE ")
            settings(probe)
            events = probe["events"]
            if (any(e["pre_to_post_us"] <= 0 for e in events)
                    or probe["campaign"] != 7 or probe["rejected"] or probe["accepted"] != 8
                    or [e["to"] for e in events] != ["opening_to_street"] +
                    ["clinic.intake", "clinic.street"] * 2 + ["court.1", "clinic.street"] * 2):
                raise ValueError("Incomplete doorway probe")
            summary.append(f"{name} (20 Hz)   {probe['accepted']} batches   0 rejected   first draw ms")
            for i, event in enumerate(events):
                mode = "warm" if i in (3, 4, 7, 8) else "first"
                summary.append(f"  {mode} {event['from']} -> {event['to']}   {event['first_frame_ms']:.3f}")
            status[name] = "PASS"
    finally:
        summary.extend(f"{name} {state}" for name, state in status.items())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    default = "Godot_v4.7.2-stable_win64_console.exe" if os.name == "nt" else "godot"
    parser.add_argument("--godot", default=default, help="Godot 4.7.2 console executable")
    parser.add_argument("--resolution", default="1280x800")
    parser.add_argument("--integrated", action="store_true", help="Include three cold processes with warm repeats")
    args = parser.parse_args()
    destination = Path(tempfile.mkdtemp(prefix="velin-m27h-")).resolve()
    print("Review directory", destination, flush=True)
    mode = "integrated" if args.integrated else "two routes"
    summary = [f"Velin v7 {mode}   {platform.system()} {platform.release()}   Python {platform.python_version()}",
               f"Requested {args.resolution}   debug extension   VSync off requested   --timing-no-saves",
               "First draw intervals in ms. Raw *_us fields in microseconds. No image capture."]
    try:
        review(args, destination, summary)
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError, KeyboardInterrupt) as exc:
        summary.append(f"FAILED {type(exc).__name__} {exc}")
        return 1
    finally:
        report = "\n".join(summary) + "\n"
        (destination / "summary.txt").write_text(report, encoding="utf-8")
        archive = shutil.make_archive(str(destination), "zip", destination)
        print(report, "Results in", archive)
    return 0


if __name__ == "__main__":
    sys.exit(main())

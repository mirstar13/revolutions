#!/usr/bin/env python3
"""Time one Velin v7 incident and one district day in separate Godot processes."""

import argparse
import json
import os
from pathlib import Path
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
        result = subprocess.run(command, cwd=ROOT, env=env, stdout=stream, stderr=subprocess.STDOUT)
    lines = log.read_text(encoding="utf-8", errors="replace").splitlines()
    if result.returncode or any(line.lstrip().startswith(("SCRIPT ERROR:", "ERROR:")) for line in lines):
        sys.exit(f"Review failed. See {log}")
    return lines


def read_metric(lines, prefix):
    for line in lines:
        if line.startswith(prefix):
            return json.loads(line[len(prefix):])
    sys.exit(f"Missing Godot result {prefix}")


def ordinary(label, values):
    return (f"{label} ordinary frames (n={values['n']})   "
            f"median {values['median']:.3f} ms   P95 {values['p95']:.3f} ms")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    default = "Godot_v4.7.2-stable_win64_console.exe" if os.name == "nt" else "godot"
    parser.add_argument("--godot", default=default, help="Godot 4.7.2 console executable")
    parser.add_argument("--resolution", default="1280x800")
    args = parser.parse_args()
    version = subprocess.check_output([args.godot, "--version"], text=True).strip()
    if not version.startswith("4.7.2.stable"):
        sys.exit(f"Expected Godot 4.7.2 stable, found {version}")
    destination = Path(tempfile.mkdtemp(prefix="velin-m27g-"))
    print("Review directory", destination, flush=True)
    subprocess.run(["cargo", "build", "--locked", "-p", "godot-extension"], cwd=ROOT, check=True)
    subprocess.run([sys.executable, "tools/prepare-godot.py", "--godot", args.godot], cwd=ROOT, check=True)
    command = [args.godot, "--path", "frontends/godot", "--rendering-method", "gl_compatibility",
               "--resolution", args.resolution, "--disable-vsync", "--audio-driver", "Dummy"]
    route = measure([*command, "--fixed-fps", "60", "--script", "incident_review.gd",
                     "--", "--timing-no-saves"], destination / "incident.log")
    incident = read_metric(route, "INCIDENT ")
    if incident["campaign"] != 7 or incident["capture"] or incident["checkpoint_mode"] != "skipped":
        sys.exit("Expected Velin v7 timing mode with temporary incident saves skipped.")
    day = measure([*command, "--fixed-fps", "20", "--script", "inhabitants_benchmark.gd"],
                  destination / "district-day.log")
    district = read_metric(day, "RESIDENT_ROUTE ")
    settings = ("renderer", "method", "audio", "resolution", "scale")
    if any(district[key] != incident[key] for key in settings):
        sys.exit("Different render or audio settings across runs. See the two logs.")
    summary = [
        f"Velin v7   Godot {version}   debug extension   VSync off requested",
        f"{district['renderer']}   {district['method']}   {district['audio']} audio",
        f"Window {district['resolution']}   configured 3D scale {district['scale']}",
        f"Incident temporary saves {incident['checkpoint_mode']} ({len(incident['checkpoints'])})",
        ordinary("Incident (60 Hz)", incident["samples"]["ordinary_frame_ms"]),
        ordinary("District day (20 Hz)", read_metric(day, "RESIDENT_SAMPLE ordinary_frame_ms ")),
        "First draw intervals",
    ]
    for event, timing in incident["mounts"].items():
        summary.append(f"Incident   {event}   {timing['first_frame_ms']:.3f} ms")
    for event in district["transitions"]:
        summary.append(f"Day   {event['from']} -> {event['to']}   {event['first_frame_ms']:.3f} ms")
    report = "\n".join(summary) + "\n"
    (destination / "summary.txt").write_text(report, encoding="utf-8")
    print(report, "Results in", destination)


if __name__ == "__main__":
    main()

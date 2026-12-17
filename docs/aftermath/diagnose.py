"""Linux follow-up for a long first mount and variable CLI wall-clock tails."""
import argparse
import math
from pathlib import Path
import re
import resource
import subprocess
import time


def measure(versions, count, operation, labels):
    # Rotate first position and discard one warm-up per version.
    samples = {v: [] for v in versions}
    for r in range(count + 1):
        for i in range(len(versions)):
            version = versions[(r + i) % len(versions)]
            values = operation(version)
            if r:
                samples[version].append(values)
    print("version,operation,n,median_us,p95_us")
    for version, observations in samples.items():
        for label, values in zip(labels, zip(*observations)):
            ordered = sorted(values)
            median = ordered[count // 2]
            tail = ordered[math.ceil(0.95 * count) - 1]
            print(f"{version},{label},{count},{median:.3f},{tail:.3f}")


def startup(version):
    command = ["godot", "--headless", "--path", "frontends/godot", "--fixed-fps", "60",
               "--script", current / "docs/incident/startup.gd"]
    log = subprocess.check_output(command, cwd=trees[version], text=True)
    return tuple(map(int, re.search(r"mount_us=(\d+) ready_us=(\d+)", log).groups()))


def child_time():
    times = resource.getrusage(resource.RUSAGE_CHILDREN)
    return (times.ru_utime + times.ru_stime) * 1e6


def cli(version):
    campaign = "velin-v6" if version == "6-on-current" else "velin"
    args = [trees[version] / "target/release/sim-cli", "run", "--campaign", campaign,
            "--seed", "42", "--days", "1000"]
    before = child_time()
    start = time.perf_counter_ns()
    subprocess.run(args, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return (time.perf_counter_ns() - start) / 1000, child_time() - before


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline", type=Path)
    parser.add_argument("mode", choices=["startup", "cli"])
    options = parser.parse_args()
    current = Path(__file__).resolve().parents[2]
    trees = {"6": options.baseline.resolve(), "7": current, "6-on-current": current}
    if options.mode == "startup":
        measure(["6", "7"], 21, startup, ("mount", "ready"))
    else:
        measure(["6", "7", "6-on-current"], 41, cli, ("cli1000_wall", "cli1000_cpu"))

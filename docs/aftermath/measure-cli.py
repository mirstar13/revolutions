"""Time stock release CLI processes in alternating order against a V6 archive."""
import argparse
import json
from pathlib import Path
import subprocess
from time import perf_counter_ns


def measure(executables):
    print("version,days,events,median_us,p95_us,digest")
    for days in (7, 30, 1000):
        runs = []
        for version, binary in enumerate(executables, 6):
            args = [binary.resolve(strict=True), "run", "--campaign", "velin",
                    "--seed", "42", "--days", str(days)]
            campaign = json.loads(subprocess.check_output(args, stderr=subprocess.PIPE))
            if campaign["state"]["tick"] != days:
                raise ValueError("Wrong day")
            runs.append((version, args, len(campaign["events"]), campaign["digest"], []))
        for index in range(21):
            for _, args, _, _, times in runs[::1 if index % 2 == 0 else -1]:
                start = perf_counter_ns()
                subprocess.run(args, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                times.append((perf_counter_ns() - start) / 1000)
        for version, _, events, digest, times in runs:
            times.sort()
            print(f"{version},{days},{events},{times[10]:.3f},{times[19]:.3f},{digest}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline", type=Path)
    parser.add_argument("current", type=Path)
    options = parser.parse_args()
    measure((options.baseline, options.current))

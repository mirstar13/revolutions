"""Alternate two release CLIs against the identical pre-locker, seven-day input."""

import argparse
import gzip
import hashlib
import math
import statistics
import subprocess
import tempfile
import time
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    args = parser.parse_args()
    binaries = {"before": args.before.resolve(), "after": args.after.resolve()}
    samples = {key: [] for key in binaries}
    reference = None
    with tempfile.TemporaryDirectory() as directory:
        slot = Path(directory) / "week.db"
        slot.write_bytes(gzip.decompress(Path(__file__).with_name("week.db.gz").read_bytes()))
        print("save_sha256", hashlib.sha256(slot.read_bytes()).hexdigest())
        for trial in range(22):
            order = reversed(binaries) if trial % 2 else binaries
            for key in order:
                start = time.perf_counter_ns()
                result = subprocess.run(
                    [binaries[key], "replay", "--save", slot], capture_output=True, check=True
                )
                elapsed = (time.perf_counter_ns() - start) / 1_000_000
                if reference is None:
                    reference = result.stdout
                    print(reference.decode().strip())
                if reference != result.stdout:
                    raise RuntimeError("The replays disagree")
                if trial:
                    samples[key].append(elapsed)
    for key, times in samples.items():
        p95 = sorted(times)[math.ceil(len(times) * .95) - 1]
        print(key, "wall_ms", times, "median", statistics.median(times), "p95", p95)


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Verify the playable Velin campaign, capture player views or time real draws."""

import argparse
from contextlib import closing
import gzip
import json
import os
from pathlib import Path
import re
import sqlite3
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
GODOT_PROJECT = Path("frontends/godot")
BASE = "c0b50fc2c0e0a7f767c08be6c7680894e509540e"
CLI = ROOT / "target/debug" / ("sim-cli.exe" if os.name == "nt" else "sim-cli")
LEGACY = """smoke yard_smoke district_smoke workshop_smoke companion_smoke civic_smoke
quay_smoke quarter_smoke inventory_smoke lending_smoke cooperative_smoke fixture_smoke
foundry_smoke motion_smoke echo_smoke salt_house_smoke living_smoke population_smoke
architecture_smoke inhabitants_smoke continuity_smoke recovery_smoke incident_smoke
incident_continuity_smoke consequences_smoke""".split()
ROUTES = {
    "clinic": "seamless_smoke",
    "clinic-case": "clinic_case_smoke",
    "refusal": "refused_walk_smoke",
    "watch-street": "clinic_watch_smoke",
    "watch-inside": "clinic_watch_smoke --inside",
    "glass": "window_smoke --clinic",
    "window": "window_smoke",
    "district-walk": "district_walk_smoke",
    "court": "flights_smoke",
    "works": "flights_smoke --works",
    "quiet": "slip_smoke",
    "boundary": "slip_boundary_smoke",
    "withdraw": "slip_smoke --withdraw",
    "rescue": "slip_smoke --rescue",
    "slip-case": "slip_case_smoke",
    "delivery": "delivery_walk_smoke",
    "shared-delivery": "delivery_walk_smoke --together",
    "aftercare": "delivery_walk_smoke --aftercare",
    "restore-clinic": "continuity_walk_smoke",
    "restore-court": "continuity_walk_smoke --stairs",
    "restore-works": "continuity_walk_smoke --works",
    "loops": "passage_loops_smoke",
}
FILMS = ["watch-street", "watch-inside", "court", "works", "quiet"]
ERROR = re.compile(r"(^|\s)(SCRIPT )?ERROR:", re.M)


def require(ok, message):
    if not ok:
        raise ValueError(message)


class Review:
    def __init__(self, args):
        self.args = args
        if args.out:
            args.out.mkdir(parents=True, exist_ok=True)
        self.out = Path(tempfile.mkdtemp(prefix="velin-m28a-", dir=args.out)).resolve()
        self.saves = self.out / "saves"
        self.saves.mkdir()
        self.env = {k: v for k, v in os.environ.items()
                    if not k.startswith(("VELIN_", "REVOLUTION_", "REVOLUTIONS_SEAMLESS_", "WATCH_"))
                    and k not in ("V4_SAVE", "CROWD", "PEOPLE", "RESIDENT_SHOTS")}
        self.godot = str(Path(args.godot).resolve()) if Path(args.godot).is_file() else args.godot
        self.summary = []
        print("Isolated outputs", self.out, flush=True)

    def note(self, message):
        self.summary.append(message)
        print(message, flush=True)
        (self.out / "summary.txt").write_text("\n".join(self.summary) + "\n", encoding="utf-8")

    def run(self, name, command, *, env=None, cwd=ROOT, success=None, timeout=1800):
        log = self.out / (name + ".log")
        print("Running", name, flush=True)
        with log.open("wb") as stream:
            result = subprocess.run(command, cwd=cwd, env={**self.env, **(env or {})},
                                    stdout=stream, stderr=subprocess.STDOUT, timeout=timeout)
        output = log.read_text(encoding="utf-8", errors="replace")
        if result.returncode or ERROR.search(output) or (success and success not in output):
            print(output[-2400:], file=sys.stderr)
            raise ValueError(f"{name} failed (exit {result.returncode}, expected {success!r}). See {log}")
        return output

    def prepare(self, root=ROOT, prefix=""):
        if self.args.prepared:
            return
        self.run(prefix + "build", ["cargo", "build", "--locked", "-p", "godot-extension",
                                    "-p", "sim-cli"], cwd=root)
        self.run(prefix + "import", [sys.executable, "tools/prepare-godot.py", "--godot", self.godot],
                 cwd=root)

    def headless(self, name, script, *args, env=None, hz=60, success=None):
        return self.run(name, [self.godot, "--headless", "--path", GODOT_PROJECT,
                               "--fixed-fps", str(hz), "--script", script, "--", *args],
                        env=env, success=success)

    def replay(self, path):
        output = self.run("replay-" + path.stem, [CLI, "replay", "--save", path],
                          success="Replay matched:")
        with closing(sqlite3.connect(path.as_uri() + "?mode=ro", uri=True)) as db:
            digest, = db.execute("SELECT digest FROM metadata WHERE id=1").fetchone()
        require(f"digest={digest}" in output, f"Replay digest mismatch for {path.name}")
        return digest

    def snapshots(self):
        originals = {}
        for v in (5, 6, 7):
            dest = self.out / f"v{v}-start.db"
            self.run(f"start-v{v}", [CLI, "run", "--campaign", f"velin-v{v}", "--days", "0",
                                     "--save", dest])
            originals[v] = dest
        return originals

    def walk(self, archives):
        env = {"REVOLUTIONS_SEAMLESS_DIR": str(self.saves)}
        archived = self.headless("archive-switch", "archive_walk_smoke.gd", *archives.values(),
                      env=env, success="WALK RESULT archives first")
        require(archived.count("ARCHIVE ") == len(archives) and
                all(f"version={v}" in archived for v in archives), "Incomplete historical loads")
        for route, spec in ROUTES.items():
            script, *flags = spec.split()
            for view in ("first", "third"):
                name = route + "-" + view
                extra = ["--third"] if view == "third" else []
                log = self.headless(name, script + ".gd", *flags, *extra, env=env,
                                    success=f"WALK RESULT {route} {view} ")
                require("failures=0" in log and (self.saves / (name + ".db")).is_file(),
                        f"Missing proof for {name}")
                if route == "loops":
                    require(log.count("trips=3") == 5, "Incomplete multi-link circuits")
                self.note(next(s for s in log.splitlines() if s.startswith("WALK RESULT ")))
        self.headless("resident-watch", "district_watch.gd", "--inspect-residents",
                      env={"WATCH_SAVE": str(self.saves / "district.db"),
                           "WATCH_DAYS": str(self.args.days),
                           "VELIN_V8_MILLENNIUM_SAVE": str(self.saves / "millennium.db")},
                      success="Unattended district passed")
        self.run("native-digest", ["cargo", "test", "--locked", "-p", "sim-cli", "--test",
                                   "cli", "seamless_velin_1000_day_digest"],
                 env={"VELIN_V8_MILLENNIUM_SAVE": str(self.saves / "millennium.db")},
                 success="1 passed")
        digests = {p.stem: self.replay(p) for p in sorted(self.saves.glob("*.db"))}
        require(digests["loops-first"] == digests["loops-third"], "View changed the repeated walk")
        require("district" in digests and "millennium" in digests and "archives-first" in digests,
                "Missing observer, millennium or archive save")
        self.note(f"{len(digests)} native saves replayed and compared")
        (self.out / "digests.json").write_text(json.dumps(digests, indent=2) + "\n", encoding="utf-8")

    def history(self, archives):
        path = self.out / "history"
        path.mkdir()
        (path / "aftermath").mkdir()
        env = {"VELIN_INCIDENT_DIR": str(path), "VELIN_AFTERMATH_DIR": str(path / "aftermath"),
               "VELIN_MILLENNIUM_SAVE": str(path / "v7.db"),
               "REVOLUTION_RESIDENT_CASE_SAVE": str(path / "borrowed.db"),
               "REVOLUTION_RESIDENT_OFFICE_SAVE": str(path / "office.db")}
        for v in (5, 6):
            env[f"VELIN_V{v}_START_SAVE"] = str(archives[v])
            env[f"VELIN_V{v}_MILLENNIUM_SAVE"] = str(path / f"v{v}.db")
        exports = "inhabitants yard quay quarter inventory lending cooperative".split()
        for name in exports:
            env["REVOLUTION_" + name.upper() + "_SMOKE_SAVE"] = str(path / (name + ".db"))
        test = ["cargo", "test", "--locked", "-p", "sim-cli", "--test", "cli"]
        self.run("resident-fixtures", [*test, "resident_"], env=env)
        for suite in LEGACY:
            self.headless(suite, suite + ".gd", env=env)
        self.run("incident", [sys.executable, "tools/verify-incident.py", path])
        self.run("aftermath", [sys.executable, "tools/verify-aftermath.py", path / "aftermath",
                               "--godot", self.godot])
        self.run("fixture-digests", [*test, "velin_1000_day_digest"], env=env)
        for name in [*exports, "borrowed.db.after"]:
            self.replay(path / (name + ".db"))
        env["REVOLUTION_INHABITANTS_SMOKE_SAVE"] = str(path / "slow.db")
        self.headless("slow", "inhabitants_benchmark.gd", env=env, hz=8)
        self.run("check-slow", [sys.executable, "docs/inhabitants/benchmarks/report-day.py",
                                self.out / "slow.log"])
        self.replay(path / "slow.db")
        source = ROOT / "docs/inhabitants/benchmarks"
        archive = path / "v4.db"
        archive.write_bytes(gzip.decompress((source / "legacy.db.gz").read_bytes()))
        self.headless("legacy", source / "probes/legacy.gd", "--inspect-residents",
                      env={**env, "V4_SAVE": str(archive)}, success="Closed the inspector")
        self.replay(path / "v4.db.after.db")
        self.run("runner-failure", [sys.executable, "docs/acceptance/runner-failure.py"])
        integrated = self.headless("campaign", ROOT / "docs/acceptance/campaign.gd",
                                   success="Civic aftermath passed")
        stages = "notice issued seal escape reserved filed pending account corroborated published".split()
        expect = "Velin incident passed " + json.dumps(stages)
        require(expect in integrated, "Incomplete integrated v7 checkpoints")
        output = self.headless("checkpoints", ROOT / "docs/atmosphere/checkpoint_probe.gd",
                               success="writes=4")
        require("writes=0" in output and output.index("writes=0") < output.index("writes=4"),
                "Unexpected checkpoint writes")
        self.note("Historical campaign, incident, civic, standalone action and CLI checks passed")

    def capture(self):
        for route in self.args.route or FILMS:
            script, *flags = ROUTES[route].split()
            for view in self.args.views:
                name = route + "-" + view
                movie = self.out / (name + ".avi")
                export = self.saves / name
                export.mkdir()
                extra = ["--third"] if view == "third" else []
                self.run(name, [self.godot, "--path", GODOT_PROJECT, "--rendering-method",
                                "gl_compatibility", "--resolution", "1280x800", "--disable-vsync",
                                "--audio-driver", "Dummy", "--write-movie", movie, "--fixed-fps", "24",
                                "--script", script + ".gd", "--", *flags, *extra],
                         env={"REVOLUTIONS_SEAMLESS_DIR": str(export)},
                         success=f"WALK RESULT {route} {view} ", timeout=5400)
                require(movie.stat().st_size > 0, "Empty movie")
                self.replay(export / (name + ".db"))
                self.note(f"Recorded {movie.name} at 24 fps with the production {view}-person camera")

    def benchmark(self):
        projects = []
        if self.args.baseline:
            old = self.args.baseline.resolve()
            sha = self.run("baseline-ref", ["git", "rev-parse", "HEAD"], cwd=old)
            require(sha.strip() == BASE, "Baseline checkout must be the reviewed M2.7H commit")
            status = self.run("baseline-status", ["git", "status", "--porcelain", "--untracked-files=no"],
                              cwd=old)
            require(not status.strip(), "Use a clean baseline checkout")
            self.prepare(old, "old-")
            projects.append((7, old))
        projects.append((8, ROOT))
        paths = []
        for view in self.args.views:
            for version, project in projects:
                name = f"bench{version}-{view}"
                logged = self.run(name, [self.godot, "--path", GODOT_PROJECT, "--rendering-method",
                                "gl_compatibility", "--resolution", self.args.resolution,
                                "--disable-vsync", "--audio-driver", "Dummy", "--script",
                                ROOT / "docs/seamless/timing.gd", "--", f"--passes={self.args.passes}",
                                "--" + view], cwd=project, success="TIMING ", timeout=5400)
                manifest = [json.loads(s[7:]) for s in logged.splitlines() if s.startswith("TIMING ")]
                require(len(manifest) == 1 and manifest[0].get("campaign") == version
                        and manifest[0].get("view") == view and manifest[0].get("passes") == self.args.passes,
                        f"Unexpected campaign, view or loop count for {name}")
                paths.append(self.out / (name + ".log"))
        report = self.run("timings", [sys.executable, "docs/seamless/report.py", *paths,
                                      "--csv", self.out / "timings.csv"])
        self.note(report.strip())

    def review(self):
        mode = self.args.mode
        self.run("godot-version", [self.godot, "--version"], success="4.7.2.stable")
        if not self.args.prepared or mode == "full":
            self.run("rust-version", ["rustc", "--version"], success="rustc 1.100.1 ")
        if mode == "full":
            self.run("format", ["cargo", "fmt", "--all", "--", "--check"])
            self.run("clippy", ["cargo", "clippy", "--locked", "--workspace", "--all-targets",
                                "--", "-D", "warnings"])
            self.run("workspace", ["cargo", "test", "--locked", "--workspace"], timeout=3600)
            self.run("people", [sys.executable, "asset_sources/characters/population/audit.py"])
        self.prepare()
        if mode == "capture":
            self.capture()
        elif mode == "benchmark":
            self.benchmark()
        else:
            archives = self.snapshots()
            if mode == "full":
                self.history(archives)
            self.walk(archives)
        self.note(f"PASS {mode}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot", help="Path to Godot 4.7.2 console executable")
    parser.add_argument("--mode", choices=["full", "walk", "capture", "benchmark"], default="full")
    parser.add_argument("--prepared", action="store_true", help="Reuse built extension, CLI and import")
    parser.add_argument("--out", type=Path, help="Parent for a fresh output directory (default OS temp)")
    parser.add_argument("--days", type=int, default=7, choices=range(1, 8), help="Unattended district days")
    parser.add_argument("--view", choices=["both", "first", "third"], default="both",
                        help="Capture or benchmark views. Verification always uses both")
    parser.add_argument("--route", choices=FILMS + ["clinic-case", "district-walk", "window", "glass", "boundary"], action="append", help="Capture just these routes")
    parser.add_argument("--baseline", type=Path, help="Also time a clean checkout of reviewed c0b50fc")
    parser.add_argument("--passes", type=int, choices=range(2, 33), default=5, metavar="N")
    parser.add_argument("--resolution", default="640x400", help="Real-time benchmark window")
    args = parser.parse_args()
    args.views = ("first", "third") if args.view == "both" else (args.view,)
    if args.route and args.mode != "capture":
        parser.error("--route requires --mode capture")
    if args.baseline and args.mode != "benchmark":
        parser.error("--baseline requires --mode benchmark")
    review = Review(args)
    try:
        review.review()
    except (OSError, ValueError, sqlite3.Error, subprocess.TimeoutExpired) as exc:
        review.note("FAILED " + str(exc))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""Verify the playable Velin campaign, capture player views or time real draws."""

import argparse
from contextlib import closing
import gzip
import json
import math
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
CHECKPOINTS = {
    "restore-clinic": ("outside", "opening", "threshold", "intake"),
    "restore-court": ("flight", "landing"),
    "restore-works": ("works-flight", "office"),
    "aftercare": ("warning",),
}
LINKS = ("clinic.entry", "court.entry", "court.stairs", "workshop.stairs", "quay.slip")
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
                    and k not in ("V4_SAVE", "CROWD", "PEOPLE", "RESIDENT_SHOTS", "SALT_TEST_SAVE")}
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

    def replay(self, path, version=None, prefix=""):
        require(path.is_file() and path.stat().st_size, f"Missing export {path}")
        output = self.run("replay-" + prefix + path.stem, [CLI, "replay", "--save", path],
                          success="Replay matched:")
        with closing(sqlite3.connect(path.as_uri() + "?mode=ro", uri=True)) as db:
            (digest,) = db.execute("SELECT digest FROM metadata WHERE id=1").fetchone() or (None,)
            if version is not None:
                saved = db.execute("SELECT data FROM snapshots WHERE id=1").fetchone()
                require(saved and json.loads(saved[0]).get("scenario", {}).get("campaign", {}).get("version")
                        == version, f"Expected a genuine v{version} save at {path}")
        require(digest and f"digest={digest}" in output, f"Replay digest mismatch for {path.name}")
        return digest

    def snapshots(self):
        originals = {}
        for v in (5, 6, 7):
            dest = self.out / f"v{v}-start.db"
            self.run(f"start-v{v}", [CLI, "run", "--campaign", f"velin-v{v}", "--days", "0",
                                     "--save", dest])
            self.replay(dest, v)
            originals[v] = dest
        return originals

    def play(self, route, view, archives=None, *, film=False, hz=60):
        name = f"{route}-{view}"
        prefix = "" if hz == 60 else f"hz{hz}-"
        export = self.saves / (prefix + name)
        export.mkdir()
        if archives:
            script, flags = "archive_walk_smoke", list(archives.values())
        else:
            script, *flags = ROUTES[route].split()
        if view == "third":
            flags.append("--third")
        env = {"REVOLUTIONS_SEAMLESS_DIR": str(export)}
        marker = f"WALK RESULT {route} {view} "
        if film:
            movie = self.out / (name + ".avi")
            log = self.run(name, [self.godot, "--path", GODOT_PROJECT, "--rendering-method",
                            "gl_compatibility", "--resolution", "1280x800", "--disable-vsync",
                            "--audio-driver", "Dummy", "--write-movie", movie, "--fixed-fps", "24",
                            "--script", script + ".gd", "--", *flags],
                           env=env, success=marker, timeout=5400)
            require(movie.is_file() and movie.stat().st_size > 1024 and "Done recording movie" in log
                    and re.search(r"^[1-9]\d+ frames at 24 FPS ", log, re.M), f"Incomplete recording for {name}")
        else:
            log = self.headless(prefix + name, script + ".gd", *flags, env=env, hz=hz, success=marker)
        results = [s for s in log.splitlines() if s.startswith("WALK RESULT ")]
        require(len(results) == 1 and results[0].startswith(marker) and results[0].endswith(" failures=0")
                and re.search(r" steps=[1-9]\d* ", results[0]), f"Invalid result for {name}")
        if archives:
            versions = re.findall(r"^ARCHIVE .+ version=(\d+)(?:\.0)? floor=", log, re.M)
            require(versions == ["5", "6", "7"], f"Missing historical loads for {name}")
        if route == "loops":
            require(all(log.count(f"LOOPS {link} {view} trips=3 ") == 1 for link in LINKS),
                    "Incomplete multi-link circuits")
        if route == "district-walk":
            require(log.count(f"WALK {view} ") == 10, "Expected both directions on all five links")
        if route in ("boundary", "slip-case"):
            require(log.count(f"BOUNDARY {view} ") == (6 if route == "boundary" else 3),
                    f"Missing input checks for {name}")
        saves = {name} | {f"save-{key}-{view}" for key in CHECKPOINTS.get(route, ())}
        require({p.stem for p in export.glob("*.db")} == saves, f"Wrong exports for {name}, expected {saves}")
        self.note(results[0] + f" at {24 if film else hz} fps")
        return {prefix + key: self.replay(export / (key + ".db"), 8, prefix) for key in sorted(saves)}

    def strategic(self, view):
        # A CLI advance deliberately discards the frame-local pose. Make a
        # fresh save from each resumed world and compare the two digests.
        target = self.saves / ("strategic-" + view)
        source = target / "cli"
        source.mkdir(parents=True)
        snapshots = {}
        for route, keys in CHECKPOINTS.items():
            for key in keys:
                name = f"day-{key}-{view}"
                original = self.saves / f"{route}-{view}" / f"save-{key}-{view}.db"
                db = source / (name + ".db")
                self.run(name, [CLI, "resume", "--save", original, "--days", "1", "--out", db])
                snapshots[name] = self.replay(db, 8)
        files = sorted(source.glob("*.db"))
        args = ["--third"] if view == "third" else []
        log = self.headless(f"strategic-{view}", ROOT / "docs/seamless/strategic.gd", *files, *args,
                            env={"REVOLUTIONS_SEAMLESS_DIR": str(target)},
                            success=f"STRATEGIC RESULT {view} failures=0")
        require(log.count(f"STRATEGIC {view} ") == len(snapshots), "Missing strategic loads")
        for db in files:
            require(self.replay(target / db.name, 8, "restored-") == snapshots[db.stem], f"Changed state at {db.name}")
        self.note(f"{view} re-saved {len(snapshots)} CLI resumes without changing world digests")
        return {**snapshots, **{"restored-" + k: v for k, v in snapshots.items()}}

    def walk(self, archives):
        digests = {}
        for view in self.args.views:
            digests.update(self.play("archives", view, archives))
            for route in ROUTES:
                digests.update(self.play(route, view))
            digests.update(self.play("district-walk", view, hz=24))
            require(digests[f"district-walk-{view}"] == digests[f"hz24-district-walk-{view}"],
                    f"Draw rate changed the {view}-person district walk")
            digests.update(self.strategic(view))
        watch = self.saves / "watch"
        watch.mkdir()
        native = {"VELIN_V8_MILLENNIUM_SAVE": str(watch / "millennium.db")}
        log = self.headless("resident-watch", "district_watch.gd", "--inspect-residents",
                            env={**native, "WATCH_SAVE": str(watch / "district.db"),
                                 "WATCH_DAYS": str(self.args.days)},
                            success="Unattended district passed")
        days = [json.loads(s.split(" ", 1)[1]) for s in log.splitlines() if s.startswith("RESIDENT_WATCH ")]
        require([d.get("day") for d in days] == list(range(1, self.args.days + 1)) and
                all(d.get("floor") == "clinic.street" and d.get("batches") == 80 and
                    d.get("failed_to_date") == d.get("rejected") == 0 for d in days) and
                re.search(r"^RESIDENT_CAST active=6 .* identities=4$", log, re.M), "Incomplete resident watch")
        self.note(f"Unattended days {len(days)}, {sum(d['crossings'] for d in days)} crossings, "
                  f"{days[-1]['completions_to_date']} activities")
        self.run("native-digest", ["cargo", "test", "--locked", "-p", "sim-cli", "--test",
                                   "cli", "seamless_velin_1000_day_digest"],
                 env=native, success="1 passed")
        for key in ("district", "millennium"):
            digests[key] = self.replay(watch / (key + ".db"), 8)
        for route in ("loops", "district-walk"):
            require(digests[route + "-first"] == digests[route + "-third"],
                    f"View changed the repeated {route} walk")
        self.note(f"{len(digests)} native v8 saves replayed and compared")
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
        completion = {"motion_smoke": "Physical motion suite finished with 0 failures",
                      "salt_house_smoke": "Salt House finished; phase Escaped digest "}
        for suite in LEGACY:
            self.headless(suite, suite + ".gd", env=env, success=completion.get(suite, "passed"))
        for v in (5, 6, 7):
            self.replay(path / f"v{v}.db", v)
        self.run("incident", [sys.executable, "tools/verify-incident.py", path],
                 success="All nine incident replays and actor projections matched.")
        self.run("aftermath", [sys.executable, "tools/verify-aftermath.py", path / "aftermath",
                               "--godot", self.godot], success="memories and support verified.")
        self.run("fixture-digests", [*test, "velin_1000_day_digest"], env=env)
        for name in [*exports, "borrowed.db.after"]:
            self.replay(path / (name + ".db"))
        env["REVOLUTION_INHABITANTS_SMOKE_SAVE"] = str(path / "slow.db")
        self.headless("slow", "inhabitants_benchmark.gd", env=env, hz=8, success="Living inhabitants passed")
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
            for view in self.args.views:
                self.play(route, view, film=True)
                self.note(f"Recorded {route}-{view}.avi at 24 fps with the production {view}-person camera")

    def projects(self):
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
        return projects

    def compare(self):
        # The old room was at y=40. Match feet and gaze in room coordinates
        # inside, and in district coordinates on the street.
        scenes = ("works", "street", "door", "intake", "pane")
        previous = {}
        command = [self.godot, "--path", GODOT_PROJECT, "--rendering-method", "gl_compatibility",
                   "--resolution", "1280x800", "--disable-vsync", "--audio-driver", "Dummy",
                   "--fixed-fps", "24", "--script"]

        def check_image(name):
            path = self.out / (name + ".png")
            with path.open("rb") as file:
                header = file.read(24)
            require(path.stat().st_size > 1024 and header.startswith(b"\x89PNG\r\n\x1a\n")
                    and int.from_bytes(header[16:20], "big") == 1280
                    and int.from_bytes(header[20:24], "big") == 800, f"Bad capture {path}")

        for version, project in self.projects():
            log = self.run(f"comparison-v{version}", [*command, ROOT / "docs/seamless/comparison.gd"],
                           cwd=project, env={"VELIN_COMPARE_DIR": str(self.out)},
                           success=f"COMPARISON v{version} failures=0")
            frames = [json.loads(s[6:]) for s in log.splitlines() if s.startswith("MATCH ")]
            require(tuple(f["label"] for f in frames) == scenes, "Incomplete comparison route")
            for frame in frames:
                label = frame["label"]
                require(frame["campaign"] == version, "Wrong comparison build")
                check_image(f"v{version}-{label}")
                if version == 7:
                    previous[label] = frame
                    continue
                old = previous[label]
                offset = math.dist(old["feet"], frame["feet"])
                require(old["space"] == frame["space"] and offset < .06 and old["fov"] == frame["fov"]
                        and math.dist(old["sight"], frame["sight"]) < .001, f"View mismatch at {label}")
                self.note(f"Matched {label} at {offset:.3f} m, FOV {frame['fov']}")

        log = self.run("portraits", [*command, ROOT / "docs/seamless/portraits.gd"],
                       env={"PEOPLE": self.out.as_posix() + "/"})
        for actor in ("mira", "oren", "orra"):
            require(log.count("PORTRAIT " + actor + " ") == 1, "Missing cast reference " + actor)
            check_image(actor)
        self.note("Separate studio references for Mira, Oren and Orra")

    def benchmark(self):
        projects = self.projects()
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
        elif mode == "compare":
            self.compare()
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
    parser.add_argument("--mode", choices=["full", "quick", "walk", "capture", "compare", "benchmark"], default="full")
    parser.add_argument("--prepared", action="store_true", help="Reuse built extension, CLI and import")
    parser.add_argument("--out", type=Path, help="Parent for a fresh output directory (default OS temp)")
    parser.add_argument("--days", type=int, choices=range(1, 8), help="Unattended days (quick defaults to 1, full requires 7)")
    parser.add_argument("--view", choices=["both", "first", "third"], default="both",
                        help="Capture or benchmark views. Verification always uses both")
    parser.add_argument("--route", choices=FILMS + ["clinic-case", "district-walk", "window", "glass", "boundary"], action="append", help="Capture just these routes")
    parser.add_argument("--baseline", type=Path, help="Clean c0b50fc checkout for benchmarks and matched stills")
    parser.add_argument("--passes", type=int, choices=range(2, 33), default=5, metavar="N")
    parser.add_argument("--resolution", default="640x400", help="Real-time benchmark window")
    args = parser.parse_args()
    args.views = ("first", "third") if args.view == "both" else (args.view,)
    if args.mode == "full" and (args.prepared or args.days not in (None, 7)):
        parser.error("Full verification builds the extension, imports assets and watches all seven days")
    if args.mode not in ("capture", "benchmark") and args.view != "both":
        parser.error("Verification always runs both views")
    args.days = args.days or (1 if args.mode == "quick" else 7)
    if args.route and args.mode != "capture":
        parser.error("--route requires --mode capture")
    if args.mode == "compare" and not args.baseline:
        parser.error("Matched stills require --baseline")
    if args.baseline and args.mode not in ("benchmark", "compare"):
        parser.error("--baseline requires --mode benchmark or compare")
    review = Review(args)
    try:
        review.review()
    except (OSError, ValueError, sqlite3.Error, subprocess.TimeoutExpired) as exc:
        review.note("FAILED " + str(exc))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())

# M2.7D measurement files

See the [review](../../INHABITANTS.md) for conclusions and [PowerShell commands](../../INHABITANTS.md#windows-measurements). These are local Linux logs. The owner figures are [separately transcribed](owner.md). No source archive or commit for that machine was available.

## Provenance and units

The main comparison uses `736839fcca21fed5142acdcc9a40de38c1b461d9` and `9a67e57caa1c9dbedfed70ba4ac36314bb66597d`. The latter is the reviewed source for the timing run. The operating system was Debian 13, Linux 6.18.64 x86-64 on an Intel Xeon Platinum 8573C. The container had four CPU equivalents and a 16 GiB limit. Xvfb supplied a 1600×1000, 24-bit display. Godot 4.7.2 Compatibility used Mesa llvmpipe 25.0.7 with LLVM 19.1.7. Xvfb reported that changing VSync was unsupported. The device is a software renderer. Treat GPU counters as software measurements. No hardware extrapolation.

The comparison used a separate prepared worktree for each revision and the same Rust 1.100.1 debug GDExtension build profile. The standalone strategic measurements use Cargo release builds. The checks of long campaigns, CI and release privacy use `cc4bc5f7d45417e80b00e46019b7e1bd0bee613c`. Each formal timing program ran separately. The frame workloads, populations and warmups are those of the original scripts. The v5 population script obtains the original set of fittings in its original sequence through a read-only debug method because some of those people start indoors.

* `{base,branch}-{first,second}-architecture_review.log` records exterior, workshop, clinic and court in the default window. Each row follows 12 warmup frames and 60 measured draws. Frame and physics times are milliseconds. Mount times are microseconds. Draws and primitives are the final frame counters. Physics and frame times have separate sampling.
* `{base,branch}-{first,second}-population_review.log` records the rendering studio at 960×600. Each list gives count, mode, triangles, submitted primitives, draws, texture bytes, build µs, swap µs, animation µs, renderer CPU ms, renderer GPU ms, elapsed median ms and P95 ms. Each sample advances animated figures, with 20 warmups and 60 measured draws. No resident chooses an activity or walks a route.
* `render_benchmark.log` and `render_benchmark-repeat.log` use the original 800×600 Foundry presets. The first is from `2be9ca2` and the repeat uses the same sources as `9a67e57`. The crowd line adds 64 animated rigs. It is separate from the district.
* `final-*.log` repeats the three original rendering workloads at `cc4bc5f`. The timing, occupant positions and number of staff in a frame can differ in `architecture_review` as residents use the live clock. The other two scripts isolate the studio and Foundry. No resident routes run during those timed sections.
* `props-architecture_review.log`, `headless.log` and `regression-props-linux.log` cover the gameplay sources of `bcec69c88a5195723fdb14ee676b8e864495319a`. The headless benchmark and the independent full Linux suite ran separately. `clock-headless.log` is the prior headless sample on `cc4bc5f`. The 224-second physical route save and native millennium database were byte-identical across the two Linux suite runs.
* `day-1.log` and `day-2.log` cover the continuous resident route through day settlement on `8470b28`. `day-3.log` and `day-4.log` repeat it with the shared props on `bcec69c`. The fixed 20 Hz presentation step advances game time. Frame measurements use elapsed wall time between successive `frame_post_draw` signals. The original methods for the other workloads are unchanged. `headless.log` is a fixed-60 check without frame or rendering claims. The earlier headless check in `pre-location` uses `9a67e57`.
* In the day results, `execution_us` covers per-frame local resident physics calls, including any planning, deferred mounting and grid construction. `path_us_per_active_frame` sums the route searches between measured frames that contain searches. `grid_build_us` covers static projection. `bridge_us` includes serialization, Rust submission and the response. `core_*_us` measures just the Rust operation. `projection_us` covers updating or replacing bodies after a change. Some of that work happens inside the physics call. `RESIDENT_PEAK` records the slowest draw interval per floor, its stage and the costs observed in that interval. Frame time includes scene changes and any rendering after the bridge returns. Do not add these overlapping figures. The day script reports the midpoint median and nearest-rank P95, plus minimum, maximum and count.
* `population_cost.log` uses single release measurements in µs. `transaction_timings.log` records medians in ns. `transaction_profile.log` reports independent medians in µs. Journal checking is part of validation. Social reconstruction and JSON serialization are separate measurements.
* `base-shadow.log` and `branch-shadow.log` use a paused exterior and [range probe](probes/shadow.gd). The subtraction tests use a 24 m reference, with each section hidden independently. Parents include their descendants. `staff.log` uses the [two-person clinic probe](probes/staff.gd) in an already occupied room, with the campaign clock paused and local animation running. Staff remain active when hidden. The alternate shadow mesh was evaluated only here. `staff-paired.log` repeats the visible and hidden configurations in balanced order on `8470b28`. The earlier probe used the same Godot code on `9a67e57`. These diagnostic cameras differ from the original timed cameras.
* `wardrobe.log` comes from the source audit. `gallery-rmse.log` compares the original nine population PNGs with `2be9ca2`. `gallery-rmse-repeat.log` repeats that comparison on the Godot source of `9a67e57`, using ImageMagick `compare -metric RMSE`. Values in parentheses are normalized to the channel range. The two gallery logs contain renderer banners.
* `props-before.log` and `props-after.log` isolate the intake file in the same clinic, toggling its parent while keeping both characters visible. The probe from `bcec69c` ran on `cc4bc5f`, then with the prop changes in `bcec69c`. Only this comparison uses a fixed-20 step in the staff probe. `props-view.log` compares the last full and hidden-file JPEGs in each directory with SHA-256 and ImageMagick. The file's contribution fell from 12 to 3 calls. The combined bounds sent 36 additional primitives to rendering passes. The visible geometry and these JPEGs matched.
* [Pilot readings](pilot) preserve earlier engineering runs separately. The paired branch was under development around `0941f7b`, prior to travel-credit and locker changes. The first exterior breakdown reported a mouse-grab error during a concurrent video capture. It prompted an isolated repeat. The pilot transaction profiles predate the final change to event-order reconstruction. Use the top-level logs for comparisons.
* `regression-rust.log` records formatting, Clippy, workspace tests and extension build on the sources of `cc4bc5f`. `regression-linux.log` records the full local native suite on that revision, the 1,000-day comparison, native replay checks, free-play startup and ordinary startup. `movie.log` records the continuous capture with the same review camera, before the final handoff validator and settlement-edge checks. Recording speed includes encoding and concurrent tests. It is unsuitable for assessing frame costs.
* [Physical route save](physical.db.gz) was made by the Linux headless movement test in that run. It records the morning through Oren's return to bed, before settling the first day. Its first independent replay in `regression-linux.log` reports 25 events and digest `1fa9e2639939813513be1756bd4312cd07b8d819790740be8dcdb02ad9d0ae84`. You can replay the archived input without Godot.
* [Interrupt capture](probes/interrupt.gd) saves the same guided route once, on arrival at the break seat. [Break](break.db.gz) is that interval-33 save. [Capture and replay](break.log) identify the original digest. `regression-inspector-rust.log` and `inspector-browser.log` cover the inspector added at `c90077c`. The latter exercised a legacy export, the interrupted shift, homecoming and a clinic appointment on a loopback-only test server with headless Chromium. [Worker history](worker.json) and [Mira's view](mira.json) use the separate interval-74 physical save after a one-day CLI advance. [Replay](observed-replay.log) identifies that continuation.
* The earlier [variable-rate attempt](pilot/variable-early.log) caught a premature invitation assertion. [Neri's saved history](pilot/follower.json) includes the invitation and six joint crossings. Running the previous harness at a fixed eight draws per second [reproduced the issue](pilot/slow-before.log). Several physics ticks can elapse before the pending keypress is delivered. [The next run](slow-input.log) with the guide from `0356e54` waits up to one more group of physics ticks for a single input. It still verifies the actual response. This separate headless check also covers the whole day on both CI platforms.
* `variable.log` and `variable.db.gz` are the live-clock check with that revised guide. The display, resolution and renderer matched days 3 and 4. The command omitted `--fixed-fps` and recorded the same pre-settlement stage as the movement regression. The measured interval includes a one-time save near the end. Use days 3 and 4 for the fixed-workload comparison.
* [Final Linux checks](regression-final-linux.log), [release extension](release-final.log), [20 Hz headless comparison](twenty.log) and [release CLI](archive.log) ran on `0356e54919cb585ffc42bd4b99e4228c75794a2a`. The last log checks the route, interruption, live-clock input, five unattended saves, the continued route, inspector and M0 split run. The 20 Hz check used the headless day command with `--fixed-fps 20`. Its stage times and observed walk match the recording. A headless run samples one process frame after settlement, whereas the fixed display run ends on the draw that includes settlement.
* [Archived v4 reservation](legacy.db.gz) was made in the original main worktree by the workshop entry and first save in `living_smoke.gd`, retaining its normally temporary file. The [restore probe](probes/legacy.gd) in the updated game loads it over a running v5 district, returns to the street and progresses one 60-second day. The [comparison](legacy.log) replays the original and the resaved game on both revisions. Use a fresh directory for this probe.
* [Overlay and journal check](legacy-inspector.log) repeats the restore with F1 enabled. Opening the journal and loading v4 each dismiss the panel. The recorded checksum compares the resaved game from this check with the same day played without the developer overlay.
* [Unattended week](week) contains five independent runs from `cc4bc5f`. Day counters with `_to_date` are cumulative. Crossings count physical resident connections in that day on that floor. Each test leaves the controlled character at a different arrival point. All five compressed SQLite saves are included. The different external contact logs must each reproduce their own digest. `current-replay.log` records a second verification in filename order.
* [Endurance check](endurance.log) compares two final saves and CLI JSON reports at 10,000 days. Both produced the same digest, 145,184 events and identical file checksums on this Linux run. The two replay calls ran alongside the unattended floor checks. Their elapsed times serve only as diagnostics.
* [Previous location model](pre-location) preserves the earlier timing and verification logs. The weekly inputs there were recorded on `10c6704`. Replay them with `8470b28`. The current v5 recipe records the physical position at an outcome and binds each building to a strategic area. A private activity in Workers’ Court previously inherited the worker’s employment address. That correction and the short courtyard visit change the current digest. Use the top-level [week](week) inputs for the finished recipe.
* [Millennium](millennium.log) compares the native and independent CLI SQLite files by SHA-256, then replays the native file. [Release](release.log) checks a production extension including privacy and independent CLI replay. Only final blank lines from program banners and test summaries were trimmed. Measurements and payloads are preserved.

## Optional diagnostics

The [day report](report-day.py) checks for errors, lost samples and incomplete days, then prints a table per log using the distributions Godot recorded. A dash means the metric was unavailable. The older day logs combine followers and autonomous residents in the physical count.

```sh
python3 docs/inhabitants/benchmarks/report-day.py docs/inhabitants/benchmarks/{day-3,day-4,headless}.log
```

After the normal build and import, run from the repository root with a display. For the staff comparison use the v5 checkout. For a comparison with main, pass the v5 shadow script's absolute path while using the prepared main Godot project. The scripts use the existing production scene.

```sh
scripts="$PWD/docs/inhabitants/benchmarks/probes"
out=$(mktemp -d)
SHOTS="$out/" godot --audio-driver Dummy --path frontends/godot --fixed-fps 60 --script "$scripts/shadow.gd"
godot --audio-driver Dummy --path frontends/godot --fixed-fps 60 --disable-vsync --script "$scripts/staff.gd"
godot --audio-driver Dummy --path frontends/godot --fixed-fps 60 --disable-vsync --script "$scripts/staff.gd" -- --paired
SHOTS="$out/" godot --audio-driver Dummy --path frontends/godot --fixed-fps 20 --disable-vsync --script "$scripts/staff.gd" -- --props
gzip -dc docs/inhabitants/benchmarks/week/clinic.street.db.gz >"$out/week.db"
cargo run --release --locked -p sim-cli -- replay --save "$out/week.db"
gzip -dc docs/inhabitants/benchmarks/physical.db.gz >"$out/route.db"
cargo run --release --locked -p sim-cli -- replay --save "$out/route.db"
gzip -dc docs/inhabitants/benchmarks/break.db.gz >"$out/break.db"
cargo run --release --locked -p sim-cli -- developer-report --save "$out/break.db" --out "$out/break.html"
cargo run --release --locked -p sim-cli -- resume --save "$out/route.db" --days 1 --out "$out/observed.db" >"$out/day.json"
cargo run --release --locked -p sim-cli -- history --save "$out/observed.db" --entity person:2 --developer >"$out/worker.json"
cargo run --release --locked -p sim-cli -- history --save "$out/observed.db" --entity person:2 --actor 1 >"$out/mira.json"
cargo run --release --locked -p sim-cli -- replay --save "$out/observed.db"
gzip -dc docs/inhabitants/benchmarks/legacy.db.gz >"$out/v4.db"
V4_SAVE="$out/v4.db" godot --headless --path frontends/godot --fixed-fps 60 --script "$scripts/legacy.gd" -- --inspect-residents
cargo run --release --locked -p sim-cli -- replay --save "$out/v4.db.after.db"
```

In the [PowerShell session](../../INHABITANTS.md#windows-measurements) use the following commands for the same probes.

```powershell
$probes = (Resolve-Path docs/inhabitants/benchmarks/probes).Path
$env:SHOTS = "$out/"
& $godot --audio-driver Dummy --path frontends/godot --fixed-fps 60 --script "$probes/shadow.gd" 2>&1 | Tee-Object "$out/shadow.log"
& $godot --audio-driver Dummy --path frontends/godot --fixed-fps 60 --disable-vsync --script "$probes/staff.gd" 2>&1 | Tee-Object "$out/staff.log"
& $godot --audio-driver Dummy --path frontends/godot --fixed-fps 20 --disable-vsync --script "$probes/staff.gd" -- --props 2>&1 | Tee-Object "$out/props.log"
Remove-Item Env:SHOTS
& $godot --audio-driver Dummy --path frontends/godot --fixed-fps 60 --disable-vsync --script "$probes/staff.gd" -- --paired 2>&1 | Tee-Object "$out/staff-paired.log"
py -3 -c "import gzip,pathlib,sys; pathlib.Path(sys.argv[1]).write_bytes(gzip.open('docs/inhabitants/benchmarks/physical.db.gz','rb').read())" "$out/archived-route.db"
cargo run --release --locked -p sim-cli -- replay --save "$out/archived-route.db"
$env:V4_SAVE = Join-Path $out "v4.db"
py -3 -c "import gzip,pathlib,sys; pathlib.Path(sys.argv[1]).write_bytes(gzip.open('docs/inhabitants/benchmarks/legacy.db.gz','rb').read())" $env:V4_SAVE
& $godot --headless --path frontends/godot --fixed-fps 60 --script "$probes/legacy.gd" -- --inspect-residents
cargo run --release --locked -p sim-cli -- replay --save "$out/v4.db.after.db"
Remove-Item Env:V4_SAVE
```

For the optional campaign-limit check, first generate the native 1,000-day save with the [regression commands](../../TESTING.md#population-review). Use a new temporary directory and allow about 400 MB for the reports and saves.

```sh
out=$(mktemp -d)
cargo build --release --locked -p sim-cli
target/release/sim-cli run --campaign velin --seed 42 --days 10000 --save "$out/final.db" >"$out/run.json"
target/release/sim-cli replay --save "$out/final.db"
target/release/sim-cli resume --save "$VELIN_MILLENNIUM_SAVE" --days 9000 --out "$out/resumed.db" >"$out/resumed.json"
target/release/sim-cli replay --save "$out/resumed.db"
cmp "$out/run.json" "$out/resumed.json"
sha256sum "$out/"*.json "$out/"*.db
```

The canonical report and digest are the contract. Byte equality of SQLite files is an additional observation within this build.

### Extension privacy

The [release check](probes/release.gd) deliberately passes the debug switch with a Rust release build. It verifies the absence of all three review APIs and the inspector. Then the production scene runs through settlement and saves. The standard Godot executable loads the debug path, so the probe uses a temporary copy of the imported project with the release library at that path. The source checkout retains its original debug build. This tests the optimized native extension in the standard engine. Packaging and export templates are outside this check.

```sh
out=$(mktemp -d)
cargo clippy --release --locked -p godot-extension --all-targets -- -D warnings
cargo build --release --locked -p godot-extension -p sim-cli
mkdir -p "$out/frontends" "$out/target/debug"
cp -a frontends/godot "$out/frontends/"
ln -s "$PWD/target/release/libgodot_extension.so" "$out/target/debug/libgodot_extension.so"
RELEASE_CHECK_SLOT="$out/release.db" godot --headless --path "$out/frontends/godot" --fixed-fps 60 --script "$PWD/docs/inhabitants/benchmarks/probes/release.gd" -- --inspect-residents
target/release/sim-cli replay --save "$out/release.db"
```

In the Windows measurement session, use the same prepared game and temporary output directory.

```powershell
$release = Join-Path $out "release-check"
$probe = (Resolve-Path docs/inhabitants/benchmarks/probes/release.gd).Path
cargo build --release --locked -p godot-extension -p sim-cli
New-Item -ItemType Directory -Path "$release/frontends","$release/target/debug" | Out-Null
Copy-Item -Recurse -Force frontends/godot "$release/frontends"
Copy-Item target/release/godot_extension.dll "$release/target/debug/"
$env:RELEASE_CHECK_SLOT = "$release/release.db"
& $godot --headless --path "$release/frontends/godot" --fixed-fps 60 --script $probe -- --inspect-residents
& .\target\release\sim-cli.exe replay --save $env:RELEASE_CHECK_SLOT
Remove-Item Env:RELEASE_CHECK_SLOT
```

## Historical replay microbenchmark

`week.db.gz` at the top level is a different seven-day recording. It is an intermediate pre-locker v5 input only for `887ed17` and `2371508`. The finished v5 plan has a validated locker binding and rejects that intermediate content. Use `week/clinic.street.db.gz` for the current plan. No historical v1–4 campaign changed.

[compare-week.py](compare-week.py) decompresses the old slot once, warms both binaries, alternates 21 timed CLI replays for each one and checks stdout equality. The clock includes process launch, SQLite loading, validation and independent replay. `replay-profile.log` is the first run. `replay-profile-repeat.log` uses the included script. To repeat from a clone with branch history, use a temporary directory on Linux.

```sh
out=$(mktemp -d)
git worktree add --detach "$out/before" 887ed17
git worktree add --detach "$out/after" 2371508
cargo build --manifest-path "$out/before/Cargo.toml" --target-dir "$out/target-before" --release --locked -p sim-cli
cargo build --manifest-path "$out/after/Cargo.toml" --target-dir "$out/target-after" --release --locked -p sim-cli
python3 docs/inhabitants/benchmarks/compare-week.py "$out/target-before/release/sim-cli" "$out/target-after/release/sim-cli"
git worktree remove "$out/before"
git worktree remove "$out/after"
```

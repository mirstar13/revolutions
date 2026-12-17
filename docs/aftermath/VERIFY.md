# Verify M2.7F

[Technical report](../M2.7F.md) · [Linux](#linux) · [Windows PowerShell](#windows-powershell) · [Play and inspect](#play-and-inspect) · [Measurements](#measurements)

Use Git, a native compiler, Python 3.9+, rustup, and the Godot **4.7.2 stable** standard x86-64 build. Keep the default Cargo target directory. The commands below use fresh temporary saves, exercise all 25 native suites, compare the three latest native millennium exports and check the incident and review files in a separate process. The [CI steps](../../.github/workflows/core.yml) also cover 8 Hz input, archived V4 loading and additional per-feature SQLite replays on both platforms.

## Linux

Put `godot` on PATH. If already on the feature branch, start at `set -euo pipefail` from the repository root.

```bash
git clone --branch living-velin-social-consequences --single-branch https://github.com/mirstar13/revolutions.git
cd revolutions
set -euo pipefail
rustup toolchain install 1.100.1 --profile minimal --component rustfmt --component clippy
godot --version
cargo fmt --all -- --check
cargo clippy --locked --workspace --all-targets -- -D warnings
cargo test --locked --workspace
cargo build --locked -p sim-cli -p godot-extension
out="$(mktemp -d)"
export VELIN_INCIDENT_DIR="$out"
export VELIN_AFTERMATH_DIR="$out/aftermath"
mkdir -p "$VELIN_AFTERMATH_DIR"
export VELIN_MILLENNIUM_SAVE="$out/velin-v7.db"
export VELIN_V6_START_SAVE="$out/v6-start.db"
export VELIN_V6_MILLENNIUM_SAVE="$out/v6-native.db"
export VELIN_V5_START_SAVE="$out/v5-start.db"
export VELIN_V5_MILLENNIUM_SAVE="$out/v5-native.db"
export REVOLUTION_RESIDENT_CASE_SAVE="$out/borrowed.db"
export REVOLUTION_RESIDENT_OFFICE_SAVE="$out/office.db"
cargo test --locked -p sim-cli --test cli resident_
target/debug/sim-cli run --campaign velin-v6 --days 0 --save "$VELIN_V6_START_SAVE" > "$out/v6.json"
target/debug/sim-cli run --campaign velin-v5 --days 0 --save "$VELIN_V5_START_SAVE" > "$out/v5.json"
bash tools/test-godot.sh smoke yard_smoke district_smoke workshop_smoke companion_smoke civic_smoke quay_smoke quarter_smoke inventory_smoke lending_smoke cooperative_smoke fixture_smoke foundry_smoke motion_smoke echo_smoke salt_house_smoke living_smoke population_smoke architecture_smoke inhabitants_smoke continuity_smoke recovery_smoke incident_smoke incident_continuity_smoke consequences_smoke
python3 tools/verify-incident.py "$out"
python3 tools/verify-aftermath.py "$VELIN_AFTERMATH_DIR" --godot godot
cargo test --locked -p sim-cli --test cli velin_1000_day_digest
target/debug/sim-cli history --save "$VELIN_AFTERMATH_DIR/incident-filed.db" --entity institution:3 --actor 4
target/debug/sim-cli history --save "$VELIN_AFTERMATH_DIR/incident-filed.db" --entity institution:3 --actor 33
target/debug/sim-cli developer-report --save "$VELIN_AFTERMATH_DIR/incident-published.db" --out "$out/hall.html"
echo "$out"
godot --path frontends/godot
```

The shell helper registers the GDExtension and runs the pinned editor import. The independent checker also edits testimony and recomputes the checksum in a disposable copy. It requires the CLI to refuse both replay and replacement without modifying the copy. The imported game must also keep a pending review intact after rejecting that load. For a short check from a built checkout, run `bash tools/test-godot.sh consequences_smoke` with the optional save variables unset.

## Windows PowerShell

Use PowerShell 7.3+, Visual Studio Build Tools with **Desktop development with C++**, the Windows SDK, the Python launcher and the Godot console executable on PATH. Use a fresh shell. Start at `$ErrorActionPreference` if already in the checkout.

```powershell
git clone --branch living-velin-social-consequences --single-branch https://github.com/mirstar13/revolutions.git
Set-Location revolutions
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
rustup toolchain install 1.100.1-x86_64-pc-windows-msvc --profile minimal --component rustfmt --component clippy
$godot = (Get-Command Godot_v4.7.2-stable_win64_console.exe).Source
& $godot --version
cargo fmt --all -- --check
cargo clippy --locked --workspace --all-targets -- -D warnings
cargo test --locked --workspace
cargo build --locked -p sim-cli -p godot-extension
$out = (New-Item -ItemType Directory -Path (Join-Path $env:TEMP ([guid]::NewGuid().ToString()))).FullName
$env:VELIN_INCIDENT_DIR = $out
$env:VELIN_AFTERMATH_DIR = (New-Item -ItemType Directory -Path "$out/aftermath").FullName
$env:VELIN_MILLENNIUM_SAVE = "$out/velin-v7.db"
$env:VELIN_V6_START_SAVE = "$out/v6-start.db"
$env:VELIN_V6_MILLENNIUM_SAVE = "$out/v6-native.db"
$env:VELIN_V5_START_SAVE = "$out/v5-start.db"
$env:VELIN_V5_MILLENNIUM_SAVE = "$out/v5-native.db"
$env:REVOLUTION_RESIDENT_CASE_SAVE = "$out/borrowed.db"
$env:REVOLUTION_RESIDENT_OFFICE_SAVE = "$out/office.db"
cargo test --locked -p sim-cli --test cli resident_
& .\target\debug\sim-cli.exe run --campaign velin-v6 --days 0 --save $env:VELIN_V6_START_SAVE > "$out/v6.json"
& .\target\debug\sim-cli.exe run --campaign velin-v5 --days 0 --save $env:VELIN_V5_START_SAVE > "$out/v5.json"
py -3 tools/prepare-godot.py --godot $godot
$suites = 'smoke yard_smoke district_smoke workshop_smoke companion_smoke civic_smoke quay_smoke quarter_smoke inventory_smoke lending_smoke cooperative_smoke fixture_smoke foundry_smoke motion_smoke echo_smoke salt_house_smoke living_smoke population_smoke architecture_smoke inhabitants_smoke continuity_smoke recovery_smoke incident_smoke incident_continuity_smoke consequences_smoke'
foreach ($suite in $suites.Split(' ')) {
    $log = Join-Path $out "$suite.log"
    & $godot --headless --path frontends/godot --fixed-fps 60 --script "$suite.gd" 2>&1 | Tee-Object -FilePath $log
    if ($LASTEXITCODE -ne 0 -or (Select-String -Quiet -Path $log -Pattern '^\s*(SCRIPT )?ERROR:')) { throw "Failed $suite" }
}
py -3 tools/verify-incident.py $out
py -3 tools/verify-aftermath.py $env:VELIN_AFTERMATH_DIR --godot $godot
cargo test --locked -p sim-cli --test cli velin_1000_day_digest
& .\target\debug\sim-cli.exe history --save "$out/aftermath/incident-filed.db" --entity institution:3 --actor 4
& .\target\debug\sim-cli.exe history --save "$out/aftermath/incident-filed.db" --entity institution:3 --actor 33
& .\target\debug\sim-cli.exe developer-report --save "$out/aftermath/incident-published.db" --out "$out/hall.html"
Write-Output $out
& $godot --path frontends/godot
```

## Play and inspect

1. Play the [ordinary shift](../../README.md#last-shift-in-the-ordinary-campaign) as Mira. Return through the slip. No additional report or membership is needed. Use a test profile if you need to preserve an existing journal slot.
2. With the original steward on duty, use **Tab → Wait a day** once. Nothing should appear about a review. The two CLI history commands above show the difference between Ivo (4) and Vera (33). Only Vera can read both receipts.
3. Wait once more. Walk up to the Hall terminal on Canal Civic Plaza. **F** opens the pending assignment. Press **↓** to see a private statement. **Esc** returns control without filing. Save, reopen the statement, press **Enter** to file and wait one day. Use **F** again. Read the finding, then use **↑/↓** to see plaza support and the dated case record. Load the pending save and repeat silently. Only the private record and corresponding evidence link should differ. Talk with Neri using **F** at her clinic-side post.
4. Open `hall.html` in a browser. This file includes private information. In **Legends**, follow Mara Tern’s memory back to the incident. Open her testimony and its audience. Open Velin Civic Hall and Reserve, select the public finding, and follow its recorded cause and consequences. The latter include the plaza shift and Neri’s private reading. For a live local observer, run `target/debug/sim-cli developer-observe --save "$out/aftermath/incident-published.db"` and use the printed address.
5. The two alternative strategic outcomes are covered by `cargo test --locked -p sim-core --test consequences` and `cargo test --locked -p sim-cli --test cli district_reviews`. For a physical comparison, leave during the active patrol or let the intervention fail. In the first case no notice should appear. In the second the Hall closes its review with access unresolved.

## Long continuation from a physical save

After the Linux or Windows run above, keep its temporary directory. Both day-three files should replay through day 1,000. The signed route has one extra private record. The two public projections and Hall histories should compare equal. A different physical input stream can give a different digest.

```bash
cargo build --locked --release -p sim-cli
for route in published corroborated; do
    target/release/sim-cli resume --save "$VELIN_AFTERMATH_DIR/incident-$route.db" --days 997 --out "$out/$route.db" > "$out/$route.json"
    target/release/sim-cli replay --save "$out/$route.db"
    target/release/sim-cli inspect --save "$out/$route.db" --actor 4 > "$out/$route-public.json"
    target/release/sim-cli history --save "$out/$route.db" --actor 4 --entity institution:3 > "$out/$route-hall.json"
done
cmp "$out/published-public.json" "$out/corroborated-public.json"
cmp "$out/published-hall.json" "$out/corroborated-hall.json"
```

```powershell
cargo build --locked --release -p sim-cli
$cli = '.\target\release\sim-cli.exe'
foreach ($route in 'published','corroborated') {
    & $cli resume --save "$out/aftermath/incident-$route.db" --days 997 --out "$out/$route.db" > "$out/$route.json"
    & $cli replay --save "$out/$route.db"
    & $cli inspect --save "$out/$route.db" --actor 4 > "$out/$route-public.json"
    & $cli history --save "$out/$route.db" --actor 4 --entity institution:3 > "$out/$route-hall.json"
}
foreach ($kind in 'public','hall') {
    if ((Get-FileHash "$out/published-$kind.json").Hash -ne (Get-FileHash "$out/corroborated-$kind.json").Hash) {
        throw "Unexpected difference in $kind"
    }
}
```

## Measurements

Use separate source trees on one idle host. Extract the reviewed revision, then copy only the standalone harness and its shared input builder. Both trees use their own default campaign and locked binaries. This procedure needs the baseline commit in the local Git history. Linux CPU numbers below use processor 2. Choose one available CPU on your host or omit `taskset -c 2` consistently.

```bash
base="$(mktemp -d)"
git archive 546cb819000a9c35d00d185cb8669f0ef4fdf4ae | tar -x -C "$base"
mkdir -p "$base/crates/sim-core/tests/support"
cp crates/sim-core/examples/aftermath_cost.rs "$base/crates/sim-core/examples/"
cp crates/sim-core/tests/support/shift.rs "$base/crates/sim-core/tests/support/"
for tree in "$base" "$PWD"; do
    (cd "$tree"
     cargo build --locked -p godot-extension
     python3 tools/prepare-godot.py
     cargo build --locked --release -p sim-cli
     cargo build --locked --release -p sim-core --example aftermath_cost
     godot --headless --path frontends/godot --fixed-fps 60 --script "$PWD/docs/incident/startup.gd" -- --day
     taskset -c 2 target/release/examples/aftermath_cost
     godot --path frontends/godot --audio-driver Dummy --rendering-method gl_compatibility --resolution 960x600 --disable-vsync --fixed-fps 60 --script incident_review.gd)
done
taskset -c 2 python3 docs/aftermath/measure-cli.py "$base/target/release/sim-cli" target/release/sim-cli
taskset -c 2 target/release/examples/aftermath_cost --paired-restores
python3 docs/aftermath/diagnose.py "$base" startup
taskset -c 2 python3 docs/aftermath/diagnose.py "$base" cli
```

The last three commands isolate restore, startup and CLI timing outliers. The Linux CLI diagnostic reads child CPU time using the standard Unix resource module.

On Windows use the same release targets. For example, with `$base` pointing to an unpacked reviewed tree and both executables built, use

```powershell
cargo run --locked --release -p sim-core --example aftermath_cost
cargo run --locked --release -p sim-core --example aftermath_cost -- --paired-restores
py -3 docs/aftermath/measure-cli.py "$base/target/release/sim-cli.exe" .\target\release\sim-cli.exe
$probe = (Resolve-Path docs/incident/startup.gd).Path
& $godot --headless --path frontends/godot --fixed-fps 60 --script $probe -- --day
& $godot --path frontends/godot --audio-driver Dummy --rendering-method gl_compatibility --resolution 960x600 --disable-vsync --fixed-fps 60 --script incident_review.gd
```

For separate rendered evidence, use a fresh absolute directory in `VELIN_AFTERMATH_SHOTS`. Run `godot --path frontends/godot --audio-driver Dummy --resolution 1152x720 --fixed-fps 60 --disable-vsync --script consequences_smoke.gd` with the same console executable as above. Captures add readback and JPEG costs. Keep them out of the timings.

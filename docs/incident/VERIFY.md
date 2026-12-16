# Verify M2.7E

[Technical report](../M2.7E.md) · [Linux](#linux) · [Windows PowerShell](#windows-powershell) · [Rendered review](#rendered-review-and-optional-recording)

Use a fresh checkout of `living-velin-narrative-action`, the pinned Rust 1.100.1 toolchain, a native compiler, Python 3.9+ and **Godot 4.7.2 stable**. Keep the extension in the default Cargo target directory. The commands run the integrated route and both action references. The full regression list and resident fixture setup are in [Testing](../TESTING.md#population-review) and the [Linux and Windows jobs](../../.github/workflows/core.yml).

## Linux

```bash
git clone --branch living-velin-narrative-action --single-branch https://github.com/mirstar13/revolutions.git
cd revolutions
set -euo pipefail
rustup toolchain install 1.100.1 --profile minimal --component rustfmt --component clippy
godot --version
cargo fmt --all -- --check
cargo clippy --locked --workspace --all-targets -- -D warnings
cargo test --locked --workspace
cargo build --locked -p sim-cli -p godot-extension
export VELIN_INCIDENT_DIR="$(mktemp -d)"
export VELIN_MILLENNIUM_SAVE="$VELIN_INCIDENT_DIR/v6-native.db"
export VELIN_V5_START_SAVE="$VELIN_INCIDENT_DIR/v5-start.db"
export VELIN_V5_MILLENNIUM_SAVE="$VELIN_INCIDENT_DIR/v5-native.db"
target/debug/sim-cli run --campaign velin-v5 --days 0 --save "$VELIN_V5_START_SAVE" > "$VELIN_INCIDENT_DIR/v5.json"
bash tools/test-godot.sh living_smoke salt_house_smoke foundry_smoke incident_smoke incident_continuity_smoke
python3 tools/verify-incident.py "$VELIN_INCIDENT_DIR"
cargo test --locked -p sim-cli --test cli velin_1000_day_digest
target/debug/sim-cli history --save "$VELIN_INCIDENT_DIR/incident-work.db" --entity person:103 --actor 1
target/debug/sim-cli inspect --save "$VELIN_INCIDENT_DIR/incident-overrun.db" --actor 1
godot --path frontends/godot
```

## Windows PowerShell

Use the x86-64 MSVC toolchain and Visual Studio Build Tools with **Desktop development with C++** and a Windows SDK. Put the console executable from the 4.7.2 Windows x86-64 archive on PATH. The commands use the Python launcher and PowerShell 7.

```powershell
git clone --branch living-velin-narrative-action --single-branch https://github.com/mirstar13/revolutions.git
Set-Location revolutions
rustup toolchain install 1.100.1-x86_64-pc-windows-msvc --profile minimal --component rustfmt --component clippy
$godot = (Get-Command Godot_v4.7.2-stable_win64_console.exe).Source
& $godot --version
cargo fmt --all -- --check
if ($LASTEXITCODE) { throw 'Formatting failed' }
cargo clippy --locked --workspace --all-targets -- -D warnings
if ($LASTEXITCODE) { throw 'Clippy failed' }
cargo test --locked --workspace
if ($LASTEXITCODE) { throw 'Tests failed' }
cargo build --locked -p sim-cli -p godot-extension
if ($LASTEXITCODE) { throw 'Native build failed' }
$out = (New-Item -ItemType Directory -Path (Join-Path $env:TEMP ([guid]::NewGuid().ToString()))).FullName
$env:VELIN_INCIDENT_DIR = $out
$env:VELIN_MILLENNIUM_SAVE = Join-Path $out v6-native.db
$env:VELIN_V5_START_SAVE = Join-Path $out v5-start.db
$env:VELIN_V5_MILLENNIUM_SAVE = Join-Path $out v5-native.db
& .\target\debug\sim-cli.exe run --campaign velin-v5 --days 0 --save $env:VELIN_V5_START_SAVE > "$out\v5.json"
if ($LASTEXITCODE) { throw 'V5 fixture failed' }
py -3 tools/prepare-godot.py --godot $godot
if ($LASTEXITCODE) { throw 'Import failed' }
foreach ($suite in 'living_smoke','salt_house_smoke','foundry_smoke','incident_smoke','incident_continuity_smoke') {
    $log = Join-Path $out "$suite.log"
    & $godot --headless --path frontends/godot --fixed-fps 60 --script "$suite.gd" 2>&1 | Tee-Object -FilePath $log
    if ($LASTEXITCODE -ne 0 -or (Select-String -Quiet -Path $log -Pattern '^\s*(SCRIPT )?ERROR:')) { throw "Failed $suite" }
}
py -3 tools/verify-incident.py $out
if ($LASTEXITCODE) { throw 'Replay or actor view failed' }
cargo test --locked -p sim-cli --test cli velin_1000_day_digest
if ($LASTEXITCODE) { throw 'Native digest comparison failed' }
& .\target\debug\sim-cli.exe history --save "$out\incident-work.db" --entity person:103 --actor 1
& .\target\debug\sim-cli.exe inspect --save "$out\incident-overrun.db" --actor 1
& $godot --path frontends/godot
```

## Expected results

* Both runs end with `Velin incident passed`. The external checker reports nine matches. As Mira, the history for person 103 in the work save contains Begin, Repelled and Escaped. As Ivo (actor 4), the same query returns an empty list. The overrun save retains Mara under curfew and 32 strain for Mira.
* For a manual run, read the Quay Notice on the clinic approach, follow the east passage and use **X** at the brick Salt House doors. If following, ask Neri to wait there with **C**. Use **E** to accept the Kestrel. Dodge the amber warning, interrupt Orra, break the rail and call Mara with **E**. Walk back to the marked slip and use **X**. Check **Tab** before and after a load. Use **C** near Neri to rejoin and try a workshop job.
* On another run, remain in Orra’s marked area. Wait for Mira to stand, then try **B** at the clinic when supplies are available. Also try leaving during a patrol and waiting a day. The patrol resumes on your return. The seal and the issue keep their accepted state.
* Use a separate test profile for manual saves if you need to preserve an existing `user://clinic-district.db`. Automated route exports use the temporary directory above.

## Rendered review and optional recording

Close the interactive game before measuring. Run the first command alone for the timing record. The second saves eight stills to a fresh absolute directory. The last is optional and creates a local AVI. Captures add readback and encoding time. Use only the first run for comparison.

```bash
godot --path frontends/godot --audio-driver Dummy --rendering-method gl_compatibility --resolution 960x600 --disable-vsync --fixed-fps 60 --script incident_review.gd 2>&1 | tee "$VELIN_INCIDENT_DIR/route.log"
godot --path frontends/godot --audio-driver Dummy --resolution 1152x720 --disable-vsync --fixed-fps 20 --script incident_review.gd -- --stills "$VELIN_INCIDENT_DIR/stills"
godot --path frontends/godot --resolution 960x600 --fixed-fps 20 --write-movie "$VELIN_INCIDENT_DIR/shift.avi" --script incident_review.gd
```

```powershell
& $godot --path frontends/godot --audio-driver Dummy --rendering-method gl_compatibility --resolution 960x600 --disable-vsync --fixed-fps 60 --script incident_review.gd 2>&1 | Tee-Object -FilePath "$out\route.log"
& $godot --path frontends/godot --audio-driver Dummy --resolution 1152x720 --disable-vsync --fixed-fps 20 --script incident_review.gd -- --stills "$out\stills"
& $godot --path frontends/godot --resolution 960x600 --fixed-fps 20 --write-movie "$out\shift.avi" --script incident_review.gd
```

To compare with the reviewed V5 renderer, extract `git archive b0bad1ec8fa559c637c4c735aa4e9064d01b8c78` into a separate directory. Copy just `incident_smoke.gd` and `incident_review.gd` into its `frontends/godot`. Build the archived extension with `cargo build --locked -p godot-extension`, import with `tools/prepare-godot.py` and run the first render command there with a different log name. The script detects the absence of the incident and finishes at the quay. Run both editions on the same display and avoid competing work.

For the short startup comparison, use the same probe path in both checkouts. Run each command three times in a fresh process. This measures the synchronous street mount and scene readiness in microseconds, excluding import, startup of the engine, and drawing. The probe path should point to the V6 checkout throughout. On the third run append `-- --day` to run a complete day at the entrance and measure all 80 native resident updates. Use the debug extension for those counters.

```bash
probe="$PWD/docs/incident/startup.gd"
godot --headless --path frontends/godot --fixed-fps 60 --script "$probe"
```

```powershell
$probe = (Resolve-Path docs/incident/startup.gd).Path
& $godot --headless --path frontends/godot --fixed-fps 60 --script $probe
```

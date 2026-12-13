# Foundry 01 testing

Use Godot 4.7.2 and Rust 1.100.1, the versions pinned for Velin.

```sh
cargo build --locked -p godot-extension
python3 tools/prepare-godot.py
godot --path frontends/godot res://foundry/foundry_01.tscn
bash tools/test-godot.sh foundry_smoke
```

On Windows use the same launch arguments with the console executable or Godot alias. Use `python tools/prepare-godot.py --godot <executable>` if the executable is outside PATH.

## Acceptance

The independent smoke suite exercises the native Foundry bridge, scene reset, pause and single stepping, both camera views, condition profiles, wall and camera clearance, low traversal, manipulated object identity, storage, invalid uses and replay of tagged custody. Compare physical positions with tolerances. Compare custody views and Rust digests exactly. Both CI platforms include Foundry in their Godot suite list. Run the existing Velin suites and strategic digest tests alongside the Foundry checks.

```sh
cargo test --locked -p sim-core --test foundry
godot --headless --path frontends/godot --fixed-fps 60 --script foundry_smoke.gd
```

## Interactive route

Start in the courtyard. Walk through the central opening into the hall and use the west workshop and east office door. Walk the control room ramp and inspect the console. Switch views while moving and while holding a crate. Rotate a held crate, release it beside a wall and wait for it to settle. Move a small ordinary prop to the storage locker. Take the tagged case from the workshop pad and store it on the hall pad. Checkpoint, move it again, restore, then run replay from the developer panel. Use a slow condition preset, verify its effect in both views, and reset.

For A3, leave the movement preset on **Follow character**. Press **E** beside the hall step drill, check for **Winded**, and switch views while moving. Checkpoint in F1, rest at the courtyard bench, verify replay, then restore and check that the movement limit returns. Repeat in practice mode and verify the command count stays fixed. The native regression also checks independent NPC exertion, privacy, invalid contacts and rejection of altered journal data.

Assess camera comfort, head and body clearance, readability, sound, physical responsiveness and whether both perspectives can complete the route. Record hardware, viewport, software settings and workload for performance samples.

## Rendered route and frame sample

Set a writable capture filename prefix to record both camera views, the control room, a manipulated crate, the developer panel and the tagged case route. Add the benchmark switch for 120 measured draws at the courtyard spawn after 40 warm-up draws.

```sh
REVOLUTION_FOUNDRY_BENCHMARK=1 REVOLUTION_FOUNDRY_CAPTURE_PREFIX=/tmp/foundry \
  godot --path frontends/godot --disable-vsync --fixed-fps 60 --resolution 1280x800 --script foundry_smoke.gd
```

The sample includes Godot simulation and rendering at the courtyard spawn. Keep driver, window size, renderer and current workload with the result. Assess subjective feel and sound in a separate interactive playtest.

| Window | Mean of 120 draws | Draw calls in last frame |
|---|---:|---:|
| 800 × 600 | 19.56 ms | 331 |
| 1280 × 800 | 41.89 ms | 331 |

Measured on the AMD EPYC 9V74 cloud instance with Mesa llvmpipe and Godot 4.7.2 Compatibility. The scripted route used an ALSA null device for the rendered checks. Linux validation included the 12 Godot suites, the 65 Rust tests and exact replay of six current and three older Velin saves.

The A3 exertion increment passed 66 Rust tests, all 12 Linux Godot suites and exact replay of six earlier Velin SQLite saves. Its automated rendered route passed at 800 × 600 with Godot 4.7.2 Compatibility and Mesa llvmpipe. The courtyard averaged 20.58 ms across 120 draws with 333 draw calls in the last frame. Windows play feel and sound still require a human playtest.

## Motion and physical fall

Run `bash tools/test-godot.sh motion_smoke` for the shared pawn's crouch clearance, sprint clip, fall from four metres, physical head displacement and recovery to the same skeleton. The rendered variant accepts `REVOLUTION_MOTION_CAPTURE_PREFIX` and `REVOLUTION_MOTION_BENCHMARK=1`. Its 960 × 600 Linux run captured crouch, run, the grounded fall and the service-cap variant. With Godot 4.7.2 Compatibility and Mesa llvmpipe on AMD EPYC 9V74, standing at the hall entrance in third person averaged 59.53 ms over 120 draws following 40 warm-up draws, with 199 draw calls in the last frame.

In Foundry on Windows, hold **Ctrl** and walk under the inspection rack on the west side of the courtyard. Release **Ctrl** beneath the rack and walk out. Repeat in the other view. Sprint across the courtyard and strafe while holding a light object. In F1, try the physical fall, observe recovery and change chase distance and sensitivity. Assess camera comfort and limb contact with real input and hardware.

## Action and society cycle

Use the Foundry launch command above. Hold Ctrl beneath the west courtyard clearance rack, release it under cover, and move clear to stand. Switch cameras while crouched and while carrying. In F1, test a fall and recovery. Sprint a full courtyard length, compare energy before and after, then try the office first-aid contact following a hard landing. At the lamp desk press E to begin and H to interrupt. Resume, then operate the lamp or ask the helper to finish. Carry the tagged case into receiving for the second incident. Overload the marked hall bench, checkpoint its broken condition, rebuild it, and restore. Check camera clearance, pose transitions, sound and response on Windows.

The automated Linux software-rendered courtyard sample at 800 × 600 averaged 37.58 ms across 120 draws, with 425 draw calls in the last frame. The earlier A3-only scene averaged 20.58 ms at that resolution. The new scene includes two active helpers, more fixtures and character presentation work. The separate 960 × 600 motion test at the hall entrance averaged 59.53 ms with 199 draw calls. Both use Godot 4.7.2 Compatibility and Mesa llvmpipe on AMD EPYC 9V74.

### Crew dispatch and short recovery

At the Foundry workshop, take the tagged case and approach the receiving desk inside the hall. Press **E** to open the discrepancy and **E** again to dispatch Sima. The F1 panel shows the assigned duty and last confirmed room. Follow Sima through the hall doorway to the courtyard reader. Walk to the opposite end of the apron and return. A distant helper leaves active physics, and the same character returns when approached. Restoring a checkpoint resumes from its last confirmed route point. Advancing a strategic day carries an eligible pending assignment forward by one authored route point.

In a newly started Velin district, hold **Shift** and walk from the Service Yard entrance to Canal Clinic intake. Inspect energy in the journal. Stand still with the journal closed for eight seconds and inspect it again. The same character recovers in either view. **B** at the clinic intake requests staffed care for strain or lasting impairment, using clinic stock. The active sampling area covers the Service Yard and clinic corridor. Older saves retain their embedded condition rules.

## Echo court

Launch Foundry 01 and approach the Echo Court desk in the eastern courtyard. **E** starts a round against Lio. Click to send a signal toward the receiver on his chest. **Q** switches between the three-charge Halo and the two-charge Prism. The Prism reaches a wider area at short range. **R** cycles the current cell. An amber floor ring marks Lio’s next return. Step clear before it sounds. **V** switches perspective while preserving the round. **H** at the desk withdraws. The first receiver with three confirmed contacts overloads. Use **E** at the desk to play again.

Use the F1 checkpoint before firing, then compare both receivers after restoration and run replay. Round identity, receiver contacts, issued equipment and resulting fatigue belong to Rust. Aim, cell charge, local cooldowns, effects and falling poses belong to Godot. A new round initializes both cells. The **Reduced** signal effects option suppresses moving flashes while retaining text, aim and the ground warning.

Run the native and frontend regressions from the repository root:

```sh
cargo test --locked -p sim-core --test echo_court
godot --headless --path frontends/godot --fixed-fps 60 --script echo_smoke.gd
```

Set `REVOLUTION_ECHO_CAPTURE_PREFIX` to a writable filename prefix in a rendered run to capture the receiver exchange and its outcome.

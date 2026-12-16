# Last Shift at Salt House · reviewed action slice

> This page covers the independent Ren Vale reference. [Mira’s ordinary campaign route](M2.7E.md) uses the same physical shift and the Velin journal.

This page records the reviewed action slice at `a2d4a471`. The character-art branch keeps its scenario and adds new character meshes, equipment exteriors, shared hand placement and a tool-case interaction. [Current character presentation and measurements](CHARACTER_ART_CYCLE.md)

Ren enters the loading slip while Mara calls from the sealed intake. Patrol marshal Orra crosses the pump floor with an issued Custodian arc inductor. The marshal's wind-up marks the floor where the discharge will land. Ren can move clear, use the doorway for cover or interrupt Orra with the Kestrel. Two confirmed discharges can stagger and repel the marshal. A direct strike breaks the steel intake seal and throws the rail sections and nearby tool cases. Mara waits for Ren to call her through. The other ending leaves Ren injured and the intake under curfew.

The upper tank, feeder lines and two wet wells explain the building's purpose from the slip through to the instrument board. A curfew order interrupts the ordinary shift furniture. Original fork housings, charge-wheel details, workwear pockets, brows, ears and shared ready, walk and recoil clips are visible in both camera modes. First person uses the character's legs, a short forearm and a camera-mounted copy of the issued equipment. The chase camera follows the same collider, condition and sight target.

[Windows launch and controls](../README.md#windows-launch) · [Gameplay recording](media/salt-house/last-shift.mp4)

| Rendered view | Detail |
|---|---|
| [Loading slip](media/salt-house/00-tidal-works.png) | Header tank, pipe bridge, occupied works and posted curfew |
| [First person](media/salt-house/01-loading-slip.png) | Issued equipment and ordinary HUD |
| [Third person](media/salt-house/02-third-person.png) | Shared body entering the pump floor |
| [Pump floor](media/salt-house/03-pump-floor.png) | Marshal reaction, instrument board and wet wells |
| [Intake seal](media/salt-house/04-seal-burst.png) | Visible discharge, released fragments and opened rail |
| [Mara](media/salt-house/05-shift-worker.png) | Shared spectacle head and patched canvas vest |
| [Aftermath](media/salt-house/06-aftermath.png) | Mara on the loading slip after release |

## Simulation and replay

Ren (101), Orra (102) and Mara (103) belong to the Salt House scenario. Rust checks the actor, participants, issued equipment, phase, reported contact and exit fixture. Successful actions record private encounter history for all three participants. Fixture damage is public. Repelling Orra records strain and stress for Orra. An overrun applies those changes to Ren. Loading projects the outcome, damage and character condition back into the scene. The crossing animation, aim, initial stagger, patrol timing, muzzle trails and fragment trajectories are local to the active scene.

The Godot regression drives movement, camera switching, firing and calling Mara through, then waits for her to reach the slip. It saves to SQLite, loads a fresh native session, verifies replay, and exercises the overrun and restoration paths in headless mode. The Rust regression also rejects a witness or unissued actor attempting to open the encounter, an out-of-range resolution and an escape through an intact exit. An earlier campaign continues to use its embedded content.

From the repository root on Linux, with the pinned tools on PATH:

```sh
cargo build --locked -p godot-extension
SALT_TEST_SAVE=/tmp/salt-house.sqlite bash tools/test-godot.sh salt_house_smoke
cargo run --locked -p sim-cli -- replay --save /tmp/salt-house.sqlite
cargo run --locked -p sim-cli -- resume --save /tmp/salt-house.sqlite --days 3 --out /tmp/salt-house-day3.sqlite
cargo run --locked -p sim-cli -- replay --save /tmp/salt-house-day3.sqlite
cargo test --locked -p sim-core --test salt_house
```

Set `SALT_VIEW=first` or `SALT_VIEW=third` to complete the route in one perspective. Set `SALT_CAPTURE` to an existing absolute output directory on a rendered run to write the seven screenshots. The recording uses Godot movie mode on the same input route. Replay compares the exact strategic result of the recorded input stream. Independently aiming at the rail can produce a different centimetre contact in the stream.

## Verification

All 91 Rust workspace tests, rustfmt and all-target Clippy passed on Linux. All 15 existing Godot suites ran alongside the new Salt House suite. The headless camera-switching route produced six events at tick 0 and digest `2f9d6b8d8c779b686548d5f019b542817b43243b58da2ee7f0b34ea269cb3cb9`. The CLI resumed that save through day 3 and replayed all 12 events with digest `badcdebb138707c4a10977ec922d8b722c08894c8c89d5d6559780e560fbc610`.

The completed Godot save is included for independent inspection. From any supported Rust development machine, replay it without launching the game:

```sh
cargo run --locked -p sim-cli -- replay --save docs/media/salt-house/last-shift.sqlite
```

The existing Velin campaign also matched at day 60 after a day-30 save and resume, with 245 events and digest `ccfee296d5e4f8017757e3ac6f93189ec219b8176ce46ac4c513142d2fda3934`.

## Render performance

At the slip entrance, 90 rendered frames after 30 warm-up draws had a **40.8 ms median** and **59.7 ms P95**. The final frame issued **284 draw calls**. This was the playable scene at 960 × 600, 75% internal 3D scale, OpenGL Compatibility, Godot 4.7.2, Intel Xeon Platinum 8573C and Mesa 25.0.7 llvmpipe on Linux. A single 1024-pixel directional shadow map covers the playable building. The measured median corresponds to about 24.5 FPS on this software renderer. Movie mode captures at a fixed timestep and does not measure real-time performance.

```sh
SALT_BENCH=1 SALT_BENCH_ONLY=1 godot --path frontends/godot --resolution 960x600 --audio-driver Dummy --disable-vsync --fixed-fps 60 --script salt_house_smoke.gd
```

## Limits

This is one isolated location, with one marshal, one detained worker and a single destructible exit. The two inductors share a model. The first-person forearm is a simplified presentation mesh. Other shift employees exist at strategic detail. Local movement resumes from an authored position for the saved phase. Only consequential character condition, fixture state, equipment issue and encounter history persist. Manual Windows play feel, hardware-GPU performance and the listening experience on speakers or headphones remain unverified.

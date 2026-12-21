# Testing and acceptance

## Seamless Velin

Run from the root with the pinned Rust 1.100.1 toolchain, rustfmt, Clippy, Python 3 with Pillow for the asset audit, and Godot 4.7.2 Compatibility. See [Windows commands](M2.8A.md#windows-powershell) and [the route and findings](M2.8A.md).

```bash
python3 tools/verify-seamless.py --mode full --godot godot
```

The runner stops with a nonzero exit on a failed subprocess, Godot script error, missing walk result, incomplete circuit or replay mismatch. It prints a new temporary directory for each run. Keep its summary, logs, saves and digest list outside Git. Set `--out` to choose their parent. Nothing uses the player's journal slot.

* **Full** checks formatting, Clippy, workspace tests, population assets, native build and import, all 25 earlier smoke suites, incident and Hall exports, the 8 Hz working day, the v4 restore, the v7 integrated walk and the checkpoint probe. It then runs the new campaign checks below. Run the separate [v7 display checks](#integrated-velin-v7-acceptance) with an available desktop.
* **Quick** runs both cameras with `python3 tools/verify-seamless.py --mode quick`. It loads v5–v7 and returns to a v8 journal save. It checks every door and flight in both cameras, worker sightlines, refusal and reversal, intake, aftercare, Neri's trail, pay, storage, rescue and the Hall, withdrawal, overrun and quiet travel. Three round trips per link exercise running, backing up and crouching. The monitor records the pawn, camera, floor instances, actors, displacement and accepted sides every physics tick. Deliberate journal loads and time skips are separate from measured walking. Separate export directories hold each route and camera. The runner checks versions in SQLite, validates each completion marker and compares replay digests for every v8 export including nine interim saves per view. The runner also advances all nine interim saves by a day using `sim-cli resume`, reopens them in the game and checks that saving them again preserves the CLI digest. The district walk and repeat circuit must each produce the same result in both views. The continuous walk also runs at 24 and 60 fps with equal strategic digests. See [the recorded route results](seamless/walks.csv). The 1,000-day digest runs alongside a fresh one-day resident watch. Use `--days 7` for the whole week or `--mode walk` for that older default. Full verification always watches seven days. Foundation on Linux and Windows runs `--mode quick --prepared` after its existing build, import and historical checks.
* **Capture** runs a display with the player's camera, scripted controls, 24 fps Movie Maker and Dummy audio. Run `python3 tools/verify-seamless.py --mode capture --route court --view third`. Use `--route district-walk` without a view to run the entire continuous circuit once per camera. Omit the route and view to record the five shorter routes in both cameras.
* **Benchmark** uses live draws. Create a separate baseline with `git worktree add --detach ../velin-m27h c0b50fc2c0e0a7f767c08be6c7680894e509540e`. Close other GPU work and run `python3 tools/verify-seamless.py --mode benchmark --baseline ../velin-m27h --resolution 640x400 --passes 5`. The output includes per-link `timings.csv` and startup, renderer and memory details in `runs.csv`. The driver refuses movie capture, fixed playback or a headless display as timing sources. Record the adapter and actual resolution with the results.

* **Compare** uses the clean benchmark checkout. Run `python3 tools/verify-seamless.py --mode compare --baseline ../velin-m27h`. The driver walks to three exterior and two interior viewpoints. The runner checks campaign, space, feet, sight, field of view and 1280 × 800 PNG headers. Interior positions use local coordinates. The three portrait references use the separate studio.

## M0 required checks

Use actual deterministic fixtures and assertions; document commands, seed, content/rules versions, exit status and environment. Test meaningful transitions, not only serialization or constructors.

| ID | Test | Expected evidence |
|---|---|---|
| T01 | Same seed + same inputs, two independent runs | Same canonical state digest and ordered historical event payloads |
| T02 | Save mid-run, reload and continue | Same final state and events as uninterrupted run; allocator/RNG/scheduler preserved |
| T03 | Replay accepted commands and external outcomes | Same digest; rejected/duplicate command behavior documented |
| T04 | Different seed | At least one observable stochastic outcome differs in suitable fixture; invariants preserved |
| T05 | Invalid input/references/schema | Actionable errors, no partial state change; unsupported save not corrupted |
| T06 | NPC autonomy | Membership/job/service/mission changes occur without player commands |
| T07 | Authority and lifecycle | Unauthorized or unavailable actor rejected; valid member command succeeds; no dangling IDs |
| T08 | Control vs support | Abstract control event changes controller; support remains separately governed, not instant transfer |
| T09 | Institution continuity | Controller or operator change does not implicitly destroy institution/property |
| T10 | Money/resource conservation | Successful atomic transfer; insufficient/invalid transfer rejected unchanged |
| T11 | Contradictory claims | Two conflicting sources coexist; ordinary actor cannot query hidden truth, direct or via history links |
| T12 | History and prehistory | Generate prehistory with meaningful linked events; timeline sorted; references valid after reload; repeatable |
| T13 | Mission grounded in state | Opportunity arises from actual condition and can resolve independently; no duplicate reward |
| T14 | Read-only views | Changing query order/frequency and inspector use does not change domain digest |
| T15 | Persistence integrity | Transactional save, load validation and graceful bad version/invalid reference handling |
| T16 | Bridge (if executable) | Godot imports/loads native library, core-backed snapshot changes, command round-trip, presentation changes from true state; no duplicate sim |
| T17 | CLI | Documented commands execute, deterministic digest and clear invalid-input exit codes |

Suggested CLI surface (adapt names explicitly in README): `sim-cli run --scenario scenarios/industrial_district.toml --seed 42 --days 60`, `generate --seed 42 --days 30 --out campaign.db`, `inspect --save campaign.db --entity <id>`, `history --save campaign.db --entity <id> --view developer`, `replay ...`, `resume ...`. Prefer simple coherent argument parsing; don't implement unused commands. Include runnable example IDs and expected nontrivial output. Explicit privileged developer flag for objective views; default actor view should require actor context or refuse. CLI developer capability is local trusted tooling, not player entitlement.

## Broader strategy

Unit tests for permissions, numeric bounds, state transitions and rules; scenario tests for cross-domain outcomes; property tests/fuzzing for validation and resource invariants when justified; regression tests for replay, migrations, tier transitions and historical references. Test single writer vs read queries; concurrency determinism when worker tasks introduced. Cross-platform comparison of canonical digests is separate future verification. Never infer deterministic Godot physics from fixed timestep alone. Replay logs accepted external physical outcomes rather than rerunning engine. Test save corruption, interrupted writes, stale commands, duplicate event IDs, access control, inference fallback, quest invalidation and no hidden info in projections. Later test loaded/unloaded actor transitions and no double population or resources; network malicious clients and authority once multiplayer exists.

## Performance and graphics

Record release build, CPU/RAM, seed, scenario size, ticks, elapsed time, events and memory if available. M0 smoke benchmark only; do not use arbitrary pass thresholds or claim national-scale readiness. Later benchmark persistent population, active agents, scheduling, long history generation, storage and queries. Godot headless import/smoke tests verify integration only, not FPS, visuals, responsiveness or interaction feel. Locally verify first/third person, input, menus, action feel, lighting, UI readability, save/load, accessibility and performance on representative hardware. Screenshots/video and timing capture later. Document anything not run, including native Windows/Linux and optional models. CI must separate core and native jobs if toolchains differ.

## Implemented M0 runner locations

`crates/sim-core/tests/acceptance.rs` implements domain/replay/knowledge checks; `crates/sim-store/tests/persistence.rs` checks real SQLite continuation, corruption and transactional rollback; `tools/sim-cli/tests/cli.rs` runs the actual CLI subprocesses. `frontends/godot/smoke.gd` loads the real scene/native extension and asserts Rust state, a validated command, rejection, scoped reports and independent material changes. Use [README.md](../README.md) for executable commands and [M0_STATUS.md](M0_STATUS.md) for the executed results and explicit unrun platform/interactive checks.

## M1 service yard

`crates/sim-core/tests/yard.rs` checks both route transitions, invalid range/site/state, blocked bypass, condition, aid and recovery, scope of injury history, snapshot validation and replay. `frontends/godot/yard_smoke.gd` drives both cameras and movement, checks the gate collider before and after interaction, completes both routes with scene inputs, observes a physics contact and round-trips SQLite. Set `REVOLUTION_YARD_SMOKE_SAVE` to an absolute path to retain the Godot-generated save, then run `cargo run --locked -p sim-cli -- replay --save <path>` to verify it through the headless core.

## M2 clinic district

`crates/sim-core/tests/district.rs` checks matching player consequences across both encounter routes, stock conservation, restrictions on remote, bypass and duplicate interactions, autonomous relief, an outstanding parcel delivered after the courier, and replay after a mid-carry snapshot. `frontends/godot/district_smoke.gd` walks through the street, brief, gate, pickup and return using real input. It exercises both routes, checks the intake sign, advances the live district scheduler without interacting, and saves and reloads a Godot campaign. Set `REVOLUTION_DISTRICT_SMOKE_SAVE` to an absolute path to retain that SQLite save for CLI replay.

## M2 population

`crates/sim-core/tests/neighborhood.rs` checks the 100-person roster, unique identities in the bounded street view, rotating work participation, invalid content, and replay after reload. The district smoke now checks pedestrian motion, node identity across repeated snapshots, and daily rotation. Set `REVOLUTION_DISTRICT_LEGACY_SAVE` to an earlier M2 save with a hand-delivered parcel to also verify that opening it preserves the outcome and clears the expanded street actors. The Linux smoke loaded an actual preceding M2 SQLite save. The 100-person seed 42 CLI run reached 60 days and 949 events, then replayed to the same digest.

## M2 paid workshop shifts

`crates/sim-core/tests/workshop.rs` checks range, contention, cancellation, single payout, treasury depletion, stock accounting, rollover and replay. It also checks that a snapshot cannot restore a paid batch as pending. `frontends/godot/workshop_smoke.gd` walks to both stations, cancels and reclaims a shift, saves a packed batch and reloads it before checkout. It checks the confirmed wage and the workshop stock. Set `REVOLUTION_WORKSHOP_SMOKE_SAVE` to an absolute path to retain the completed SQLite save for CLI replay. Set `REVOLUTION_WORKSHOP_LEGACY_SAVE` to a preceding M2 district save to verify that it opens without the new stations.

## M2 clinic companion

`crates/sim-core/tests/companion.rs` checks proximity, order ownership, wait-anchor persistence, history visibility, custody transfer, duplicate delivery, attendance and replay. `frontends/godot/companion_smoke.gd` recruits Neri using normal inputs, waits and resumes, walks through the open gate and delegates the parcel. It saves and reloads the carrying state, then completes the shared delivery. Set `REVOLUTION_COMPANION_SMOKE_SAVE` to an absolute path for CLI replay or `REVOLUTION_COMPANION_LEGACY_SAVE` to a preceding M2 save for a compatibility check.

## M2 civic plaza

`crates/sim-core/tests/civic.rs` checks the three registries, proximity, eligibility, exclusive stewardship, authority, reserve stock, actual delivery and replay. It also checks that the normal courier still works and that territorial control can change independently of popular support and office ownership. `frontends/godot/civic_smoke.gd` completes a shift, walks around Canal Clinic to the plaza, joins the Civic Circle, requests office, dispatches and reloads a pending shipment, observes reserve relief, returns the office and verifies the public control sign. `REVOLUTION_CIVIC_SMOKE_SAVE` retains the SQLite save for CLI replay. `REVOLUTION_CIVIC_LEGACY_SAVE` tests loading a preceding M2 campaign without the plaza.

## M2 East Quay

`crates/sim-core/tests/waterfront.rs` checks spare custody, geographic validation, both standby signals, full and partial water coverage, capacity, water conservation, autonomous recovery, incompatible shipments, snapshot validation and replay. `frontends/godot/quay_smoke.gd` walks across Civic Plaza, repairs from the physical depot, reloads the carried spare, tests both signals in another campaign and checks the crew recovery and market display. Set `REVOLUTION_QUAY_SMOKE_SAVE` to retain the SQLite save for CLI replay and `REVOLUTION_QUAY_LEGACY_SAVE` to test an earlier civic plaza campaign.

## M2.5 Service Yard

Build the extension, then run the Linux smoke helper. It prepares the project before launching the tests.

```sh
bash tools/test-godot.sh smoke yard_smoke district_smoke workshop_smoke companion_smoke civic_smoke quay_smoke
cargo run --release --locked -p sim-core --example transaction_timings
```

The timing example uses seed 42, the clinic district with and without the neighborhood roster, and 31 independent samples per cell. It times a one-credit transfer, a rejected oversized transfer, and one simulated day. The setup clone is outside the measurement. On a Cloud AMD EPYC 9V74, release profile, median microseconds were:

| People | History (days / events) | Accept | Reject | Advance |
|---:|---:|---:|---:|---:|
| 12 | 1 / 3 | 6.5 | 2.2 | 7.2 |
| 12 | 60 / 244 | 58.9 | 21.1 | 62.1 |
| 100 | 1 / 3 | 23.9 | 10.5 | 26.4 |
| 100 | 60 / 949 | 280.8 | 82.3 | 295.6 |

For a Windows playtest, launch the game using the README commands and add `-- --yard-only` for the isolated encounter. Try V at the entrance, sprint along the left wall, brake and jump. At the side console, press E, Escape, E, Enter. The display should release the interlock and restore the previous camera. Open the gate and restore the relay. In a fresh run, approach the automaton, listen for a rising charge and a lower discharge, step clear of the lit ring, then pulse it three times. In the full district, talk to Neri with F before and after resupplying the clinic. Check sign readability and camera clearance at your normal window size. A rendered run of `yard_smoke.gd` with `REVOLUTION_YARD_CAPTURE_PREFIX` set to a writable file prefix saves comparable online and restored views.


## M2 Freight Basin

`bash tools/test-godot.sh quay_smoke` drives both freight routes using real movement, tests fall recovery, checks the market board and reloads a completed route. Set `REVOLUTION_FREIGHT_LEGACY_SAVE` to a pre-basin East Quay campaign to exercise its original boundary. Core tests cover remote and repeated interactions, replay, the autonomous crew opening and the water requirement for the freight welfare bonus.

## M2.6 local player ownership

The acceptance test binds a local player after seven simulated days, exercises autonomous NPC affiliation and explicit player affiliation, reassigns control, checks that the former character resumes the NPC routine, and verifies snapshot and replay equality. The native `smoke.gd` suite checks that the player’s membership survives stepping through the daily affiliation phase. The Windows and Linux CI jobs both run the full smoke suite.

## M2.6 faction appearance and service presentation

The Rust sparse-faction test checks that authored profiles survive snapshots and replay, and rejects invalid emblems. `smoke.gd` exercises the production faction display with a nonconsecutive ID and the neutral fallback. `yard_smoke.gd` checks the offline and restored relay states, response to an accepted pulse and restoration after reload. For rendered comparison, run the yard smoke with the Compatibility renderer at 1280×800 and 800×600 and set `REVOLUTION_YARD_CAPTURE_PREFIX` to a writable file prefix. It captures the approach and the relay bay before and after restoring service.

For a Windows playtest, launch with `-- --yard-only` and use either encounter route to enter the relay bay. Compare the amber fixtures and offline sign against the teal fixtures and service sign after pressing E at the relay. The hum changes with service. With audio muted, the sign and colored lights still indicate the state. Open the full district to see faction profiles at the Civic Plaza registries.

## M2.6 relay cartridge and shared terminal focus

`yard_smoke.gd` completes both routes with the cartridge, changes terminal pages, cancels and confirms actions, and saves and loads the item in transit. `district_smoke.gd` and `companion_smoke.gd` continue through the cartridge to clinic delivery. The Rust yard tests reject remote pickup, duplicate pickup, installation by a different actor and tampered snapshot custody. Civic smoke also exercises the earlier adapter view without a controller ID.

## M2.6 playable Service Yard reference

The project owner accepted the Service Yard playtest at `805a908` on December 11, 2026. All seven Godot smoke suites and the yard and quay save replays passed in Linux and Windows CI. Rendered Linux checks covered both encounter routes at 1280×800 and 800×600, with the warning and relay state visible with audio muted. [Foundation workflow](https://github.com/mirstar13/revolutions/actions/runs/48746087215)

The yard smoke drives both routes, checks the warning ring and expanding wave, jumps across one discharge, takes one grounded hit on the next, and interrupts a later charge with a validated pulse. It then completes the relay with a cartridge and checks the resulting save. The Godot tests run on Linux and Windows CI. For a rendered check, the existing capture option also saves the charging phase.

For a short interactive Windows playtest, use Godot 4.7.2 and launch the fresh district. In the yard, switch views with V, enter the amber ring and jump just before the wave reaches you. Click during a later charge from close range to interrupt it. Complete the relay, then carry clinic supplies through the normal delivery route. Start a fresh run for the side console route and compare the relay state and return trip. Repeat the warning with audio muted and check that the ring and prompt still communicate the charge.

The release transaction example also measures the 100-person Service Yard, clinic and neighborhood fixture after 365 and 1,000 days. These are medians across 31 trials for each operation on an AMD EPYC 9V74, outside the renderer.

| Days | Recorded events | Accept a command | Reject a command | Advance one day |
|---:|---:|---:|---:|---:|
| 365 | 6,081 | 1.66 ms | 0.43 ms | 1.68 ms |
| 1,000 | 16,612 | 5.12 ms | 1.35 ms | 5.32 ms |

## Journal staging

The overflow regression advances past a shipment and autonomous commands, then emits incident claims before a production overflow. It checks full rollback, retries the first day and verifies replay. Run it in debug and release builds to check rollback with and without debug assertions.

```sh
cargo test --locked -p sim-core --test acceptance checked_production_overflow_rolls_back_an_entire_advance
cargo test --release --locked -p sim-core --test acceptance checked_production_overflow_rolls_back_an_entire_advance
cargo run --release --locked -p sim-core --example transaction_timings
```

After reusing journal storage during staging, the same AMD EPYC 9V74 fixture produced the following medians across 31 trials. Full validation still walks committed history after a successful operation.

| Days | Recorded events | Accept a command | Reject a command | Advance one day |
|---:|---:|---:|---:|---:|
| 365 | 6,081 | 1.24 ms | 0.013 ms | 1.28 ms |
| 1,000 | 16,612 | 3.20 ms | 0.016 ms | 3.41 ms |

Linux and Windows CI compare the same 1,000-day seed 42, 100-resident fixture against the digest captured at `db2fd0f`. The fixture also compares every event during replay. This checks strategic determinism for the recorded fixture. The engine saves still have separate native replay checks on each platform.

## Companion dialogue

The companion smoke presses F at Neri's post, after handing her a parcel and after the shared delivery. It presses F again from her post after reloading the campaign. The Rust test checks range, the post anchor, access while she accompanies another character, and the difference between a delivery partner and a visitor. Reading a reply leaves the campaign state and replay digest unchanged.

## Velin social profiles

The society tests compare affiliation choices at two civic engagement levels with the same beliefs, verify player autonomy and eligible departure, and compare actual production with and without a skilled crew. They exercise actor and developer visibility, reject malformed profile references and bounds, and replay the profiled campaign after reloading. The 1,000-day accepted fixture checks compatibility for scenarios without profiles.

```sh
cargo test --locked -p sim-core --test society
```

## Developer inspector

The CLI report test exports a real campaign and checks the embedded developer snapshot, literal display of campaign text and full precision for stock values above the browser's safe integer range. The report refuses an existing output path, and replay verifies the source save after export. An exported report runs locally with embedded data, styles and scripts.

The same test checks that a recorded affiliation appears in both the character's and the organization's Legends index. Export a save with `cargo run --locked -p sim-cli -- developer-report --save <path> --out <new-html-path>`. In Legends, search for the Courtyard Co-op or its founder. Check the phase and founding day, switch between key and all recorded events, and follow the founding event's work evidence into History. A character or faction link opens the same timeline as its Legends directory entry.

A rendered Chromium check of a 14-day, 100-resident save exercised the five views, text filtering, pagination and event details at desktop and mobile widths. The character view reads the same scheduled activity as the district's staffing rules.

## Industrial Workers' Quarter

The quarter Rust tests cover qualification through worked shifts, remote and duplicate vote rejection, one ballot per resident, private vote and home views, quorum and a reserve shortfall. They compare the observer tie-break with a player casting the deciding vote, reject a tampered tally and replay the recorded result. The Godot smoke walks from Civic Plaza into Mira's home, completes the normal paid shift, votes, checks the installed lamps and round-trips both the open ballot and completed project through SQLite.

The assembly uses the Service Yard terminal components. The smoke verifies that the status page and Escape leave the ballot untouched, restores the first-person camera on cancel and confirms the ballot from the action page.

```sh
cargo test --locked -p sim-core --test quarter
cargo build --locked -p godot-extension
bash tools/test-godot.sh quarter_smoke
```

Set `REVOLUTION_QUARTER_SMOKE_SAVE` to an absolute output path to retain the completed campaign for `cargo run --locked -p sim-cli -- replay --save <path>`. Set `REVOLUTION_QUARTER_LEGACY_SAVE` to a pre-quarter district save to check that loading it closes the west passage. To capture the rendered route, set `REVOLUTION_QUARTER_CAPTURE_PREFIX` and run the quarter smoke with `godot --path frontends/godot --fixed-fps 60 --script quarter_smoke.gd`. Test both camera modes and complete the vote before day 6 during an interactive playtest.

## Quarter inventory

The Rust test verifies exclusive custody, capacity, proximity, resident access, and private locker projections. It rejects a tampered placement and a mismatched transfer event. The Godot smoke borrows a real case, stores it at home, reloads it both stored and carried, and returns it to the lending cabinet. The same rendered case follows its persistent item ID.

```sh
cargo test --locked -p sim-core --test quarter shared_tools_enforce_local_custody_and_survive_replay
cargo build --locked -p godot-extension
bash tools/test-godot.sh inventory_smoke
```

Set `REVOLUTION_INVENTORY_SMOKE_SAVE` to retain the returned inventory for CLI replay. With `REVOLUTION_INVENTORY_LEGACY_SAVE` pointing to an earlier quarter save, the smoke checks that the original quarter loads without the new cabinets.

## Quarter residence schedules

The quarter Rust test checks that Oren and Ivo appear on their respective courtyard paths on days 1 and 2 and that the same residents are absent from actual workshop production on those days. It also checks the 16-pedestrian cap, player reassignment and replay. The Godot quarter smoke checks the rendered resident identity and route on both days.

```sh
cargo test --locked -p sim-core --test quarter quarter_rest_days_move_residents_between_home_and_work
bash tools/test-godot.sh quarter_smoke
```

## Quarter lending office

The Rust tests check eligibility, delegation limits, borrowing during visitor access and returning a loan after expiry. They reject a tampered term and replay the access history. The Godot smoke walks to both terminals, appoints Mira after a paid shift, delegates to Ivo, opens visitor lending, reloads the active term and verifies expiry followed by an NPC appointment.

```sh
cargo test --locked -p sim-core --test quarter
cargo build --locked -p godot-extension
bash tools/test-godot.sh lending_smoke
```

Set `REVOLUTION_LENDING_SMOKE_SAVE` to retain the resulting SQLite campaign for replay. Set `REVOLUTION_LENDING_LEGACY_SAVE` to an inventory campaign without a charter to check that loading it removes the desks and preserves the cabinet. For a rendered check, set `REVOLUTION_QUARTER_CAPTURE_PREFIX` and run `godot --path frontends/godot --fixed-fps 60 --script lending_smoke.gd`.

## Shared memories

The quarter test verifies that participants can recall an appointment, a visitor's journal omits that shared memory, and the scheduled resident can only be reached on the courtyard route. Dialogue leaves campaign state intact. The memory survives expiry and determines which eligible deputy the terminal suggests during a later term. The lending smoke verifies the journal and walks up to Ivo to talk after loading the active term from SQLite. The companion test covers Rust-owned dialogue about a shared delivery.

```sh
cargo test --locked -p sim-core --test quarter --test companion
cargo build --locked -p godot-extension
bash tools/test-godot.sh lending_smoke companion_smoke
```

## District atmosphere

The quay and quarter smoke tests cross area boundaries, check the selected haze, exercise the service modes and reload the resulting campaigns. The quay test verifies pump light level, motor pitch and fade for offline, standby, crew standby and full service. The quarter checks sound after the lamp and shelf decisions. With legacy save paths supplied, both tests verify that removed areas release their sound sources and weather profiles. The yard smoke covers the relay that shares the loop component.

```sh
cargo build --locked -p godot-extension
bash tools/test-godot.sh quay_smoke quarter_smoke yard_smoke
```

For a rendered comparison, use the same camera and resolution for both states. Set `REVOLUTION_QUAY_CAPTURE_PREFIX` and run `godot --path frontends/godot --fixed-fps 60 --script quay_smoke.gd`. It captures the offline, standby and full-service pump from the control station. The quarter smoke captures the assembly before and after the vote with `REVOLUTION_QUARTER_CAPTURE_PREFIX`. A run with a non-Dummy audio driver checks that the full-service pump loop starts playing.

## Cooperative lifecycle

The quarter Rust tests verify work qualification, contact range, independent NPC founding and recruitment, founder departure and permanent dissolution. They reject direct membership changes outside the registry and a tampered lifecycle event. The Godot smoke completes an ordinary paid shift, founds the co-op at the physical registry, saves and reloads, and exercises both outcomes when Mira leaves.

```sh
cargo test --locked -p sim-core --test quarter
cargo build --locked -p godot-extension
bash tools/test-godot.sh cooperative_smoke
```

Set `REVOLUTION_COOPERATIVE_SMOKE_SAVE` to retain the archived campaign for CLI replay or an inspector export. With `REVOLUTION_COOPERATIVE_LEGACY_SAVE` pointing to an earlier quarter campaign, the smoke verifies that the registry desk and its labels are removed on load.

## Public sentiment and live observer

The quarter test checks that a funded project changes support with a causal record while preserving territorial control. The society test compares an affiliation decision before and after adding an aspiration. The inventory tests cover credit and custody conservation, an unaffordable purchase, repeat attempts and reload. The yard, quarter, inventory and cooperative smoke suites exercise the common terminal, carry and encounter components.

`cargo test --locked -p sim-cli --test cli full_velin_campaign_has_the_same_1000_day_digest` runs the full seed 42 campaign with public sentiment enabled. The fixture records 17,451 events at day 1,000. Linux and Windows CI compare the digest from the same fixture.

The rendered review checked character framing, the counter price, the assembly monitor and the co-op charter at 800 × 600 and 1280 × 800 window sizes. At the populated quarter checkpoint on day 1, the Godot 4.7.2 Compatibility renderer averaged 19.02 ms and 25.90 ms per frame respectively over 120 frames with Linux Mesa llvmpipe. These measurements describe the cloud software renderer.

To check the live inspector, launch `cargo run --locked -p sim-cli -- developer-observe --save <path>`. Open the printed address, step one day, run and pause, advance 30 days, and start again with another seed. Check event totals, journal buffer memory, timing and the active Legends route after stepping. Replay the source save to verify its digest after the session.

Run the complete Rust workspace tests plus the Godot motion and Foundry suites for this cycle. The operator-change test changes the live clinic operator between service days, then validates the full support stream. Inventory tests compare merchant sale and organizational loan title after restore and replay.

### Social projection costs

Run `cargo run --release --locked -p sim-core --example social_read_cost` for the two social rules on the 12-person industrial fixture with seed 42. A Linux cloud run with 365 days and 931 events measured a median developer snapshot of 67 µs under v2 and 2 µs under v3 across 15 reads per world. Comprehensive verification took 142 µs and 304 µs respectively. Canonical snapshots grew from 216,833 to 223,970 bytes. These measurements cover a small resident roster and single-process CPU execution. At 30 days and 94 events, corresponding read times were 8 µs and 2 µs and verification times were 19 µs and 34 µs. Full validation deliberately reconstructs social records across all events.

### Millennium replay and population costs

The full version 2 Velin fixture uses the reviewed campaign's version 2 profiles, inventory and public sentiment with seed 42. The 1,000-day digest is `4b89cd676ee08ad50f2c79030e568058df0e7df43abbbc9a6cec6f667fe8ef67`. Its regression saves to SQLite, loads and replays the journal. Both OS workflows run the test. The separate version 1 digest remains `3ce3a52b3f1f47dd0e8796fda4a7f7ad2953bdb78617989a915a086c3626b3ab`. Reproduce with `cargo test --locked -p sim-cli --test cli 1000_day_digest`.

Run `cargo run --locked -p sim-core --example population_cost` for six synthetic industrial-district workloads. These runs clone ordinary residents and retain full validation. A debug Linux run on AMD EPYC 9V74 produced the following elapsed milliseconds. Advance includes one comprehensive validation. Accept and reject are individual transactions. Serialize covers the developer snapshot JSON. Canonical bytes and event counts are emitted by the program.

| People | Days | Advance | Accept | Reject | Full validation | Snapshot | Serialize |
|---:|---:|---:|---:|---:|---:|---:|---:|
|100|7|1.28|0.62|0.07|0.51|0.05|0.51|
|100|60|5.69|2.45|0.07|2.33|0.05|0.45|
|1,000|7|8.61|5.27|0.48|4.75|0.45|4.10|
|1,000|60|52.38|21.46|0.55|20.63|0.37|4.15|
|10,000|7|96.93|53.69|5.01|48.00|4.27|42.86|
|10,000|60|607.51|223.94|5.78|251.37|3.58|39.99|

Peak resident memory across the six workloads was 73.6 MiB. The longest generated 80,151 events. Production profile cost and repeated social reads use the separate social benchmark above. The cost of validation grows with history even when handling a single accepted transfer.

## Living Velin

Use Rust 1.100.1, the committed lockfile and Godot 4.7.2. From the repository root on Linux run

```sh
cargo fmt --all -- --check
cargo clippy --locked --workspace --all-targets -- -D warnings
cargo test --locked --workspace
cargo build --locked -p godot-extension
export VELIN_MILLENNIUM_SAVE="$(mktemp -d)/velin.db"
bash tools/test-godot.sh smoke yard_smoke district_smoke workshop_smoke companion_smoke civic_smoke quay_smoke quarter_smoke inventory_smoke lending_smoke cooperative_smoke fixture_smoke foundry_smoke motion_smoke echo_smoke salt_house_smoke living_smoke
cargo test --locked -p sim-cli --test cli 1000_day_digest
cargo run --locked -p sim-cli -- replay --save "$VELIN_MILLENNIUM_SAVE"
unset VELIN_MILLENNIUM_SAVE
```

The historical v3 fixture uses seed 42, 100 people, the player bound at tick zero, condition, fixtures, spatial manifest and social v3. Day 1,000 has 4,368 events and canonical digest `5fe8a0fca08927a9af6a48a719e439976bbae94aa2a7ec22069be997d4873e03`. The unbound v1 and v2 fixtures above retain their reviewed digests. Both native CI jobs export a separate Godot save for an exact comparison with CLI construction, SQLite reload and strategic replay. Without the environment variable the CLI test exercises the Rust paths only.

Follow the [ordinary route](../README.md#living-velin). Save after claiming, return downstairs, then load using Tab. Expect the same actor upstairs at the landing, a reserved shift and unchanged custody. Return to the street and finish or cancel through the original workstations. The smoke also frees the entire main scene and compares the remounted actor view and bridge identity. District and quay tests explicitly end each independent fixture. Rust tests in `tests/living.rs` check overlapping floors, incomplete content, historical embedded definitions, rejected contacts, borrowed inventory, exertion, tampered presence and exact replay. Motion uses tolerances. To capture the route with a display, run `VELIN_CAPTURE=/tmp/velin- godot --path frontends/godot --fixed-fps 60 --script living_smoke.gd`.

### Transaction phase measurements

Run `cargo test --release --locked -p sim-core --lib transaction_profile -- --nocapture`. Debug tests use the smallest synthetic population plus Velin. The Linux x86-64 cloud sample below used AMD EPYC 9V74, Rust 1.100.1 release, seed 42, seven repetitions and medians in microseconds. The synthetic rows duplicate ordinary industrial residents as in population_cost. The last two rows exercise the actual campaign. A one-credit local transfer succeeds and a maximum-amount transfer fails. Each sample starts from equivalent state and verifies rollback. Event counts precede the transfer.

| People | Days | Events | Accept before | Accept after | Reject | Stage | Apply / deny | Validate | Journal | Social rebuild | JSON |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
|100|7|120|59|47|13|13|0.42 / 0.26|33|15|—|72|
|100|60|951|261|237|15|15|0.63 / 0.46|160|85|—|386|
|1,000|7|1,020|612|566|116|87|0.89 / 0.60|332|191|—|729|
|1,000|60|8,151|2,291|1,519|112|90|1.02 / 0.72|1,336|1,086|—|3,160|
|10,000|7|10,020|5,959|5,377|1,419|1,022|2.51 / 1.53|4,183|2,233|—|6,566|
|10,000|60|80,150|30,983|22,023|1,410|1,179|3.92 / 1.93|16,390|13,487|—|41,850|
|Velin 100|7|100|117|99|34|34|0.54 / 0.27|52|20|48|151|
|Velin 100|1,000|4,368|1,471|1,059|39|36|0.80 / 0.51|899|851|3,840|1,690|

Before is commit `6be68b4`. Other columns use `b17f6ba`. Stage moves journal buffers and clones the remaining world including scenario and projections. Apply includes local validation, event emission and incremental social updates. Rejection stops before commit verification. Journal times the history index, event and input checks and associated reconstructions within validation. Other validation includes entity, content, conservation, scheduling and site invariants. Social reconstruction and canonical JSON are measured independently outside ordinary submission. The medians overlap and exclude or include different allocation, cleanup and cache effects. Do not sum them or infer frame times.

For short event lists of up to eight IDs, checking earlier entries avoids allocating ordered sets while still rejecting every duplicate. Longer lists retain the ordered-set check. The largest sample remains history-bound. Next measure index reconstruction separately and test preallocating its vectors from known lengths while comparing every ID and retaining independent reconstruction. The current evidence does not justify replacing transactions or relaxing validation.

## Velin v7 atmosphere

Run the integrated block under [Population review](#population-review) below. It includes the saved incident, indoor audio ownership, relay and pump levels, the court ballot, Hall focus, both attempts from the same pending save and rollback after a rejected load. Headless audio tests check state and source lifetime. The separate Movie Maker walk exercises the active mixer and the busy door guard.

[Still and sound capture, inspection sizes and Windows review](M2.7G.md#reproduction) · [Timing definitions and results](M2.7G.md#timing)

On Linux with a display, run `python3 tools/review-atmosphere.py` from the repository root. The script builds the locked debug extension, imports with Godot 4.7.2 and creates a new temporary directory. Only the rendered incident supports `-- --timing-no-saves`. Omitting the flag keeps the four temporary saves enabled. The script exits on engine errors or inconsistent settings. Keep all recording separate.

## Population review

From the repository root with the pinned tools, Python 3 and Pillow installed, run

```sh
cargo fmt --all -- --check
cargo clippy --locked --workspace --all-targets -- -D warnings
cargo test --locked --workspace
cargo build --locked -p sim-cli -p godot-extension
python3 asset_sources/characters/population/audit.py
export VELIN_INCIDENT_DIR="$(mktemp -d)"
export VELIN_MILLENNIUM_SAVE="$VELIN_INCIDENT_DIR/velin-v7.db"
export VELIN_AFTERMATH_DIR="$VELIN_INCIDENT_DIR/aftermath"
mkdir -p "$VELIN_AFTERMATH_DIR"
export VELIN_V6_START_SAVE="$VELIN_INCIDENT_DIR/v6-start.db"
export VELIN_V6_MILLENNIUM_SAVE="$VELIN_INCIDENT_DIR/v6-native.db"
target/debug/sim-cli run --campaign velin-v6 --days 0 --save "$VELIN_V6_START_SAVE" > "$VELIN_INCIDENT_DIR/v6.json"
export VELIN_V5_START_SAVE="$VELIN_INCIDENT_DIR/v5-start.db"
export VELIN_V5_MILLENNIUM_SAVE="$VELIN_INCIDENT_DIR/v5-native.db"
cargo run --locked -p sim-cli -- run --campaign velin-v5 --days 0 --save "$VELIN_V5_START_SAVE" > "$VELIN_INCIDENT_DIR/v5.json"
export REVOLUTION_INHABITANTS_SMOKE_SAVE=/tmp/velin-morning.db
export REVOLUTION_RESIDENT_CASE_SAVE=/tmp/velin-borrowed.db
export REVOLUTION_RESIDENT_OFFICE_SAVE=/tmp/velin-handover.db
cargo test --locked -p sim-cli --test cli resident_
bash tools/test-godot.sh smoke yard_smoke district_smoke workshop_smoke companion_smoke civic_smoke quay_smoke quarter_smoke inventory_smoke lending_smoke cooperative_smoke fixture_smoke foundry_smoke motion_smoke echo_smoke salt_house_smoke living_smoke population_smoke architecture_smoke inhabitants_smoke continuity_smoke recovery_smoke incident_smoke incident_continuity_smoke consequences_smoke
python3 tools/verify-incident.py "$VELIN_INCIDENT_DIR"
python3 tools/verify-aftermath.py "$VELIN_AFTERMATH_DIR" --godot godot
cargo test --locked -p sim-cli --test cli velin_1000_day_digest
cargo run --locked -p sim-cli -- replay --save "$REVOLUTION_INHABITANTS_SMOKE_SAVE"
cargo run --locked -p sim-cli -- replay --save "$REVOLUTION_RESIDENT_CASE_SAVE.after.db"
```

With a display, run these separately. Use an empty directory for the output and keep the trailing slash.

```sh
mkdir -p /tmp/people
export PEOPLE=/tmp/people/
godot --audio-driver Dummy --path frontends/godot --resolution 1152x720 --script population_review.gd
VELIN_PLAZA_CAPTURE=/tmp/people/plaza.png godot --audio-driver Dummy --path frontends/godot --resolution 960x600 --disable-vsync --fixed-fps 60 --script civic_smoke.gd
CROWD=1 godot --audio-driver Dummy --path frontends/godot --resolution 960x600 --disable-vsync --fixed-fps 60 --script population_review.gd
godot --audio-driver Dummy --path frontends/godot --resolution 960x600 --disable-vsync --fixed-fps 30 --write-movie /tmp/people/walk.avi --script population_route.gd
ffmpeg -i /tmp/people/walk.avi -an -c:v libx264 -preset fast -crf 17 -movflags +faststart -pix_fmt yuv420p /tmp/people/walk.mp4
```

The [review](POPULATION.md) lists the measurements, camera conditions and limitations. Inspect the clinic approach, cuffs, leg contact, head turns and shadow edges. Try changing view while holding a case, crouching and turning against a wall. Headless checks cannot assess motion comfort.

## Connected buildings

Use the full suite in Population review above. The ordered v4 fixture at seed 42 advances 1,000 days to 4,368 events and digest `e827d6588bdae16794fda3fc07f84c9e8a23b601cfe64e9819c062d69105bf96`. The v5 and v6 CLI tests compare the native SQLite saves when `VELIN_V5_MILLENNIUM_SAVE` and `VELIN_MILLENNIUM_SAVE` are set. Run `cargo test --locked -p sim-cli --test cli 1000_day_digest` to include v1 through v6. Use a fresh export path.

`architecture_smoke.gd` sends movement and interaction input through the ordinary campaign. Headless checks include reloads, clinic bench damage, shortage and treatment after courier arrival, borrowed case storage, both residences, door state changes, ascent and third-person descent. Movie mode omits save/load, treatment, damage, borrowing and descent detours to record a continuous walk. `living_smoke.gd` separately replaces the whole main scene indoors. For rendered review on Linux with a display, run from the repository root after import

```sh
mkdir -p /tmp/velin-review
SHOTS=/tmp/velin-review/ MEASURE=1 godot --audio-driver Dummy --path frontends/godot --script architecture_review.gd
godot --fixed-fps 20 --write-movie /tmp/velin-review/walk.avi --path frontends/godot --script architecture_smoke.gd
ffmpeg -i /tmp/velin-review/walk.avi -c:v libx264 -preset fast -crf 25 -pix_fmt yuv420p -c:a aac -movflags +faststart /tmp/velin-review/walk.mp4
```

Check the [comparison and timings](BUILDINGS.md). For manual acceptance, approach each threshold obliquely in both cameras, return down the steps, try closing a door while standing in it, inspect foot clearance at the rise, open the journal mid-shift and load while carrying a case. Check comfort and prompt readability in motion. Automated movement tests do not establish human acceptance.

## Living physical inhabitants

Run [the full suite](#population-review) on a fresh checkout. The native jobs in [Foundation](../.github/workflows/core.yml) do this on Ubuntu and Windows. Two `resident_` CLI fixtures write SQLite inputs for the borrowed case and the clinic handover. The third checks the one-way export of private tasks to the developer inspector. Set both variables before running `continuity_smoke` to include those paths. Unset variables omit just the corresponding cross-frontend checks. For an isolated Linux run use a prepared debug extension and a fresh directory.

```sh
out=$(mktemp -d)
export REVOLUTION_RESIDENT_CASE_SAVE="$out/case.db"
export REVOLUTION_RESIDENT_OFFICE_SAVE="$out/office.db"
export REVOLUTION_INHABITANTS_SMOKE_SAVE="$out/route.db"
cargo test --locked -p sim-core --test inhabitants
cargo test --locked -p sim-cli --test cli resident_
bash tools/test-godot.sh inhabitants_smoke continuity_smoke recovery_smoke companion_smoke
cargo run --locked -p sim-cli -- replay --save "$out/route.db"
cargo run --locked -p sim-cli -- replay --save "$out/case.db.after.db"
godot --headless --path frontends/godot --fixed-fps 60 --script continuity_smoke.gd -- --inspect-residents
godot --headless --path frontends/godot --fixed-fps 60 --script inhabitants_benchmark.gd
REVOLUTION_INHABITANTS_SMOKE_SAVE="$out/slow-input.db" godot --headless --path frontends/godot --fixed-fps 8 --quit-after 3200 --script inhabitants_benchmark.gd 2>&1 | tee "$out/slow-input.log"
python3 docs/inhabitants/benchmarks/report-day.py "$out/slow-input.log"
cargo run --locked -p sim-cli -- replay --save "$out/slow-input.db"
RESIDENT_BREAK_SAVE="$out/rest.db" godot --headless --path frontends/godot --fixed-fps 60 --script "$PWD/docs/inhabitants/benchmarks/probes/interrupt.gd"
cargo run --locked -p sim-cli -- developer-report --save "$out/rest.db" --out "$out/rest.html"
cargo run --locked -p sim-cli -- replay --save "$out/rest.db"
```

* `inhabitants_smoke.gd` sets up the observer through two authorized crossings. From there it drives Mira with the gameplay inputs. Check actual capsule displacement, staircase descent, the sliding door, staff and companion arrivals, suspended work, identical progress on resumption, attendance and homecoming. The script never sets a resident position. The resulting save includes externally observed contact batches for independent CLI replay.
* `continuity_smoke.gd` replaces the main scene and reloads SQLite during travel, performance, interruption and abstract execution. It covers travel credit, repeated activation, real furniture, a moved rigid body, a fully blocked corridor, an occupied threshold, resupply, a personal case and an actual change of officer. With `--inspect-residents` it also checks read-only selection.
* `recovery_smoke.gd` injects an old observation while packing, then two consecutive stale projections and invalid physical checkpoints. Check a single rebuild, a visible pause without retries, manual retry, load while paused and identical settlement to a clean save. The Rust test `v5_rejects_reinterpreted_routines_and_keeps_its_own_contacts` rejects a one-centimetre change to breakfast and an unsupported edition.
* `companion_smoke.gd` checks the existing outdoor orders and joint crossings. Close the sliding door behind Mira and check that Neri reopens it. An occupied threshold must prevent the panel from closing on either person.
* `inhabitants_benchmark.gd` continues the observed journey through day settlement. Verify the remaining rest progress or exactly one completed rest. It reports frame intervals and the slowest frame per space only with a rendering display. Headless measurements cover simulation and navigation. See the [extension privacy check](inhabitants/benchmarks#extension-privacy) for an ordinary day with the release build.
* Both native jobs also run the route with an eight Hz presentation step. This groups seven or eight physics ticks between draws. Each invitation or crossing uses one gameplay keypress, then checks the acknowledged order or destination. The slow-input check ends after settlement. Its timeout guard and missing-sample checks catch stalled routes. Keep this regression separate from the 20 Hz rendered measurements.
* The [v4 restore probe](inhabitants/benchmarks#optional-diagnostics) checks the v7 roster and quay, loads the optional V5 street fixture in CI, opens the developer inspector, checks that the journal remains accessible, then loads a real reservation from main. The old campaign must clear the overlay and physical roster, retain the workshop claim and settle one 60-second day. Both native CI jobs replay the resulting save.
* `inhabitants_observe.gd` places Mira on a chosen floor and leaves her there. It checks each day’s batch count, failed activities and rejected batches. Reproduce the seven-day checks independently on each floor.
* Open `rest.html` in a browser. Select **Activities** and filter for **Fatigue**. Oren should be resting in the Works with packing suspended at 8 completed intervals. Open his timeline to see the last outcome and the reserved seat. Original campaigns without a resident clock keep their earlier inspector tabs.

```sh
for floor in clinic.street clinic.intake workshop.office court.1 court.2
do
    WATCH_SPACE="$floor" WATCH_DAYS=7 WATCH_SAVE="$out/$floor.db" godot --headless --path frontends/godot --fixed-fps 20 --script inhabitants_observe.gd
    cargo run --locked -p sim-cli -- replay --save "$out/$floor.db"
done
```

Seed 42, bound Mira, 100 people, no external movement, 1,000 days in v5 produce 14,938 events and digest `d6797d9a6d4b4727897e069970384d31373578150ee4b107b6e493124505c7b3`. This fixture compares canonical campaign construction, SQLite reload and independent replay. The accepted stream for a physical run can differ across frame rates. Each run must reproduce its own recorded history. See [measurements, controls and Windows commands](INHABITANTS.md#windows-measurements).

## Integrated Salt House

See [M2.7E](M2.7E.md) for the route, benchmark method and exact commands. Both native CI jobs run the full Population review workflow, the 8 Hz working day and the archived v4 probe. The new tests use the same main scene as ordinary play.

* `incident_smoke.gd` reads the notice, walks to the slip, accepts the issue, uses both cameras, handles a loose case, breaks the seal, calls Mara through and returns to a paid job. Native checkpoints include a full scene replacement. With the optional V5 paths above, the test also replaces the active shift with a V5 save, checks that the cast and incident presentation unload, advances 1,000 days in V5 and restores the current campaign.
* `incident_continuity_smoke.gd` tests Neri’s orders, the amber warning, dodge, journal pause, active reload, a day away, reentry, overrun and departure. `tools/verify-incident.py` requires all nine SQLite exports, runs the CLI replayer on each and checks Mira’s history, Mara’s participation, Ivo’s restricted view, fixture visibility and equipment custody.
* `cargo test --locked -p sim-core --test velin_incident` covers the authority boundary, including edited content, out-of-space interaction, repeated or invalid actions, byte-identical rejection, both endings, treatment and economic continuity. The ignored-incident control uses the same initial conditions with no shift inputs.

## Civic consequences

[Linux and Windows commands](aftermath/VERIFY.md) · [Outcomes and costs](M2.7F.md)

* `cargo test --locked -p sim-core --test consequences` compares the same seven days with an ignored, unfinished, successful or failed shift. It checks actor equality before public disclosure, office interruption and return, asymmetric memories, political evidence, rejected edits, interrupted execution and replay. Seed 64 also exercises a changed autonomous decision.
* `cargo test --locked -p sim-cli --test cli district_reviews` advances the strategic cases from SQLite and verifies independent continuations.
* `consequences_smoke.gd` extends the ordinary rescue route. It returns to work, waits on the campaign clock, walks back to the Hall, reads the board with F, submits the optional statement and repeats the pending-to-published transition silently after reload. It then talks to Neri. With the optional V6 fixture it also restores the previous game and clears the reader. Keep `VELIN_AFTERMATH_DIR` separate from `VELIN_INCIDENT_DIR` so exports never overlap.
* `tools/verify-aftermath.py` replays each new checkpoint, checks a bystander’s projection and follows the exact causal chain and memory links in the developer report. It also checks that a temporary copy with altered testimony and a fresh checksum cannot be replayed or overwritten. With `--godot`, the [live rollback probe](aftermath/rollback.gd) keeps the original actor projection after a failed load and advances the pending case to exactly one publication.
* The native millennium paths above compare V5, V6 and V7 with their respective Rust and CLI fixtures. The reviewed V6 digest remains `e1b42efef45dc4cd778b71e624b4845631da9ed9216a5a874e45552fc80ea3cf`. Bound Mira, seed 42, 1,000 days without a shift, V7 produces `7fb75fa488b9c32b6338d7dcb24ecb0c6bfb58f2eb5dff2224b580b78d3eab1b`.

## Integrated Velin v7 acceptance

Run the [Population review](#population-review) block first. Preserve all 25 suites and the native exports. The Linux native job in [core.yml](../.github/workflows/core.yml) adds the 8 Hz replay, other district exports and v4 restoration. With the same toolchain, run these additional checks from the root.

```bash
python3 docs/acceptance/runner-failure.py
godot --headless --path frontends/godot --fixed-fps 60 --script "$PWD/docs/acceptance/campaign.gd"
godot --headless --path frontends/godot --fixed-fps 60 --script "$PWD/docs/atmosphere/checkpoint_probe.gd"
```

Require exit zero, no ERROR or SCRIPT ERROR, Civic aftermath passed, ten checkpoints including reserved and both publication paths, and zero then four writes. The longer route uses disposable saves. Run in a new shell without optional legacy or capture variables. Use the [matrix](M2.7H.md#acceptance-matrix) to distinguish continuous input from fixture setup.

With a display, run each command alone. The first is a real-clock walk. The second runs the measured 60 Hz incident, 20 Hz day and three 20 Hz walks, each in a new process. Verify the actual resolution and adapter. The output folder and ZIP include raw logs and a summary. For comparison with M2.7G, use its unmodified two-route runner and the same external transitions.gd at fixed 20 Hz three times. Keep all capture variables unset.

```bash
godot --path frontends/godot --rendering-method gl_compatibility --resolution 640x400 --disable-vsync --audio-driver Dummy --script "$PWD/docs/acceptance/transitions.gd"
python3 tools/review-atmosphere.py --resolution 640x400 --integrated
```

[Windows review and normal-audio checklist](M2.7H.md#owner-review) · [Separate capture commands](M2.7G.md#reproduction)

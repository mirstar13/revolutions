# Living physical inhabitants · M2.7D

> [Seamless Velin v8](M2.8A.md) keeps the four scheduled workers on the same three-second observation clock. They now follow district paths across apertures on foot, including while Mira is elsewhere. The [watch test](../frontends/godot/district_watch.gd) checks identity, displacement, representation and attendance over a full week.
>
> This page records the reviewed v5 baseline. [Velin v6](M2.7E.md) retains this cadence and adds the optional Salt House incident. The owner checks below remain open.

[Continuous morning](inhabitants/morning.mp4) · [Windows setup](../README.md#windows-launch) · [Comparison](#rendering-comparison) · [Windows measurements](#windows-measurements) · [Tests](TESTING.md#living-physical-inhabitants) · [Raw results](inhabitants/benchmarks)

Work started on [736839f](https://github.com/mirstar13/revolutions/commit/736839fcca21fed5142acdcc9a40de38c1b461d9) on `main`. The review branch is `living-velin-inhabitants`. Start a new campaign for v5. Saves from versions 1–4 keep their own rules. Development snapshots made before the v5 locker and activity-location bindings need their original branch revision. See the [archived inputs](inhabitants/benchmarks) for details.

## Technical acceptance

**Technically complete and ready for owner acceptance.** Finalization started at [1d71932](https://github.com/mirstar13/revolutions/commit/1d71932a08a07cce0daf3877916a0455db67c4fe). [402deb6](https://github.com/mirstar13/revolutions/commit/402deb661eaf405246eb214804742c04b91fbc31) freezes the v5 routine edition. The final implementation is [c88c7c1](https://github.com/mirstar13/revolutions/commit/c88c7c14707306e8b194b2d7a025876d464c4d97), including the journal recovery path. The [delivery commit](https://github.com/mirstar13/revolutions/commits/living-velin-inhabitants/docs/INHABITANTS.md) on `living-velin-inhabitants` updates documentation only.

* **Implementation.** Four regular residents and the accompanying Neri share the campaign clock. The cohort, institutions, navigation, wardrobe, geometry batching and rendering budgets are unchanged by finalization.
* **Automated checks.** Formatting, Clippy with warnings denied and all 123 Rust tests passed. The v1–v5 1,000-day digest assertions are unchanged. Linux passed 22 Godot suites, the 8 Hz working day, the separate v4 restore and ten CLI replays. The working-day, 8 Hz, 1,000-day, v4 resave and locker databases matched the previous Linux run byte for byte. The [clock test](../frontends/godot/recovery_smoke.gd) compared the recovered ledger and actor snapshot after settlement with a clean continuation. [Foundation on the implementation commit](https://github.com/mirstar13/revolutions/actions/runs/49815457177) passed core, Ubuntu native and Windows native checks.
* **Rendered evidence.** The film was committed at `7a57eeb`. The paired comparisons use `736839f` and `9a67e57`, the shared-prop runs use `bcec69c` and the live-clock check uses `0356e54`. The earlier long-run results use `cc4bc5f`. The final fixes retain the same accepted contacts and ordinary movement. Recovery runs only after a rejected batch. Those runs remain evidence of the original route, submissions and workload on their recorded revisions. They do not measure recovery costs or performance on this final commit.
* **Human acceptance remains open.** Use the [free-play opening](#windows-measurements). Follow Oren through the door and stairs, visit the clinic with Neri, return for packing and the seated break, then save and load during the shift. Check camera comfort, contact alignment, readable work and resumption.
* **Owner hardware verification remains open.** Run the [PowerShell comparison](#compare-rendering-and-activity-costs) on the RTX 4050 Laptop GPU. Preserve the revision, driver, renderer and run logs.

## Follow one working day

Start in the Service Yard as **Mira Venn** or use the upstairs opening below. On the upper floor of Workers’ Court, look for Oren in saffron work clothes. He walks through his bedroom door, sits at the kitchen table, then goes downstairs and across the district to Velin Works. At the packing bench he sets down a carton, takes a seated break and comes back to finish it. You can follow, leave and return, or let him go about his day on his own.

* Use **WASD** and the mouse to move and look. **V** switches perspective. **E** operates an ordinary sliding door. Use **X** on a marked landing or at a building entrance.
* Invite Neri Vale with **E** on the street beside Canal Clinic. Let her catch up before pressing **X**. If the party cannot cross, neither moves. **C** on the street changes her wait or follow order.
* Enter the clinic to see Sela at reception and Ada waiting during the opening shortage. Deliver the clinic parcel through the existing mission or wait for freight. With supplies available, Ada opens the treatment room and works there.
* **Tab** opens the journal for saves, loads and strategic time. Waiting a day resolves the remaining activity intervals. Ordinary local play advances one day in four minutes of unpaused game time.
* In a debug build launched with `-- --inspect-residents`, **F1** toggles the read-only inspector. Opening the journal or loading a legacy game closes the overlay. **F2** cycles the current roster, including off-screen people. It shows the last accepted position in centimetres, building and floor, condition, selection reason, reserved destination, next connection, progress, suspension and outcome. Local navigation status, retries, tier counts, crossings, completions, failures, solve cost and transaction cost help distinguish a blocked route from an unavailable service.

### What the recording does

The guided script loads the campaign scene, uses two authorized setup crossings to put Mira on the upper floor, then supplies gameplay input to Mira. The review camera changes angle while the same clock runs continuously. Activity captions follow observed work. No script assigns Oren a transform, orders residents to begin work or forces a successful outcome. The clinic visit leaves Oren walking outside without a mounted body. Crossing back to the street restores him along his route. The next floor change follows his actual crossing into the Works.

The normal launch starts in the yard. The [free-play opening](inhabitants/free-play.jpg) starts Mira beside the upstairs table facing the bedroom door. After breakfast, follow Oren to the landing behind you. Movement, camera and interaction are under player control. Both modes run the residents independently.

The [recording](inhabitants/morning.mp4) lasts **3 minutes 44 seconds**. It contains all 4,486 frames in order at 20 fps. The MP4 uses the original ambience with a uniform 24 dB increase because Movie Maker's audio peaked at −47 dB. The [capture](inhabitants/benchmarks/movie.log) predates the final handoff checks, shared prop meshes and input timing adjustment. The [20 Hz repeat](inhabitants/benchmarks/twenty.log) with the revised input timing followed the same stages. The following stills are from the recording.

| Workers’ Court | Canal Clinic | Velin Works |
|---|---|---|
| [![Oren at the open door](inhabitants/door.jpg)](inhabitants/door.jpg) 00:03 · Bedroom door | [![Neri crosses with Mira](inhabitants/reception.jpg)](inhabitants/reception.jpg) 00:46 · Mira and Neri at reception | [![Oren approaching Velin Works](inhabitants/approach.jpg)](inhabitants/approach.jpg) 01:00 · Approaching work |
| [![Oren at the kitchen table](inhabitants/breakfast.jpg)](inhabitants/breakfast.jpg) 00:08 · Kitchen table | [![Ada in the waiting area](inhabitants/waiting.jpg)](inhabitants/waiting.jpg) 00:49 · Ada awaiting supplies | [![Lev at the shift desk](inhabitants/desk.jpg)](inhabitants/desk.jpg) 01:14 · Staff side of the desk |
| [![Leaving the upper floor](inhabitants/stairs.jpg)](inhabitants/stairs.jpg) 00:21 · Downstairs | [![Oren walking home past the clinic](inhabitants/homeward.jpg)](inhabitants/homeward.jpg) 02:33 · Walking home | [![Oren lifting a carton](inhabitants/packing.jpg)](inhabitants/packing.jpg) 01:29 · Packing |

| 01:47 · Interrupted | 02:00 · Resumed | 03:42 · Home |
|---|---|---|
| ![Resting next to the press](inhabitants/rest.jpg) | ![Finishing the same carton](inhabitants/resumed.jpg) | ![Rest at home](inhabitants/bed.jpg) |

These [work](inhabitants/inspector-work.jpg) and [rest](inhabitants/inspector-rest.jpg) inspection views come from a separate session with Mira already inside the Works. The rest view shows fatigue 72 and the suspended job at 8 completed intervals.

### Inspect the recorded shift

The [saved-game inspector](inhabitants/activities.jpg) adds **Activities** to the existing developer report and observer. Select Oren to see his [timeline](inhabitants/worker-profile.jpg) and compare his last physical checkpoint with his strategic location. Search for **Fatigue** to isolate the interruption. The report shows a reservation even when no scene is loaded. It leaves local rendering tier and current path status to the live overlay.

* The [break save](inhabitants/benchmarks/break.db.gz) was made on the physical route at interval 33. Oren has taken the break seat. His suspended job retains eight intervals of packing. Sela is working at reception. Ada is waiting for supplies. Lev has already left the desk.
* The [homecoming save](inhabitants/benchmarks/physical.db.gz) records the return to bed at interval 74. Continuing that file by one day through the CLI resolves the six remaining intervals abstractly and settles the shift. Workshop stock rises from 12 to 16. The developer inventory view is unchanged.
* Oren’s [private history](inhabitants/benchmarks/worker.json) contains breakfast, suspended packing, completed rest, resumed packing and one packing completion. The single four-unit production event also lists Lev and the other crew members. [Mira’s view of the same history](inhabitants/benchmarks/mira.json) exposes just that public production event. The [continuation replay](inhabitants/benchmarks/observed-replay.log) reached day 1 and 28 events.

## Who does what

| Persistent person | Authoritative responsibility | Local execution |
|---|---|---|
| 2 · Oren Hale | Quarter resident, employed at Velin Works | Breakfast, locker if carrying an eligible case, stairs, packing, fatigue break, return to bed and courtyard days |
| 3 · Sela Thorn | Opening clinic officer | Travel to reception and handle intake records. A replacement revokes her post. |
| 5 · Ada Kest | Clinic employee | Wait during shortages, operate the treatment door and handle the treatment file after restocking |
| 6 · Lev Orra | Works employee | Walk to the staff side of the shift desk, check paperwork and leave after duty |
| 7 · Neri Vale | Clinic volunteer and existing companion | Follow the controlled character and cross supported connections together. An officer assignment can call her to reception when she is available. |
| Other eligible successors | Current clinic officer from the institution record | Join the cohort at appointment. The handover check uses Rin Daro, person 9. |

Mira remains person 1. The civic steward projection still follows the separate civic office. The clinic desk follows the clinic officer. Lev’s employee shift does not appoint him workshop officer. The campaign still has 100 people.

## Execution and persistence

[Plan](../scenarios/velin_v5_routines.toml) · [Rust clock](../crates/sim-core/src/routines.rs) · [Spatial authority](../crates/sim-core/src/spatial.rs) · [Local execution](../frontends/godot/residents) · [Bridge](../adapters/godot-extension/src/lib.rs)

1. Rust checks the scheduled day, employment, actual office, condition, availability, custody and previous attendance. It revokes invalid reservations first. Recovery takes priority, followed by eligible storage, an early meal, an unfinished shift or available duty, and home or public time. Stable roster order breaks ties. The selected reason remains inspectable.
2. The task identifies the intended activity and owns a single named contact. Only one active task can reserve a place. A suspended task keeps its progress and releases its contact. A resident may be travelling, performing, interrupted, retrying after failure, or finished and off duty. Progress counts intervals at the station after arrival.
3. Rust searches the bidirectional connection graph in manifest order. A goal contains the final site and the current leg. A floor identity disambiguates overlapping X/Z bounds. The player, companion and autonomous legs use the same directed connection and reach checks. The companion must be actively following, in the same space and within reach of both Mira and the connection. The frontend also checks height. Neri can reopen a door closed behind Mira. A sliding panel waits for the opening to clear before closing.
4. Godot builds one `AStarGrid2D` for the mounted space from static collision footprints, at 25 cm outdoors or 12.5 cm indoors. It uses clearance, wall costs, no diagonal corner cutting, nearby people and transient obstruction cells. One search may start per physics tick. Capsules move using `move_and_slide`, with gravity, floor snapping, the existing sloped stair support and sliding door motion. The visible stair treads stay in place.
5. The frontend submits one batch per three-second interval. Rust requires the current day, next interval, mounted space, expected people, matching tasks and plausible centimetre checkpoints. Work and portal contacts require their own tighter reach. A missing, extra, remote, stale or invalid observation rejects the staged batch atomically. A rejected batch follows the [recovery path](#clock-recovery). A local obstruction gets two delayed retries. Rust can postpone and retry a failed assignment, relinquish the claim, or send a displaced staff member to a public area. A blocked passage cannot generate a stream of per-frame commands.
6. In the opening shift, sustained packing reaches the shared winded threshold after 8 of 16 work intervals. Rest frees the station for four intervals. Oren reclaims it with the original 8 intervals recorded. Treatment can also suspend on loss of stock and resume after delivery. A job that ceases to be authorized or reaches closing time loses the reservation.
7. At settlement Rust restricts ordinary employee participation by completed attendance. The existing production and service phases still credit stock and consume supplies once. The posted shift that pays Mira keeps its own claim, pack, cancel and wage rules. Cartons and files used for gestures do not create stock. A real case can be put in Oren’s locker through the standard custody transaction only if he is already holding it, authorized and has room. The optional borrowed-case fixture supplies that starting condition. Ownership remains with the lending organization.

### Clock recovery

After a rejection, Godot checks the actor-filtered Rust snapshot. A stale day, interval, floor, roster or task allows one automatic rebuild. The client discards the old bodies, paths and contacts, restores the accepted clock and gives residents a full interval to move. Only an accepted batch reopens the automatic retry budget during play.

If the view already matches, the actor changes, the snapshot is unavailable or the next attempt fails, the journal opens with **District time paused**. Observation stops and time controls stay hidden. **Retry resident movement** reads the latest accepted state and rebuilds the floor’s residents. **Load** restores a saved campaign. Neither route resubmits old observations or skips unfinished work. A persistent failure requires another explicit choice. Up to three seconds of local motion can repeat. The Rust ledger retains reservations, progress and completed transactions.

### Representation budget

| Tier | Scope | State at a boundary |
|---|---|---|
| A · local physics | Four permanent candidates, any temporary clinic appointments and a following Neri. At most seven roster bodies plus one follower. | Rebuild a body on the mounted floor with its original ID, deterministic fitting, physical condition, held case, work progress and next goal. Mira is counted separately. |
| B · lightweight | Up to 16 street walkers, a separately presented steward where necessary, and Neri at her post or waiting | Existing daily projection, simple movement and distance LOD. Label and detail checks run at reduced frequency. Street processing is disabled indoors. Oren can return to his conversational courtyard projection on a scheduled day off. |
| C · abstract | All other people, including off-floor members of the active cohort | The same World retains jobs, condition, tasks, reservations, possessions and history. The rest of the population stays on the existing strategic schedules. |

On the mounted floor each active task needs an observation. Elsewhere the same interval resolver credits 390 cm of travel per interval toward the next contact. The last safe checkpoint and accrued distance persist. Reactivation spends that distance along a clear local route before the rig is shown. Off-screen travel is a distance estimate and can finish sooner than a physical detour. Crossing changes logical space and anchors the next leg. Moving within a room does not create another strategic crossing.

A save or scene replacement resumes from the last committed interval. Up to three seconds of uncommitted animation and movement may be repeated. Camera, door animation, local retries and exact limb pose are transient. Strategic skips finish only the unobserved intervals. Closing time is interval 58. A late rest continues through midnight while completed duties settle once. Saved external batches regenerate the same accepted commands and outcomes in the CLI. This contract does not require identical physics on different machines.

The private inspector and benchmark timings require a debug extension. Its transaction sample buffer retains at most 160 measurements outside the save. Ordinary views disclose local presentation needs, with no off-floor task ledger. A private activity event records the intended task and its last committed position. History uses the actual building or public contact. Breakfast is indexed under Workers’ Court and packing under the workshop, even though Oren's employment remains at the foundry. The baseline personal, institutional and strategic civic rules still apply outside these activities.

## Rendering comparison

[Owner hardware](inhabitants/benchmarks/owner.md) · [Raw runs, probes and units](inhabitants/benchmarks) · [Reproduction](#windows-measurements)

The owner measured Godot 4.7.2 Compatibility on a Ryzen 7 7735HS and RTX 4050 Laptop GPU. These figures come from the brief. The original ZIP was unavailable and the tested revision was unrecorded. The two cloud runs use the same Godot version and renderer on **Mesa llvmpipe**, a software device. They compare `736839f` with `9a67e57` on that machine. Any difference between the owner and cloud columns includes a change of hardware. Only paired cloud runs can isolate a branch difference here.

Each time cell is **median / P95 in ms**. The first draw count in each pair is from main. The ranges cover both runs. The architecture cameras at 1280×800 include the game scene, with occupants determined by elapsed game time. The studio rows at 960×600 have animated figures and no activity logic.

| Workload | Owner | Main 1 | Main 2 | M2.7D 1 | M2.7D 2 | Draw calls, main → M2.7D |
|---|---:|---:|---:|---:|---:|---:|
| Exterior | 16.38 / 21.29 | 110.49 / 149.13 | 105.90 / 136.12 | 119.61 / 140.76 | 107.91 / 139.14 | 1,000–1,006 → 653–659 |
| Workshop | 10.82 / 13.56 | 33.18 / 42.29 | 34.36 / 48.58 | 52.83 / 62.69 | 43.26 / 50.96 | 114 → 134 |
| Clinic | 11.36 / 15.63 | 39.61 / 52.89 | 33.31 / 40.56 | 58.86 / 135.89 | 47.49 / 74.95 | 104 → 146 |
| Residence | 10.84 / 16.73 | 37.35 / 44.63 | 38.92 / 48.92 | 52.19 / 61.76 | 42.76 / 68.47 | 110 → 115–120 |
| 25 distance | 19.47 / — | 61.60 / 66.84 | 55.48 / 64.16 | 61.82 / 83.63 | 58.16 / 74.68 | 307 → 118 |
| 50 distance | 30.17 / — | 92.03 / 130.52 | 90.51 / 123.83 | 88.21 / 112.64 | 94.23 / 114.32 | 613 → 237 |
| 50 near | 38.62 / — | 255.19 / 368.30 | 271.60 / 349.38 | 257.98 / 416.61 | 283.37 / 310.65 | 613 → 237 |
| 50 legacy | — | 26.51 / 30.07 | 29.92 / 63.23 | 28.17 / 34.55 | 30.07 / 41.77 | 567 → 567 |

### Later runs

The [next studio run](inhabitants/benchmarks/final-population_review.log) on `cc4bc5f` confirmed 118 calls for 25 figures and 237 for 50. It measured 61.02 / 111.71 ms for 25 at distance, 84.16 / 118.86 ms for 50 at distance and 261.98 / 320.92 ms with 50 at high detail. The [Foundry repeat](inhabitants/benchmarks/final-render_benchmark.log) still submitted 2,169 calls with 64 extra animated rigs and took 61.35 / 77.22 ms. Those workloads have no working staff or handheld files.

The occupied-room comparison below motivated one more change to the shared work props. These [before](inhabitants/benchmarks/final-architecture_review.log) and [after](inhabitants/benchmarks/props-architecture_review.log) readings use the original architecture script. The camera reaches rooms at different times in the duty cycle, so they show the range in ordinary play. Use the fixed clinic probe to isolate the effect of the props.

| Scene | `cc4bc5f` ms | Draws | `bcec69c` ms | Draws |
|---|---:|---:|---:|---:|
| Exterior | 101.22 / 110.58 | 671 | 107.30 / 141.72 | 659 |
| Workshop | 40.49 / 43.69 | 124 | 47.72 / 58.63 | 126 |
| Clinic | 38.70 / 45.70 | 120 | 48.02 / 53.42 | 137 |
| Residence | 34.92 / 43.05 | 110 | 49.02 / 64.74 | 118 |

### What changed

* **Character submissions.** The owner saw about 613 draws at both 50-person detail settings despite 69.5% fewer primitives and 21.9% lower frame time with distance LOD. In the [pilot](inhabitants/benchmarks/pilot) and paired workloads, compatible parts using the same skin, vertex layout and cloth material can share a skinned mesh. The wardrobe concatenates indexed streams, keeps morphs separate and preserves player part visibility. A 128-entry cache reuses fittings across dyes. Materials are shared. The 50-figure count fell 61.3% to 237 draws at both levels. The original 1,064,716 near and 324,791 distance primitives survived. All nine [gallery comparisons](inhabitants/benchmarks/gallery-rmse-repeat.log) had normalized channel RMS error below 0.0022. The original Foundry extra-64 preset still drew 2,169 calls, with [71.57 / 117.44 ms](inhabitants/benchmarks/render_benchmark.log) and [60.75 / 77.03 ms](inhabitants/benchmarks/render_benchmark-repeat.log) here.
* **Exterior.** Hiding individual groups at a common 24 m shadow distance isolated 214 draws for street walkers and 177 for the quarter on [main](inhabitants/benchmarks/base-shadow.log). The [branch](inhabitants/benchmarks/branch-shadow.log) used 86 and 101 respectively. The quarter batches static geometry separately from responsive signs. In that fixed view the branch drew 769 calls with shadows at 28 m, 665 at 22 m and 492 without shadows. The campaign uses 22 m. Comparisons at 18 m and 14 m saved fewer further calls and shortened visible shadows. Interiors hide the exterior and stop street movement. Detail and label checks run at reduced frequency. The 50-person distance animation samples were 0.365 and 0.408 ms here, compared with about 0.665 ms on the owner's machine. The existing shared animation system remains in use.
* **Interiors.** Both cloud runs were slower indoors. The original workshop had 9,404 submitted primitives. With an active worker and furnishings it reached 70,352. The clinic rose from 13,206 to 87,225–128,178 and the residence from 18,688 to 51,280–75,004. The timed cameras can now see characters, props and shadow passes during the sample. This is a material software rendering cost. The next comparison isolates drawing staff within the same branch.

### Cost of drawing active staff

The [clinic probe](inhabitants/benchmarks/staff.log) pauses the campaign after both staff reach their positions. The local animation and physics calls continue. A single hidden-staff sample took an anomalous 70.03 ms. In a separate [balanced comparison](inhabitants/benchmarks/staff-paired.log), the four visible runs measured 45.76, 45.52, 44.60 and 44.25 ms median. The four hidden runs took 30.17, 30.51, 29.88 and 29.85 ms. Hiding both bodies cut 42 calls and 114,972 primitives. That roughly 15 ms difference is consistent with the increase in the architecture workload here. This probe has a different camera and cannot explain every frame-time spike.

Disabling character shadows alone reduced 146 draws to 126, with 41.90–42.51 ms medians against 45.05–47.11 ms with shadows. A separate middle-detail shadow mesh still drew 133 calls, with 43.93–45.04 ms medians. A lower-detail version measured 42.91 and 54.58 ms. Both proxies require an extra mesh and a different silhouette. The game retains the ordinary character shadows. More owner-side data is needed before changing them.

With the same two staff, hiding only Sela’s intake file [eliminated 12 draws](inhabitants/benchmarks/props-before.log). The file and carton now share a material and each uses one cached mesh. They keep separate transforms and hand targets. This [brought the occupied clinic view to 137 draws](inhabitants/benchmarks/props-after.log), three more than hiding the file. The broader combined bounds added 36 submitted primitives. The [rendered JPEGs matched byte for byte](inhabitants/benchmarks/props-view.log). The four visible medians spanned 45.16–48.62 ms before and 46.17–49.97 ms afterward. This reduces submissions without demonstrating a frame-time improvement.

The cloud runs show a repeatable submission reduction and variable frame times. They cannot establish a single limiting factor on the RTX 4050. The proposed owner checks remain **12.5 ms median and 16.67 ms P95 outside**, roughly 600–700 draws at the original exterior view, about 12 ms inside and medians of 16.67 and 25 ms for the 25- and 50-figure distance tests. Only the exterior draw count fell within that range here. There is no new hardware timing result.

## One day of physical gameplay

[Benchmark script](../frontends/godot/inhabitants_benchmark.gd) · [Run 3](inhabitants/benchmarks/day-3.log) · [Run 4](inhabitants/benchmarks/day-4.log) · [Headless check](inhabitants/benchmarks/headless.log) · [Report script](inhabitants/benchmarks/report-day.py)

The full-day test follows the recording's route, switches back to Mira’s camera and continues through settlement. The two runs here use `bcec69c` with shared props. Each 1280×800 run covers 240 game seconds. At `--fixed-fps 20` the game advances three physics ticks per draw, with 4,800 measured frame intervals and no discarded transitions. Times measure wall-clock intervals on the software renderer. The separate headless check uses 14,400 ticks with a 60 Hz simulation step. It has no rendering result.

Each run accepted **92 inputs**. These include the initial control binding, 11 player actions including the upstairs setup, and 80 resident batches. That is one resident transaction every three game seconds across the entire population. There were **zero rejected commands** and **zero failed activities**. The cohort crossed 12 links, including seven contacts confirmed by physical bodies. These confirmations share the interval batches. The 20 local path requests created no extra commands. Of the 28 journal events, 11 described activities, with eight completions, two interruptions and one resumption. Oren finished his packing assignment once. Ada's wait ended when the clinic shift closed. The separate day settlement owns production and service.

### Frame and representation counts

The following rows use median / P95. Draw counts cover the moving review camera. The exterior architecture workload above uses a fixed view. Tier counts exclude Mira. A includes the local roster and Neri while following. B includes the street residents, stand-alone steward and Neri at her post. C includes all other people. Each frame totals 99. Column percentiles describe separate distributions.

| Mounted space | Run 3 ms | Run 4 ms | Draws | Autonomous | Physical A | Light B | Abstract C |
|---|---:|---:|---:|---:|---:|---:|---:|
| Whole journey | 52.11 / 123.94 | 48.22 / 110.02 | — | — | — | — | — |
| Court upstairs | 46.93 / 64.06 | 44.40 / 56.46 | 156 / 294 | 1 / 1 | 2 / 2 | 0 / 0 | 97 / 98 |
| Court downstairs | 46.15 / 58.36 | 44.63 / 57.05 | 140 / 213 | 1 / 1 | 1 / 2 | 0 / 0 | 98 / 99 |
| Exterior | 92.85 / 155.38 | 88.68 / 121.45 | 436 / 620 | 3 / 4 | 4 / 5 | 17 / 18 | 78 / 80 |
| Clinic | 54.89 / 76.63 | 55.74 / 65.26 | 169 / 178 | 2 / 2 | 3 / 3 | 0 / 0 | 96 / 96 |
| Workshop | 43.23 / 66.76 | 41.49 / 59.45 | 98 / 199 | 1 / 2 | 2 / 3 | 0 / 0 | 97 / 97 |

Draws and representation percentiles matched across these two runs. The largest active group was four autonomous residents and one follower. The separate `following` distribution in the raw logs shows when Neri joined. The autonomous column is a subset of A.

### Local processing

Processing times are median / P95 **in microseconds**. Each run used the debug Rust extension. The local execution figure includes physics updates and any planning in the same frame. Searches are reported over frames with at least one solve. There were nine grid builds in each run. Bridge time includes the Rust operation and conversion of the observations and returned view. The separately timed core commands are for the same calls. The one settlement per run is a single sample. These times overlap.

| Operation | Run 3 | Run 4 | Headless |
|---|---:|---:|---:|
| Local execution per frame | 115 / 324 | 111 / 306 | 30 / 82 |
| Searches per frame with navigation | 298.5 / 1,945 | 299 / 2,029 | 162.5 / 1,214 |
| Grid build | 450 / 2,742 | 834 / 3,235 | 390 / 3,028 |
| Update or rebuild bodies | 39 / 3,892 | 37 / 3,664 | 21 / 1,567 |
| Batch with bridge | 2,492.5 / 3,985 | 2,300 / 4,060 | 1,157.5 / 3,850 |
| Rust resident command | 1,904.5 / 3,133 | 1,716.5 / 3,149 | 856.5 / 2,659 |
| Rust player command | 1,512 / 2,790 | 1,672 / 2,238 | 832 / 1,099 |
| Rust settlement | 2,806 | 2,849 | 1,665 |

The two rendered runs spent 0.776 and 0.729 seconds on local resident execution across a day. Across 18 frames with searches, total path time was 7.80 and 7.83 ms. With so few searches the reported P95 is the slowest sample. The slowest draws were both outdoors. Run 3 took 353.57 ms on frame 1,165 approaching the Works. There was no path search, remount or resident batch. Run 4 took 359.85 ms on frame 2,896 returning to the street. That frame included a 3.24 ms grid build, a 2.03 ms search and 10.21 ms total local execution. Neither outlier can be attributed to pathfinding alone.

An earlier pair on `8470b28` recorded [49.57 / 114.96 ms](inhabitants/benchmarks/day-1.log) and [49.45 / 118.84 ms](inhabitants/benchmarks/day-2.log) for the full journey. Those logs show the same activity counts, with individual frames up to 925.86 and 394.43 ms. They predate the per-floor peak records. The cause of the longest individual software-renderer stalls remains unconfirmed.

### Ordinary clock check

The [first variable-rate run](inhabitants/benchmarks/pilot/variable-early.log) exposed a timing issue in the guide. It checked the invitation before Godot delivered the buffered keypress, even though [Neri’s history](inhabitants/benchmarks/pilot/follower.json) recorded the invitation and six joint crossings. Grouping seven or eight physics ticks per draw reproduced it. The guide now waits a bounded time for the single input before checking the actual order or destination. The [slow-input regression](inhabitants/benchmarks/slow-input.log) covers the whole day.

The [live-clock repeat](inhabitants/benchmarks/variable.log) used no fixed presentation step. Oren walked 157.30 m while represented and descended 3.26 m. Over 4,308 rendered frames the median / P95 was 47.51 / 102.80 ms. Local execution measured 105 / 424 µs and the resident batch including the bridge took 2.40 / 4.58 ms. This route again produced 92 accepted inputs, 20 path searches, eight completions, 12 crossings and zero rejections or failures. The [native save](inhabitants/benchmarks/variable.db.gz) replayed to its own digest. The exact contacts differ from the fixed-rate run.

## Verification and boundaries

The shared constructor `campaign::velin(42)` calls `velin_v5` for Godot and the CLI. Version 5 pins the SHA-256 of the embedded TOML after CRLF normalization. Construction, restore and replay require the saved definition to equal the parsed v5 edition and satisfy the existing layout and ownership checks. Tasks, locations, routes and custody use that validated campaign copy. A future edition needs a new campaign version, separately pinned source and explicit dispatch. Unsupported or modified editions fail validation.

The v4 spatial manifest is unchanged. The versioned plan adds stable contacts and duties to that layout. V5 settles the opening day's attendance before selecting the next roster. The lending office still requires charter eligibility. When a previous deputy is unavailable, it now prefers an eligible resident on duty today before breaking ties by ID. The older campaign versions retain their original selection and settlement rules.

### Earlier regression evidence

* [All 122 Rust tests](inhabitants/benchmarks/regression-inspector-rust.log) passed with no ignored tests. The checks include invalid contacts, officer handover, duplicate attendance and transfers, reservation conflicts, an off-duty day, interruption, supply changes, condition order after an explicit control change, forged historical floors, inspector privacy and replay after corruption attempts. The original seed-42 v1–4 digest assertions remain in the suite.
* The [release extension](inhabitants/benchmarks/release-final.log) confirmed that the debug switch cannot register the inspector, timing or appearance-review methods. Mira spent one ordinary day on the street. All 80 batches were accepted and the CLI reproduced the resulting save. The [release CLI](inhabitants/benchmarks/archive.log) also replayed all eight current v5 inputs and matched the debug continuation, histories and developer report.
* [All 21 Godot suites](inhabitants/benchmarks/regression-final-linux.log) passed on Linux along with an additional 8 Hz guided day, nine independent native-save replays and ordinary and free-play launch checks. The moving-crate test routes Lev around the obstruction. The sealed corridor exhausts a bounded retry budget, frees the desk and leaves it available the next day. A separate [inspector check](inhabitants/benchmarks/inspector-check.log) verifies that selection is read-only. The physical route and 1,000-day saves matched the [earlier run](inhabitants/benchmarks/regression-linux.log) byte for byte. [Foundation with the slow-input test](https://github.com/mirstar13/revolutions/actions/runs/49762286160) passed the core, Ubuntu native and Windows native jobs. The [compressed physical save](inhabitants/benchmarks/physical.db.gz) and [commands](inhabitants/benchmarks#optional-diagnostics) reproduce the route history offline.
* A [v4 save from main](inhabitants/benchmarks/legacy.db.gz) replaced a live v5 scene. Mira retained her indoor workshop reservation, returned outside, advanced an ordinary 60-second day with no v5 contacts and saved again. The original CLI and this branch [replayed both files](inhabitants/benchmarks/legacy.log) to matching digests.
* The [1,000-day seed-42 v5 test](inhabitants/benchmarks/millennium.log) loads the Godot save and compares it with the CLI save, a fresh Rust run and independent replay. All match at 14,938 events and digest `d6797d9a6d4b4727897e069970384d31373578150ee4b107b6e493124505c7b3`. At the [10,000-day campaign limit](inhabitants/benchmarks/endurance.log), a fresh CLI run and a continuation of that native save produced identical JSON, database bytes and 145,184 events. The two 10,000-day replays matched `9e4e0e30690fe626bde7e4a745513c2c747ddab6831fee8e17bec80edb4e416a`.
* In [five unattended weeks](inhabitants/benchmarks/week), Mira remained at the arrival point in the street, Works, clinic and each of the two residential floors. Every run accepted 560 local clock batches and recorded zero failures and rejections. Residents completed 58 activities from the street and lower court, 59 from the upper court and 60 from the Works and clinic. Physical travel and abstract travel can leave a different amount of work in progress at the end of day seven. Each save replayed to its own recorded digest. This also exercises a resident approaching an occupied landing. The street run includes 623 accepted commands across seven days. The excess over the 560 batches includes the initial binding and the existing strategic decisions.
* All new poses, contacts and prop geometry use the repository's existing rig, wardrobe and animations, with original procedural posture and hand targets. There are no additional animation downloads, dependencies or licenses. [Asset provenance](../asset_sources/characters/population/README.md) and [character foundation](CHARACTER_FOUNDATION_V2.md) still apply.

### Limits

* Four regular residents, the incumbent and limited relief staff use the new planner. Neri keeps her existing follower orders and collision-resolved footstep trail. The remaining inhabitants retain strategic jobs and histories. The street walkers retain their low-cost routes. Public activity covers visiting particular places, recovering and existing courtyard conversations. There is no general conversation or ambition planner.
* Velin has four bidirectional connections. Only the currently mounted floor has detailed collision. The residential flight uses the actual ramp and landings. Entering the workshop uses its existing signed transition. Ordinary sliding doors use local motion. The contact checks constrain space, distance, identity and permission. Rust does not reconstruct every Godot collision, limb position or change of direction.
* The site claim covers an operating position. Mira's posted workshop job remains a separate contract at its existing contacts. Delegated votes, deliveries and lending remain strategic. The borrowed case and clinic appointment fixtures supply optional situations through real campaign commands. They are separate from the opening sequence.
* Character feet, sleeves and hands can intersect steps, chairs, packages or desks at some angles. Nearby lightweight figures can overlap. Bed rest uses a seated pose. The guided camera changes viewpoints in one uninterrupted run. Human camera-comfort and art acceptance remain open.
* The original owner archive and a repeat on the RTX 4050 Laptop GPU are outstanding. The hardware targets remain provisional. M2.7E through M2.7H remain planned.

## Transaction costs and follow-up

[Profile](inhabitants/benchmarks/transaction_profile.log) · [Timings](inhabitants/benchmarks/transaction_timings.log) · [Population scaling](inhabitants/benchmarks/population_cost.log) · [Owner transcription](inhabitants/benchmarks/owner.md)

These are release-mode medians in milliseconds. Each phase was measured independently. Journal verification is included in validation. Cache state, separate samples and rounding affect the comparison, so the columns cannot be added.

| Population and history | Accept | Validate | Journal | Stage | Apply |
|---|---:|---:|---:|---:|---:|
| Owner, 10,000 synthetic people and 80,150 events | 35.81 | 25.12 | 19.74 | 2.56 | 0.0074 |
| Cloud, same synthetic workload | 36.10 | 21.25 | 19.84 | 1.33 | 0.0046 |
| Cloud v5, 100 people, 7 days and 174 events | 0.139 | 0.085 | 0.035 | 0.039 | 0.0007 |
| Cloud v5, 100 people, 1,000 days and 14,938 events | 2.197 | 2.022 | 1.770 | 0.049 | 0.0016 |

Both machines spent much more time verifying the committed journal than applying a transfer. For the v5 campaign the seven-day transfer cost stayed below 0.15 ms here. After 1,000 days its median passed 2 ms. Local movement needs no transaction until the shared clock interval ends or a player action changes the world. The separate [physical workload](#one-day-of-physical-gameplay) uses the debug extension and reports those real batch costs.

Repeated same-day replay inputs used to call `advance(0)` before their own validating transaction. Skipping those empty advances kept full command validation and identical reconstructed state. For one historical seven-day physical save, 21 alternating release CLI runs reduced wall-time median/P95 from 192.69/248.26 ms to 113.88/142.34 ms. A [repeat](inhabitants/benchmarks/replay-profile-repeat.log) measured 206.02/227.62 ms and 104.37/121.57 ms. This comparison includes process startup and loading. The [input, script and exact revisions](inhabitants/benchmarks#historical-replay-microbenchmark) isolate that one change. The archived input predates the final v5 locker manifest.

**Proposed next experiment.** Instrument index rebuilding, event constraints, accepted commands and condition reconstruction separately. Keep the last fully checked event, claim and input lengths in the single writer along with the validated allocator and indexes. Associate that checkpoint only with the immutable journal prefix it actually checked. A staged append could validate new IDs, participants, causal links, affected projections, custody and balances against that prefix. Advance the checkpoint only on commit. Restore it on rollback. Any mutation outside the append path, imported state, invalid checkpoint or unsupported rule version must trigger a full check. Keep complete verification on import and export and an independent replay path. Before enabling the optimization, run both validators over identical accepted and rejected streams, corrupted prefixes, invalid suffixes, rollback, restored worlds and the long-duration fixtures. Compare every rejection, digest and reconstructed index, then report median and P95 on both scales. This change is future work.

## Windows measurements

Use 64-bit Windows, the MSVC Rust toolchain, Visual Studio Build Tools with **Desktop development with C++** and a Windows SDK, Git, Python 3 and the Godot 4.7.2 standard console executable on PATH. The debug extension provides the review APIs. Keep Compatibility selected. Run from a fresh PowerShell window, closing each interactive session before the next command. Use the same window and checkout throughout. Record AC power mode, graphics adapter, display scaling and driver version alongside the logs.

```powershell
git clone --branch living-velin-inhabitants --single-branch https://github.com/mirstar13/revolutions.git
Set-Location revolutions
rustup toolchain install 1.100.1-x86_64-pc-windows-msvc --profile minimal
cargo +1.100.1-x86_64-pc-windows-msvc build --locked -p godot-extension
$godot = (Get-Command Godot_v4.7.2-stable_win64_console.exe).Source
py -3 tools/prepare-godot.py --godot $godot
$out = Join-Path $env:TEMP ("velin-" + (Get-Date -Format yyyyMMdd-HHmmss))
New-Item -ItemType Directory -Path $out | Out-Null
git rev-parse HEAD | Set-Content "$out/revision.txt"
& $godot --version | Set-Content "$out/godot.txt"
Get-CimInstance Win32_VideoController | Select-Object Name,DriverVersion | Out-File "$out/video.txt"
& $godot --path frontends/godot
& $godot --path frontends/godot --script inhabitants_smoke.gd -- --play-morning --inspect-residents
```

### Reproduce the continuous demonstration

The first command launches the guided sequence at one twentieth of a game second per draw. On faster hardware it can run faster than real time. The ordinary launch and the interactive upstairs mode use the normal game clock. Movie Maker writes the second run to disk and may render slower than real time. Allow about 1 GB of free space. FFmpeg is optional for MP4 conversion.

```powershell
& $godot --path frontends/godot --fixed-fps 20 --script inhabitants_smoke.gd
$env:RESIDENT_SHOTS = "$out/"
$env:REVOLUTION_INHABITANTS_SMOKE_SAVE = "$out/morning.db"
& $godot --audio-driver Dummy --path frontends/godot --fixed-fps 20 --write-movie "$out/morning.avi" --script inhabitants_smoke.gd 2>&1 | Tee-Object "$out/movie.log"
Remove-Item Env:RESIDENT_SHOTS, Env:REVOLUTION_INHABITANTS_SMOKE_SAVE
cargo run --locked -p sim-cli -- replay --save "$out/morning.db"
ffmpeg -i "$out/morning.avi" -c:v libx264 -preset slow -b:v 1600k -pix_fmt yuv420p -pass 1 -passlogfile "$out/encode" -an -f null -
ffmpeg -i "$out/morning.avi" -c:v libx264 -preset slow -b:v 1600k -pix_fmt yuv420p -pass 2 -passlogfile "$out/encode" -af volume=24dB -c:a aac -b:a 96k -movflags +faststart "$out/morning.mp4"
```

### Compare rendering and activity costs

Record each run separately with the game in the foreground. The architecture workload uses the project's default window and presentation settings. The crowd, Foundry and full-day workloads specify their own resolution and timing. Do not start Movie Maker, an overlay or another benchmark during a timing run. The review scripts concatenate filenames, so keep the trailing slash on the output path.

```powershell
foreach ($run in 1,2) {
    $dir = Join-Path $out "run$run"
    New-Item -ItemType Directory -Path $dir | Out-Null
    $env:SHOTS = "$dir/"
    $env:MEASURE = "1"
    & $godot --audio-driver Dummy --path frontends/godot --script architecture_review.gd 2>&1 | Tee-Object "$dir/architecture_review.log"
    Remove-Item Env:MEASURE, Env:SHOTS
    $env:PEOPLE = "$dir/"
    & $godot --audio-driver Dummy --path frontends/godot --resolution 1152x720 --script population_review.gd 2>&1 | Tee-Object "$dir/gallery.log"
    $env:CROWD = "1"
    & $godot --audio-driver Dummy --path frontends/godot --resolution 960x600 --disable-vsync --fixed-fps 60 --script population_review.gd 2>&1 | Tee-Object "$dir/population_review.log"
    Remove-Item Env:CROWD, Env:PEOPLE
    & $godot --audio-driver Dummy --path frontends/godot --resolution 800x600 --disable-vsync --script render_benchmark.gd 2>&1 | Tee-Object "$dir/render_benchmark.log"
    & $godot --audio-driver Dummy --path frontends/godot --resolution 1280x800 --disable-vsync --fixed-fps 20 --script inhabitants_benchmark.gd 2>&1 | Tee-Object "$dir/day.log"
}
& $godot --headless --path frontends/godot --fixed-fps 60 --script inhabitants_benchmark.gd 2>&1 | Tee-Object "$out/headless.log"
py -3 docs/inhabitants/benchmarks/report-day.py "$out/run1/day.log" "$out/run2/day.log" "$out/headless.log" | Tee-Object "$out/day-summary.txt"
cargo run --release --locked -p sim-core --example population_cost 2>&1 | Tee-Object "$out/population_cost.log"
cargo test --release --locked -p sim-core --lib transaction_profile -- --nocapture 2>&1 | Tee-Object "$out/transaction_profile.log"
cargo run --release --locked -p sim-core --example transaction_timings 2>&1 | Tee-Object "$out/transaction_timings.log"
Get-ChildItem $out -Filter *.log -Recurse | Select-String -Pattern '^\s*(SCRIPT )?ERROR:'
```

For the unmodified historical workloads, use a separate checkout of `736839fcca21fed5142acdcc9a40de38c1b461d9`, build and import in that directory, then run the architecture, gallery, crowd, Foundry and strategic commands with a fresh output directory. The old checkout predates the inhabitant scripts. Check the renderer banner and preserve the log even if the run fails. The [supplemental commands](inhabitants/benchmarks#optional-diagnostics) isolate section, shadow and occupied-room costs.

For a separate play-speed check with the engine’s ordinary clock, omit the fixed presentation step and save the recorded contacts before settlement. Report this run separately. Different hardware can change the number of frames and the contact stream.

```powershell
$env:REVOLUTION_INHABITANTS_SMOKE_SAVE = "$out/variable.db"
& $godot --audio-driver Dummy --path frontends/godot --resolution 1280x800 --disable-vsync --script inhabitants_benchmark.gd 2>&1 | Tee-Object "$out/variable.log"
Remove-Item Env:REVOLUTION_INHABITANTS_SMOKE_SAVE
py -3 docs/inhabitants/benchmarks/report-day.py "$out/variable.log"
cargo run --release --locked -p sim-cli -- replay --save "$out/variable.db"
```

### Replay the tests and the unattended week

```powershell
$env:REVOLUTION_RESIDENT_CASE_SAVE = "$out/borrowed.db"
$env:REVOLUTION_RESIDENT_OFFICE_SAVE = "$out/handover.db"
$env:REVOLUTION_INHABITANTS_SMOKE_SAVE = "$out/physical.db"
cargo test --locked -p sim-core --test inhabitants
cargo test --locked -p sim-cli --test cli resident_
& $godot --headless --path frontends/godot --fixed-fps 60 --script inhabitants_smoke.gd
& $godot --headless --path frontends/godot --fixed-fps 60 --script continuity_smoke.gd -- --inspect-residents
& $godot --headless --path frontends/godot --fixed-fps 60 --script recovery_smoke.gd
& $godot --headless --path frontends/godot --fixed-fps 60 --script companion_smoke.gd
cargo run --locked -p sim-cli -- replay --save "$out/physical.db"
cargo run --locked -p sim-cli -- replay --save "$out/borrowed.db.after.db"
cargo test --locked -p sim-cli --test cli 1000_day_digest
Remove-Item Env:REVOLUTION_RESIDENT_CASE_SAVE, Env:REVOLUTION_RESIDENT_OFFICE_SAVE, Env:REVOLUTION_INHABITANTS_SMOKE_SAVE
$env:RESIDENT_BREAK_SAVE = "$out/rest.db"
$capture = (Resolve-Path docs/inhabitants/benchmarks/probes/interrupt.gd).Path
& $godot --headless --path frontends/godot --fixed-fps 60 --script $capture
Remove-Item Env:RESIDENT_BREAK_SAVE
cargo run --locked -p sim-cli -- replay --save "$out/rest.db"
cargo run --locked -p sim-cli -- developer-report --save "$out/rest.db" --out "$out/rest.html"
Start-Process "$out/rest.html"
cargo run --locked -p sim-cli -- resume --save "$out/physical.db" --days 1 --out "$out/observed.db" | Set-Content "$out/observed.json"
cargo run --locked -p sim-cli -- history --save "$out/observed.db" --entity person:2 --developer | Set-Content "$out/worker.json"
cargo run --locked -p sim-cli -- history --save "$out/observed.db" --entity person:2 --actor 1 | Set-Content "$out/mira.json"
cargo run --locked -p sim-cli -- replay --save "$out/observed.db"
$env:REVOLUTION_INHABITANTS_SMOKE_SAVE = "$out/slow-input.db"
& $godot --headless --path frontends/godot --fixed-fps 8 --quit-after 3200 --script inhabitants_benchmark.gd 2>&1 | Tee-Object "$out/slow-input.log"
Remove-Item Env:REVOLUTION_INHABITANTS_SMOKE_SAVE
py -3 docs/inhabitants/benchmarks/report-day.py "$out/slow-input.log"
cargo run --locked -p sim-cli -- replay --save "$out/slow-input.db"
$env:WATCH_DAYS = "7"
foreach ($floor in "clinic.street","workshop.office","clinic.intake","court.1","court.2") {
    $env:WATCH_SPACE = $floor
    $env:WATCH_SAVE = "$out/$floor.db"
    & $godot --headless --path frontends/godot --fixed-fps 20 --script inhabitants_observe.gd 2>&1 | Tee-Object "$out/$floor.log"
    cargo run --locked -p sim-cli -- replay --save $env:WATCH_SAVE 2>&1 | Tee-Object -Append "$out/$floor.log"
}
Remove-Item Env:WATCH_DAYS, Env:WATCH_SPACE, Env:WATCH_SAVE
Write-Output $out
```

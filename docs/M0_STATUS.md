# M0 implementation status — 2026-12-08

M0 is implemented in this checkout: deterministic headless simulation, prehistory generation, scoped reports/history, SQLite snapshot continuation, CLI replay, and a Linux Godot native integration spike. This is not a playable action game. M1 remains a separate task.

## Verified capabilities

The original fictional Velin fixture has 12 persistent people, 3 organizations, a district with 2 child locations, and 2 institutions. Employment and political memberships are separate. Membership changes, delegation of an institution's office, person-account transfers and timed institutional deliveries go through the validated command gateway. NPCs use that same gateway. The world runs without a player.

A workshop with active local employees produces supplies as a declared source; a staffed clinic consumes supplies to provide services and increase local welfare. Delegated deliveries reserve stock at the source and arrive on future ticks. A delayed shipment grounds two contradictory claims with different audiences; its private explanation cannot be distinguished through the public snapshot or any entity history, tested by comparing worlds with different hidden explanations. The low-stock opportunity opens from actual need and resolves once on an actual delivery; logistics continues afterward. Territorial control, popular support, ownership and institutional identity remain distinct.

Save files contain versioned content, complete snapshots, RNG state, clocks, command/event allocators, pending shipments, accepted inputs, reports, events and history indexes. SQL events/commands are checked against the snapshot. Saves use atomic transactions and loads use consistent read transactions. A failed SQL insert rolls back snapshot and indexes together. Unknown versions, corrupt saves and unrelated databases are rejected without overwriting existing data. The continuation path, rather than a successor-scenario exporter, is implemented.

## Validation performed

Commands ran from `/workspace/revolutions` on Linux x86_64, Rust 1.100.1, GCC 14.2.0, Godot 4.7.2 and godot-rust 0.5.6. Successful final commands exit zero:

| Check | Result |
|---|---|
| `cargo fmt --all -- --check` | Pass |
| `cargo clippy --workspace --all-targets -- -D warnings` | Pass |
| `cargo test --workspace` | 16 integration tests pass: 11 core, 3 SQLite, 2 CLI; none ignored/skipped |
| `cargo build --locked -p godot-extension` | Native shared library built |
| `python3 tools/prepare-godot.py` | Generated extension registration preserves existing entries |
| `godot --headless --path frontends/godot --editor --import` | Pass with startup registration workaround |
| `godot --headless --path frontends/godot --script smoke.gd` | T16 passes: actual native state/command/rejection, actor knowledge and material changes |
| Release CLI run, generate 30, resume 30, replay 60 | Pass; complete JSON state/events equal standalone 60-day run |
| `git diff --check` | Pass |

Acceptance mapping: T01/T03 same-seed independent runs and accepted external replay; T02 pending-shipment snapshot/SQLite continuation; T04 observed affiliation differences between seeds; T05 invalid content, bounds, cycles, references and versions; T06 actual autonomous activity; T07 authority/lifecycle/delegation and duplicate rejection; T08/T09 independent control/support and institutional ownership/identity; T10 money and material conservation including failed transfers; T11 restricted contradictory claims and differential hidden-truth tests; T12 indexed, ordered, referentially valid prehistory; T13 one genuine independently completed opportunity; T14 unchanged state after repeated queries; T15 transaction rollback, version/corruption and database preservation; T16 native smoke; T17 actual subprocess CLI success/error behavior. A separate overflow test verifies failed advancement preserves the entire world.

Zero-test library/doc-test harnesses are not counted as coverage. Actual integration test cases above execute assertions. CI configuration has been added but has not run on GitHub in this task.

## Measured smoke workload

One local release-profile run (build excluded) of seed 42, 60 daily ticks, 12 people, 3 organizations, 3 locations and 2 institutions, including developer JSON output and SQLite save:

- Host: AMD EPYC 9V74, 5 logical CPUs available to the process, approximately 33.3 GiB RAM visible. Builds limited to 4 jobs. Runtime is single-writer.
- Parent-measured wall time: **20.50 ms**; CLI internal elapsed time: **17 ms**. Child maximum RSS: **9,088 KiB**. These are one smoke measurement, not a performance threshold or scalable-world claim.
- **245 events**, **105 accepted commands**: 50 joins, 40 leaves, 15 dispatches and arrivals, 60 production events, 58 supply-backed services, 3 control changes, 1 actual delay, 1 opened and 1 resolved opportunity, plus initial foundation.
- Material invariant: **12 initial + 180 produced = 76 remaining + 0 in transit + 116 consumed**. Money remains **1,200**. Clinic welfare reaches **100**; territorial controller becomes organization **2** while support stays independently unchanged.
- Actor 1 sees **1 report**. The courier's privileged entity history contains **95 events**.
- Standalone 60 days equals 30 days + SQLite reload + 30 days. Replay matches the entire final world and event stream.
- Canonical state digest for that workload: `1ad46c2cc7cc21c761f8859287c8bdb5adc2f1999fd161ba3a44fa05ee33fd38`. This is a recorded result, not a hardcoded test oracle.

Reproduce using the README commands. The digest includes the versioned content and command history; changing either legitimately changes it.

## Limits and next step

The Godot import initially aborted (134) when the native extension was discovered inside the filesystem scan. Loading it at process startup using the generated registry passes, including on a fresh diagnostic project. The setup helper preserves existing registrations and keeps the cache ignored. No engine verification was bypassed. Native smoke uses the actual scene and material state, but it does not establish visual quality, responsiveness or frame rate.

Not run: interactive/GPU review, Windows builds, desktop exports, cross-platform digest comparisons or large-population benchmarks. M0 has daily abstract simulation, permissive multi-membership, a 3-slot-plus-neutral support format, one resource, no production input chain, no wages/markets, no full charter system, no combat/movement, no network/LLM and no Go engine edits. The accessible terminal overlay substitutes for an in-world terminal at this milestone. Original primitive geometry requires no external art attribution.

The next implementation milestone is **M1**: first/third-person physical interaction, persistent actor consequences, a fictional action encounter and a noncombat alternative using this same core. No M1 work was started.

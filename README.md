# Revolution — M0 deterministic foundation

A small, offline Rust simulation and Godot integration spike for a fictional industrial district. This is the first foundation milestone, not a playable action RPG. The long-term design remains in [docs/GAME_DESIGN.md](docs/GAME_DESIGN.md) and [docs/ROADMAP.md](docs/ROADMAP.md).

M0 includes 12 persistent people, 3 organizations, 3 nested locations and 2 institutions; autonomous affiliations, staffed production/services, conserved accounts and local stock, scheduled deliveries, an actual delayed shipment with contradictory reports, one independently resolved opportunity, an abstract territorial transition, indexed history, SQLite snapshots and exact replay. The same Rust core runs from CLI and Godot without duplicated GDScript rules.

## Requirements

Validated on Linux x86_64 with Rust **1.100.1** (pinned in `rust-toolchain.toml`), GCC **14.2.0**, Godot **4.7.2**, godot-rust **0.5.6** (`api-4-7`), and rusqlite **0.43.0** with bundled SQLite. Cargo.lock pins transitive dependencies. Rust/C compiler/linker are required for the CLI and SQLite; Godot/GPU are not. Godot is required only to run the frontend. Initial Cargo downloads need crates.io access; ordinary runtime does not download anything or use API keys.

In this prepared Cloud instance, activate the installed tools in each shell:

```sh
source /workspace/.revolutions-env/activate.sh
cd /workspace/revolutions
```

Elsewhere, install the pinned Rust toolchain with rustup plus a native C/C++ toolchain. Install Godot 4.7.2 separately if using the demo. No SQLite daemon or development package is needed.

## Run and inspect

All commands below run from the repository root. `run`, `generate`, `resume` and `replay` are explicitly privileged local observer tools; their output contains spoilers. `inspect` and `history` require an actor context or an explicit `--developer` capability.

```sh
cargo run -p sim-cli -- run --scenario scenarios/industrial_district.toml --seed 42 --days 60
cargo run -p sim-cli -- generate --seed 42 --days 30 --out /tmp/velin-30.db
cargo run -p sim-cli -- inspect --save /tmp/velin-30.db --actor 1
cargo run -p sim-cli -- history --save /tmp/velin-30.db --entity person:4 --developer
cargo run -p sim-cli -- history --save /tmp/velin-30.db --entity location:2 --actor 1
cargo run -p sim-cli -- resume --save /tmp/velin-30.db --days 30 --out /tmp/velin-60.db
cargo run -p sim-cli -- replay --save /tmp/velin-60.db
```

Actor 1 is **Mira Venn**, initially neutral. Actor 4, **Ivo Renn**, is the workshop officer/courier. Organizations 1/2/3 are Aster Directorate / Lantern Assembly / Velin Civic Circle. Locations 1/2/3 are the district / clinic building / workshop yard. Institutions 1/2 are the clinic / workshop. The support array is `[organization 1, organization 2, organization 3, neutral]` in basis points totaling 10,000. Entity history also accepts `organization:3` and `institution:1`.

Actor 1 sees one public report, not the private contradictory report or the objective explanation. Actor 4 sees both claims. Only the incident witness (actor 2) and the explicit developer view know the objective cause. All affiliations and institutional inventories in this M0 scenario are public; personal balances are private to the actor. Actor history omits raw event IDs, hidden events, causal IDs and hidden counts. Local Rust introspection and save files are privileged, not a security boundary against a user who owns the machine.

To submit a command with a reproducible command ID, start at day zero:

```sh
cargo run -p sim-cli -- run --days 0 --save /tmp/velin-command.db
cargo run -p sim-cli -- command --save /tmp/velin-command.db --out /tmp/velin-command.db --actor 1 --request '{"id":1,"actor":1,"command":{"Join":{"organization":2}}}'
cargo run -p sim-cli -- replay --save /tmp/velin-command.db
```

A transfer uses `{"Transfer":{"recipient":3,"amount":20}}`; Mira and actor 3 are co-located initially. Command IDs must equal the next global accepted-command ID, including autonomous commands; ordinary clients do not choose actor identity. The Godot adapter allocates IDs and binds its controller to actor 1. Rejected, duplicate, unauthorized and invalid commands do not change state, clock, RNG, allocators or history. Errors exit nonzero; accepted receipts identify the corresponding event. `generate` accepts 30–90 days; a campaign is bounded at 10,000 days.

## Godot integration

```sh
cargo build --locked -p godot-extension
python3 tools/prepare-godot.py
godot --headless --path frontends/godot --editor --import
godot --headless --path frontends/godot --script smoke.gd
```

After building, open locally with `godot --path frontends/godot`. The demo starts paused at day zero with seed 42. The accessible terminal provides **Step day**, **30 days**, **Observe / pause**, and **Apply / join Lantern Assembly**. Left/right arrows orbit, wheel zooms, and +/− adjusts terminal text size. The numbered primitives represent stable person IDs. The demo has no movement/combat or campaign-save UI. Closing it discards that in-memory demo campaign.

The controller banner changes on day 10; the community support marker remains independent. Clinic brightness follows actual service-driven welfare. The terminal reads the actor-filtered Rust snapshot. GDScript manages geometry, controls and display only. One render-time observer timer requests explicit daily steps; it does not feed frame delta into strategic rules.

**Import workaround:** Godot 4.7.2/godot-rust 0.5.6 aborts when first discovering the native extension during the import scan. `tools/prepare-godot.py` registers it in the ignored `.godot/extension_list.cfg` before import, preserving other entries. This startup-loading path and actual command/presentation round-trip pass headlessly. Do not ignore a failing import. Linux native integration is validated; interactive feel, GPU performance, Windows binaries and desktop exports are unverified.

## Verify

```sh
cargo fmt --all -- --check
cargo clippy --workspace --all-targets -- -D warnings
cargo test --workspace
```

For core-only development: `cargo test -p sim-core -p sim-store -p sim-cli`. Godot is not needed to compile/test the Rust workspace because bindings use the pinned pre-generated 4.7 API. The actual engine round-trip is the separate `smoke.gd` command above. CI separates headless domain/CLI tests from adapter compilation; native engine runtime validation is documented locally, not claimed by CI.

Tests cover [T01–T17](docs/TESTING.md): actual transitions, same-seed state and event equality, changed affiliations under different seeds, external command replay, pending-delivery save/load continuation, permission/lifecycle checks, rollback on rejection, conservation, controller/support/owner independence, contradictory/scoped reports, read-only views, valid history links, corrupt/versioned saves and atomic rollback on an injected SQL failure. No tests are ignored. [M0 status](docs/M0_STATUS.md) records current results and a measured smoke workload.

## Architecture and scope

- `crates/sim-core`: typed domain IDs, validation, transactional commands, deterministic daily phases, claims and indexed queries. No database, engine, filesystem, network or wall-clock dependencies.
- `crates/sim-store`: SQLite metadata, snapshot, ordered event and command indexes; transactional writes and consistent read transactions. Existing unsupported, corrupt and unrelated databases are preserved.
- `tools/sim-cli`: local observer, prehistory generation, inspect/history, save/resume, command and replay workflows.
- `adapters/godot-extension` and `frontends/godot`: core-backed actor terminal and original primitive neighborhood.
- `scenarios/industrial_district.toml`: versioned original fictional fixture. Definitions and initial instances are separate from mutable runtime state.

One tick is one day. The versioned SplitMix64 state, command/event allocators, pending shipments, world and history are persisted. Collections and tie-breaks are ordered. Canonical schema-v1 compact JSON plus SHA-256 defines the state digest, independently of SQLite file layout. Replay reconstructs the initial fixture/seed, regenerates autonomous actions and applies recorded external commands in order, then compares the entire state and event stream. See [decisions](docs/DECISIONS.md) for phase order and limits. Cross-platform determinism has not been tested.

M0 uses a permissive multi-membership charter with officer eligibility and delegation, public organization membership, one supply type, person-owned accounts, fixed daily schedules and a small explicit control event. It does not implement full governance, tactical combat, geographic streaming, aging, multiplayer, local AI or the Go renderer. SQLite snapshots provide continuation; successor-scenario export is deferred. Assets are original code-created primitives with no third-party art. Next milestone: separately authorized **M1 physical sandbox**.

The original specifications and [CODEX_MASTER_PROMPT.md](CODEX_MASTER_PROMPT.md) remain the design/assignment references. Changes to implementation details do not erase long-term design commitments.

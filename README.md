# Revolution — Velin service yard

An offline Rust simulation and a playable Godot service yard in a fictional industrial district. M1 adds first and third person movement, physical interactions, and two ways to restore the relay. The long-term design remains in [docs/GAME_DESIGN.md](docs/GAME_DESIGN.md) and [docs/ROADMAP.md](docs/ROADMAP.md).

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

## Play the service yard

From the repository root, build and register the native adapter, then launch Godot 4.7.2:

```sh
cargo build --locked -p godot-extension
python3 tools/prepare-godot.py
godot --path frontends/godot
```

| Input | Action |
|---|---|
| WASD, mouse | Move and look |
| Shift, Space | Sprint and jump |
| V | Switch first and third person |
| E | Use a nearby station, open the gate, or return to the entrance after a knockdown |
| Left click | Pulse the automaton while facing it at close range |
| Tab or Escape | Open or close the civic journal |
| + / − | Adjust journal text size |

Start at the yard entrance as Mira Venn. The central automaton warns with an orange ground ring before it discharges. Land three close-range pulses to stop it, or use the marked console on the left lane to shut it down without taking damage. Both routes unlock the gate interaction. Press E at the gate and walk through to restore the relay. The station on the right restores lost condition, and a knockdown requires a separate return-to-entrance action.

The journal has **Save yard** and **Load yard** buttons and the original district observation controls. Saves use Godot's `user://service-yard.db` and keep condition, route, gate, relay and district history in SQLite. Loading places the character at the entrance. Camera, exact pose and real-time windup/cooldown are local presentation state.

For a matching CLI campaign, supply the same layout:

```sh
cargo run --locked -p sim-cli -- run --yard-layout scenarios/service_yard.toml --days 0 --save /tmp/velin-yard.db
cargo run --locked -p sim-cli -- command --save /tmp/velin-yard.db --out /tmp/velin-yard.db --actor 1 --request '{"id":1,"actor":1,"command":{"Yard":{"action":"ConsoleShutdown","at":{"x":-690,"z":360}}}}'
cargo run --locked -p sim-cli -- replay --save /tmp/velin-yard.db
```

The local CLI accepts trusted encounter samples in centimetres. Godot submits them from its collision-resolved pawn. Rust checks the actor, site, range and interaction state. The accepted commands record every lasting outcome for replay.

```sh
godot --headless --path frontends/godot --editor --import
godot --headless --path frontends/godot --script smoke.gd
godot --headless --fixed-fps 60 --path frontends/godot --script yard_smoke.gd
```

Run `tools/prepare-godot.py` before the first import. Godot 4.7.2 and godot-rust 0.5.6 otherwise abort on discovering the extension during the import scan. The helper registers it in the ignored editor cache so it loads at startup. The Linux smoke test drives movement and input through the real scene.

## Verify

```sh
cargo fmt --all -- --check
cargo clippy --workspace --all-targets -- -D warnings
cargo test --workspace
```

For core-only development: `cargo test -p sim-core -p sim-store -p sim-cli`. Godot is not needed to compile/test the Rust workspace because bindings use the pinned pre-generated 4.7 API. The separate Godot smoke commands cover the engine round-trip and physical yard routes. CI separates headless domain/CLI tests from adapter compilation; native engine runtime validation is documented locally, not claimed by CI.

Tests cover [T01–T17](docs/TESTING.md): actual transitions, same-seed state and event equality, changed affiliations under different seeds, external command replay, pending-delivery save/load continuation, permission/lifecycle checks, rollback on rejection, conservation, controller/support/owner independence, contradictory/scoped reports, read-only views, valid history links, corrupt/versioned saves and atomic rollback on an injected SQL failure. No tests are ignored. [M0 status](docs/M0_STATUS.md) records current results and a measured smoke workload.

## Architecture and scope

- `crates/sim-core`: typed domain IDs, validation, transactional commands, deterministic daily phases, claims and indexed queries. No database, engine, filesystem, network or wall-clock dependencies.
- `crates/sim-store`: SQLite metadata, snapshot, ordered event and command indexes; transactional writes and consistent read transactions. Existing unsupported, corrupt and unrelated databases are preserved.
- `tools/sim-cli`: local observer, prehistory generation, inspect/history, save/resume, command and replay workflows.
- `adapters/godot-extension` and `frontends/godot`: character controller, camera modes, yard collisions, native encounters and the civic journal.
- `scenarios/`: versioned Velin district and service-yard layouts. Definitions and initial instances are separate from mutable runtime state.

One tick is one day. The versioned SplitMix64 state, command/event allocators, pending shipments, world and history are persisted. Collections and tie-breaks are ordered. Canonical schema-v1 compact JSON plus SHA-256 defines the state digest, independently of SQLite file layout. Replay reconstructs the initial fixture/seed, regenerates autonomous actions and applies recorded external commands in order, then compares the entire state and event stream. See [decisions](docs/DECISIONS.md) for phase order and limits. Cross-platform determinism has not been tested.

The district uses a permissive multi-membership charter with officer eligibility and delegation, public organization membership, one supply type, person-owned accounts and fixed daily schedules. The yard adds one bounded fictional encounter. M1 uses original primitive geometry. Linux headless physics and state transitions were verified. Interactive feel, desktop exports, Windows builds, and cross-platform physics were unverified. M2 is the next roadmap gate.

The original specifications and [CODEX_MASTER_PROMPT.md](CODEX_MASTER_PROMPT.md) remain the design/assignment references. Changes to implementation details do not erase long-term design commitments.

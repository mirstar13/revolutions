# Technical architecture

## Boundaries

Rust strategic domain and runtime are independent of Godot, Go, SQLite implementation and UI. Start with a small workspace (`sim-core`, `sim-cli`, optional `godot-extension`) and modules for world, characters, organizations, institutions, information, scheduling, history, commands and queries. Expand to economy, infrastructure, physical, narrative, persistence and protocol crates only when useful. `frontends/godot` contains scenes, GDScript and assets; `content` contains versioned definitions; `scenarios` holds fixtures; `tools` holds inspector/import/benchmark tools. Keep existing Go renderer in its own repository. An engine-independent API supports in-process embedding first and future IPC using a versioned transport adapter. Do not invent a network stack in M0.

```
controller input / NPC intent / recorded external result
             -> validate and schedule command
             -> single authoritative simulation writer
             -> state changes + ordered domain events
             -> read models (actor-filtered or developer-authorized)
             -> CLI / Godot / inspector / future IPC clients
```

Domain state is not a mutable Godot object graph. The simulation does not import rendering or UI types. Frontend stores transient presentation state and maps stable IDs to loaded nodes. Batch read models and event deltas rather than per-entity native calls. Use typed Rust API initially; serialization types are explicit and versioned, not arbitrary native pointers. Model world positions in engine-neutral global coordinates and transform to local origin-relative Godot coordinates. Units, axes, handedness and conversion are documented/tested, especially for the Go adapter's +Z-forward conventions. Use chunk IDs separate from location IDs. Loading/unloading never creates or deletes a persistent person implicitly. Use explicit spawn/despawn representation transitions and reconciliation on tier changes.

## Core API (conceptual)

- `load_scenario(content, seed, config) -> Result<World>`; validate IDs, references, schema and ranges.
- `submit(CommandEnvelope) -> Result<Receipt, Rejection>`; authenticate controller/actor in adapters; validate authority and availability; queue at defined tick or reject.
- `advance(ticks)` with bounded workload; deterministic schedule; return domain events and revisions.
- `query(ViewContext, Query) -> Result<ReadModel>`; actor context derives from session rather than caller-supplied privileges. Developer view separate.
- `snapshot / restore / export_scenario` with schema version, tick, RNG state, schedules, allocator state, command watermark and content manifest.
- `canonical_state_digest()` for reproducible simulation equivalence. Hash deterministic domain state, not wall-clock metadata, UI or DB byte layout.

## Data layout and scheduling

Use typed domain models, ordered maps or sorted iteration initially. ECS is appropriate later for large active physical populations; evaluate standalone bevy_ecs via benchmarks rather than importing a full engine. Use indexed relationships for hierarchy, infrastructure and knowledge; avoid generic graph DB until justified. Separate immutable definitions from instance state. Deterministic system phases and event scheduling described in SIMULATION_SPEC. Worker calculations may use read-only snapshots, with results committed in stable order. No asynchronous nondeterministic mutation of authoritative state.

Godot uses fixed-step active physics and specialized future vehicle/interaction controllers. Physical outcomes are inputs validated and recorded by Rust. Godot physics is not promised deterministic across runs/platforms; strategic replay is exact for an identical accepted external input log. Presentation and LLM inference are not authoritative. No renderer-specific simulation rules.

## Persistence and APIs

SQLite for durable campaign storage and indexed history, versioned serialized snapshots with transactions; runtime state in memory. Persist content hash, schema version, RNG algorithm version, engine-independent units and rules version. Separate durable ledger/history from debug traces. Save at tick boundary; restore validates before publishing; save/load continuation must match uninterrupted execution. Migrations explicit and tested when needed; reject newer/unsupported schema without destructive edits. In M0 use SQLite with a minimal schema (metadata, snapshots, significant events, command log if needed); do not duplicate every in-memory entity as SQL tables yet. Use a storage interface outside domain logic. For canonical state hashing use a documented canonical ordered format and stable hash; binary format choice may evolve with version. Save slots, autosaves, ironman, exports are later features.

Protocol future: command schema version, command ID, actor/controller identity, target tick, expected revision where useful, payload, receipt/rejection and event cursor. Future server owns authority; client sends intents rather than final outcomes. Knowledge filtering applies to replication. Plan separate remote authentication, interest management, reconciliation, bandwidth controls, anti-cheat and persistence for later. Do not claim multiplayer is implemented by serializing commands.

## Content and frontend

TOML/JSON or another justified structured format with schemas, explicit versions and actionable validation errors. Immutable IDs and reference checks. Scenario manifests fix content revisions, seed and history constraints. Godot frontend pins compatible engine and GDExtension versions; use GDScript for presentation and controls, not duplicated business logic. Native library per platform; documented build/import/run. Initial Windows/Linux targets; test what environment supports, clearly label untested native targets. Godot rendering, animation, physics, nav and audio are the production frontend. Blender/glTF asset workflow. In-process adapter first; custom Go renderer via IPC later; optional terminal spatial debugger and WebUI. No live network listener in initial game.

## Performance targets (provisional)

Vertical slice: 100–500 persistent NPCs, 10–30 fully active, 3–5 factions, 5–15 institutions, 500–2,000 aggregate population, 0.25–1 km², 60 FPS target. M0 small fixture may be smaller (see roadmap). Later: 10k–100k individuals, 50–150 nearby, 30–100+ factions, hundreds of institutions and millions via aggregation. Target mainstream 4–6 cores/8 GB minimum hypothesis, 6–8 cores/16 GB recommended; optional local AI advanced hardware. These are goals, not validated minimum specs. Record workload, hardware and measured timings; never extrapolate from empty scenes. Budget long-running generation, memory, history indexes, active navigation and draw calls. Benchmark before optimizing. Independent CLI and eventual WebUI support pause, step, accelerate, timelines, entity inspection, objective-vs-belief comparison, narrative eligibility and performance.

## Connected campaign spaces

[Velin v4](../scenarios/velin_v4.toml) keeps a single district frame. Exterior bounds cover the district, including the footprints of enclosed ground rooms. Use the actor’s space and named site for authorization. A coordinate alone cannot select an interior. The exterior appears first in ground lookup for historical street contacts. Interior rectangles on the same level remain disjoint. Rust validates Cross and station contacts in whole centimetres, including during journal checks. Only campaign v4 admits the shared footprint and extended activity envelope.

[Spaces](../frontends/godot/court/spaces.gd) presents connections in both directions. Each mount selects a [plan](../frontends/godot/court/rooms.gd) by stable room key and builds one volume above the district. The same pawn, condition sampler, inventory nodes and bridge remain live. A door leaf moves its collision body with a physics tween. Its pose is transient. A damaged bench is a separate Rust fixture scoped to the clinic. The actor query filters fixture records by presence. A change of room can reconstruct the mesh from the same fixture ID. Locker access and item title remain separate inventory rules. A home index points into the existing resident layout and conveys no legal title. See [building conventions](BUILDINGS.md).

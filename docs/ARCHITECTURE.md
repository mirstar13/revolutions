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

[Velin v4](../scenarios/velin_v4.toml) keeps a single district frame. Exterior bounds cover the district, including the footprints of enclosed ground rooms. Use the actor’s space and named site for authorization. A coordinate alone cannot select an interior. The exterior appears first in ground lookup for historical street contacts. Interior rectangles on the same level remain disjoint. Rust validates Cross and station contacts in whole centimetres, including during journal checks. Campaigns v4 and v5 share the footprint and extended activity envelope.

[Spaces](../frontends/godot/court/spaces.gd) presents connections in both directions. Each mount selects a [plan](../frontends/godot/court/rooms.gd) by stable room key and builds one volume above the district. The same pawn, condition sampler, inventory nodes and bridge remain live. A door leaf moves its collision body with a physics tween. Its pose is transient. A damaged bench is a separate Rust fixture scoped to the clinic. The actor query filters fixture records by presence. A change of room can reconstruct the mesh from the same fixture ID. Locker access and item title remain separate inventory rules. A home index points into the existing resident layout and conveys no legal title. See [building conventions](BUILDINGS.md).

## Local inhabitants in Velin v5

The [district plan](../scenarios/velin_v5_routines.toml) binds existing people to named operating positions. The [resident clock](../crates/sim-core/src/routines.rs) lives in the same World as employment, inventory, opportunities and historical events. One task owns one reservation. An interrupted assignment retains its completed work separately and must reacquire the site. Stable roster order breaks ties after invalid reservations have been revoked. Clinic appointments, deliveries and loss of supplies can trigger a new choice before the next clock step.

A campaign day has 80 three-second intervals. A single recorded batch describes the mounted space at a specific day and interval. Rust requires one observation per local active task and checks actor, current space, reach, named connection and destination before committing the interval. Other residents in the cohort advance abstractly. A strategic advance runs only the remaining intervals before ordinary settlement. Completed employee duties qualify the existing staff calculation. Production, service consumption, the paid player shift and personal custody each keep their existing owner.

Godot mounts a collision grid for one floor, solves at most one local route per physics tick and moves temporary bodies with the shared character runtime. Crossing a threshold replaces the local projection from the committed space. A checkpoint plus off-screen travel distance lets Godot resume along a clear path. Nearby street figures retain cheaper presentation. Everyone stays in the strategic population. The debug overlay is read-only and available only by opt-in. See [Living physical inhabitants](INHABITANTS.md) for the execution contract, limitations and measurements.

## Local incident in Velin v6

[Campaign construction](../crates/sim-core/src/campaign.rs) joins the [East Quay addition](../scenarios/velin_v6.toml) to the existing district graph. A person's strategic address remains distinct from their current local floor. The two assigned people belong to Salt House, outside the ordinary worker rotation. The resident inspector counts their physical bodies while mounted and counts them at abstract detail elsewhere. The V5 scheduler, clinic, market, workshop, journal pause and stale-batch recovery paths remain shared.

The exterior receives a notice position and the reader's learned report. The campaign bridge adds the encounter definition and participant fittings only on that floor. `CampaignSession` retains one `SimBridge` and the yard owns Mira's pawn across the crossing. `court/spaces.gd` mounts the pump floor, changes the two cameras and restores collision and equipment presentation on departure. The independent Ren scene and the campaign host share [shift_action.gd](../frontends/godot/salt_house/shift_action.gd). Only the reference uses `FoundryBridge`.

The local renderer supplies limited physical observations. Rust validates eligibility, space, reach, phase and custody, reconstructs the issue ledger, and checks the ordered history including the seal audience. Replay regenerates autonomous work and reapplies accepted commands independently of frame timing. [Restoration contract](LIVING_VELIN.md#restoration-contract) · [Verification](M2.7E.md)

## Civic consequences in Velin v7

[Rules v1](../scenarios/velin_v7.toml) are embedded in the V7 campaign. Older editions omit the optional rules and review fields. The [review](../crates/sim-core/src/aftermath.rs) stores only ordered event references for the outcome, two receipts, assignment, any voluntary account, publication and any support movement. The private decision is the publication’s direct cause. Claims and the existing person, location, institution and organization indexes carry the evidence. No additional storage service or clock is involved.

* The normal emitter projects directed memories from a restricted terminal outcome and registers the pending review. Each day after quarter work and before sentiment settlement, Rust takes at most one eligible step. Idle and closed cases return immediately. Receipt and decision use bounded references to the original records. No routine observation or Godot frame searches for incidents.
* The ordinary staff checks, office, operator membership, player control, participation, health and receipt audiences constrain processing. The physical terminal can submit a `GiveAccount` intent while the file is open. Rust derives the offer and its assertion from the actor’s own observation. A finding uses only the permitted accounts. A public notice exposes the steward’s assignment, limited finding and actual plaza movement. A claim’s private audience and evidence ID are developer-only. The ordinary native projection removes both routine definitions and consequence rules.
* [Office reconstruction](../crates/sim-core/src/aftermath/audit.rs) checks the sequence against historical stewardship, participants, causes, audiences, claims and the saved cursor in the existing journal pass. The independent support pass consumes ordered public causes. Snapshot validation rebuilds social experience and reruns the accepted external inputs, including the original contact batches. This also checks eligibility and daily timing. No rules run when viewing a record.

[Technical report and evidence](M2.7F.md) · [Verification](aftermath/VERIFY.md)

# AGENTS.md — Game repository instructions

## Read before editing

Read `docs/DECISIONS.md`, `docs/ARCHITECTURE.md`, `docs/ROADMAP.md`, `docs/TESTING.md` and the domain specifications relevant to the task. The first assignment is `CODEX_MASTER_PROMPT.md`. Design documents describe the long-term vision; they are not blanket authorization to implement everything now. Current task scope takes priority over future features. Record conflicts or deviations explicitly.

## Permanent action track

Foundry 01 is the independent action development scenario. Develop and validate action gameplay in parallel with M3 society work. Before action changes, read [ACTION_DESIGN.md](docs/ACTION_DESIGN.md), [ACTION_ARCHITECTURE.md](docs/ACTION_ARCHITECTURE.md), [ACTION_ROADMAP.md](docs/ACTION_ROADMAP.md) and [ACTION_TESTING.md](docs/ACTION_TESTING.md). Use one character across camera modes. Keep sandbox developer controls away from campaign permissions and run the standalone Foundry tests alongside affected Velin regressions.

## Physical continuity

In new gameplay every accessible building and floor connects physically to its surroundings. Walk through open thresholds. Interaction can operate a latch, request access or take a job. It must never transport a player. Keep one pawn with continuous motion, aim, view and possessions. Preserve sight, sound, physical objects and actors on both sides. A threshold never clears danger or ends a pursuit. No loading screen, fade, forced cut, hidden teleport, mirrored replacement room, input lock, automatic respawn or hard scene swap to conceal a crossing. Background streaming, culling and simulation levels of detail must preserve continuity. Keep old transfer behaviour confined to historical campaigns.

## Non-negotiable architecture

- Rust owns authoritative persistent state. Godot 4 is the initial presentation and active physics frontend, via godot-rust/GDExtension. A separate Go renderer may later use the same API via IPC. Never require either frontend to run the core.
- All mutations pass through explicit commands or ordered internal simulation actions with validation. Queries are read-only and knowledge-filtered unless explicitly developer-authorized. Reject invalid actions without partial writes.
- The world runs without a player. NPCs and players follow equivalent domain rules; player identity is distinct from controlled character identity. No special invulnerability for authored characters.
- Stable typed IDs, explicit lifecycles, no display names or scene paths as identity. No dependency from core to frontend, network service, database implementation or LLM.
- Determinism is a contractual property for strategic state under the same schema/version, seed, settings, content and ordered input stream. Use logical ticks, stable iteration/tie-breaking, seeded versioned RNG, checked integer or fixed-point arithmetic where suitable. Never let wall clock, filesystem traversal, hash-map order, worker scheduling or frame rate determine persistent outcomes. Sort worker results before applying them. Record accepted external physics/AI inputs for replay; do not claim cross-platform determinism without testing it.
- Separate objective state, actor beliefs, public reports and presentation. Do not leak objective secrets to ordinary queries or local AI prompts. Developer inspection is a separate capability.
- Model organizations compositionally. Separate membership, employment, rank, office, duties, property ownership, territorial authority, popular support and institutional identity. A location can be controlled by a faction without supporting it. Delegation and automation are default, not optional afterthoughts.
- Treat physical resources as geographically located; no magical global inventories. Enforce conservation and ownership transfers for implemented resource types. Simulation detail is scalable; presentation unload must not delete persistent entities.
- Content is validated, versioned and data-driven. Avoid hardcoded campaign rules, ideology-as-morality scoring, real-world faction replicas and unlicensed assets. Use fictional names and original placeholders.
- Narrative reflects actual events and uses the same command gateway. Local models are optional, nonauthoritative and have deterministic fallback. Preserve history, not every frame.
- Combat/action is a primary design pillar; a noncombat campaign is also valid. Avoid making a management-only demo the final vertical slice. Implement combat as fictional gameplay mechanics, not real-world instruction.

## Engineering practice

Inspect existing files and toolchain before changing them. Make the smallest coherent module layout; split crates only at useful dependency boundaries. Keep core APIs typed, documented and testable. Prefer simple explicit domain code over premature frameworks. Pin compatible dependency versions and commit Cargo.lock for applications. Keep dependencies minimal and explain additions. Do not switch language, engine or persistence strategy silently. No network downloads in ordinary runtime without explicit opt-in.

Write tests alongside behavior; include negative paths, deterministic replay, save/load, identity and permission invariants. No ignored tests, hardcoded outputs, mock-only implementations presented as working, hidden panics or swallowing errors to make tests pass. Avoid destructive migrations; version all persisted data and reject unsupported versions clearly. Protect save data with transactional writes. No secret keys or personal data in fixtures. Keep dev endpoints local and disabled in player builds.

## Verification

For the Rust workspace, run where available:

```sh
cargo fmt --all -- --check
cargo clippy --workspace --all-targets -- -D warnings
cargo test --workspace
```

Document any feature-specific exclusions and run the core separately when native Godot tooling is unavailable. Run the documented CLI replay/demo checks and verify state equality. For Godot, use the actual pinned executable to import and run smoke tests headlessly when available; interactive verification is separate. Never claim a test passed unless executed successfully. Do not weaken tests to hide defects. Report command, result and reason for skipped checks. Provide reproducible local steps for missing dependencies or display/GPU blockers.

Every player-facing milestone requires rendered evidence from the ordinary game. Record continuous normal-speed footage of the changed interaction in each supported player camera, review it and publish accessible clips or a review package with the build, controls and route. Identify scripted input, audio driver, renderer and open human checks. Use separate live runs for performance measurements.

## Deliverables and change reporting

Update README with exact run/test commands, tool versions and controls. Maintain a concise implementation status, known limitations and architectural decision records for consequential choices. At task end report changed files, implemented behavior, test results, known issues and next milestone. Do not modify the existing Go graphics repository unless explicitly assigned an engine task. Do not publish, deploy, or enable external services without authorization.

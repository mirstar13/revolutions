# Narrative and Living History Engine

## Purpose

Inspired by Dwarf Fortress's generated history, historical figures and Legends mode, but built around this game's fictional near-future occupation and its own rules. A world exists before and after each protagonist. Authored campaign premises constrain initial history; emergent stories use actual events. Do not copy Dwarf Fortress content or implementation. See https://dwarffortresswiki.org/index.php/Legends and https://dwarffortresswiki.org/index.php/World_generation.

## Historical generation and continuity

1. Load a versioned scenario manifest containing fictional geography, starting institutions and organizations, demographic seeds, date range and authored constraints (e.g. occupied country at campaign start).
2. Initialize an earlier state with deterministic IDs and seeded generation. Generate households, important figures, institutional and faction origins at the appropriate detail level.
3. Run the same strategic transition rules used during play at accelerated speed, using aggregates for distant populations. The history runner can omit physical rendering and use explicit abstract outcomes. Its different fidelity settings are part of the scenario manifest; identical fidelity/inputs yield identical history. It cannot invent retroactive effects or secretly override causality.
4. Check authored campaign predicates. If generation does not satisfy them, use a documented bounded deterministic retry policy or return a descriptive error. No endless retries or silently altering history after generation. An authored founding event is a legitimate scheduled scenario input with explicit effects.
5. Save a reproducible campaign-start snapshot with historical events, references, RNG, clock, content versions and generation manifest. Character creation selects a neutral or affiliated eligible protagonist with consistent backstory.
6. Continue the same world clock and history through gameplay, including after occupation, independence and succession. Export final state as an independent scenario with parent provenance, not a reset. Later support branching campaigns without mutating their parent.

Initial assignment: demonstrate 30–90 days of pre-campaign simulation and replay, not decades or national generation. Long-term history can span decades and eventually generations. Major geography/landmarks remain authored/hybrid; sandbox geography later. No generation of actual contemporary conflict scenarios.

## Historical event model

Each significant event has a stable ID, logical time/order, event type, actor and participant roles, location, affected entities, structured before/after or outcome, provenance, causal predecessor IDs and audience/visibility. Append-oriented history is immutable except explicit migration. Corrections to a claim create new claims, not overwritten events. Store meaningful transitions (membership, appointment, institution change, territory, death, major relationships, economic milestones), not every routine update or movement. Historical tombstones preserve labels/relationships as needed. Index by entity, type, location and time. Compaction of nonhistorical data must preserve historical references and query reproducibility.

## Narrative Graph

Graph nodes refer to persistent characters, factions, places, institutions, events, stories and claims. Edges typed: participated-in, succeeded, employed-by, located-at, caused-by (only when supported by domain transition), related-to, interpreted-as, claimed-by. Do not mistake correlation for cause. Use event and relationship indexes rather than a separate graph DB initially. Queries return bounded timelines, biographies and organizational chronicles with stable ordering. Generate templated prose from structured facts; avoid hallucinated connections. Actor view filters events and links by knowledge, including indirect leakage through counts and labels. Developer/Legends views use explicit privileged context.

## Three experiences

- Campaign: subjective journal, reports, terminals, conversations and discovery-based guidance. Character knowledge limits access. No objective lie detectors.
- Observer: headless world run, pause/step/accelerate, privileged inspection clearly labeled as spoilers. Initial CLI observer suffices; later map and visual Go renderer/WebUI.
- Legends: searchable biographies, faction lineage, territorial timeline, institutional histories, event links, causality and conflicting claims. Explicit full-history/spoiler opt-in outside ordinary campaign permissions; read-only by default. Later historical map playback, exported chronicles and sharing. Initial CLI entity/history query and explicit objective view suffice. Do not ship privileged API to future untrusted multiplayer clients.

## Authored and emergent narrative

Data-driven story definitions have versioned ID, trigger predicates, event subscriptions, scope, role binding constraints, identity-bound vs substitutable roles, dialogue and objective state, allowed transitions, cooldown and cancellation policy. A deterministic director observes significant events and selects eligible opportunities in stable order. It may propose plausible events via validated commands; it may not override history, resurrect actors or arbitrarily grant control. Stories are not owned by the player. NPCs can accept/resolve opportunities; failure, withdrawal, independent completion or changed world state can expire or adapt a story. Distinguish an objective achieved by real system behavior from a reward script. For role-bound stories, rebind or adapt on incumbent replacement; for identity-bound stories, cancel or continue with historical consequences. Authored characters follow ordinary lifecycle rules.

Narrative presentation can prioritize notifications and group events without preventing them. Sleeping, travel, injury and character switches may lead to missed opportunities. Character and organizational reputation are observer-specific, potentially conflicting, evolving after death/collapse. Major events enter collective memories and may influence later decisions, culture and physical memorials; avoid moral stereotypes and fixed ideological bonuses. Personal stories emerge from job, relationships, ambition, ideology and life events. Faction stories reflect founding principles, actual conduct, institutions, reforms, splits and successors.

## Dialogue and AI

Use a deterministic provider for authored choices, topic/intent templates and NPC response decisions. Optional freeform input via local LLM is a bounded presentation/intent interpretation provider, not a truth source or state writer. It receives only scoped NPC facts and beliefs, relevant memories and allowed actions; no hidden developer data. Validate structured intent outputs, actor permissions, references and semantic constraints; fail closed to deterministic fallback on timeout, invalid data, missing model or contradiction. Record any accepted nondeterministic external intent and significant rendered output required for replay; do not rerun inference to reconstruct state. Optional llama.cpp-compatible service, downloadable or user-chosen models, external providers explicitly opted in; offline model-free play remains complete. Benchmark latency, RAM/VRAM, quality and consistency before selecting a specific model. No LLM dependency in M0.

## Endgame and historical continuation

Recognize dynamic occupation, resistance, conflict, regional authority, national crisis, independence/negotiation/defeat/fragmentation, transition and reconstruction phases from world state. Different regions and organizations may have different phases. Multiple national, organizational and personal definitions of success. Post-occupation play remains in the same campaign: constitutional charters, institutions, political disagreement, successor organizations, accountability, reconciliation, demographic return, material reconstruction, further conflict or stable peace. Abstract international polities and trade/diplomacy later. No unconditional forced climax or combat spawning in stable peace. End at selected milestone or continue; epilogue grounded in historical records, character goals and multiple perspectives. Export a reproducible successor scenario with parent lineage; previous characters remain eligible NPCs subject to life state. Long-term aging and future generations use ordinary rules.

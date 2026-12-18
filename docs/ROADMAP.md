# Development roadmap

Milestones are ordered by dependency and acceptance gates, not calendar estimates. M0 is the first Codex assignment; M1 and later require separate approval/tasks. Each adds working behavior and tests, not empty subsystems. Parallel engine work never blocks Godot.

| Gate | Objective | Demonstrable exit condition |
|---|---|---|
| M0 | Deterministic foundation and integration spike | Headless district evolves, history generation and Legends queries work, permissions/replay/save tests pass; minimal Godot state display if toolchain available |
| M1 | Playable physical sandbox | First/third-person movement, interactions, prototype fictional action encounter, persistent actor state and minimal noncombat alternative; same core state from CLI and Godot |
| M2 | District vertical slice | 0.25–1 km² provisional, ~100 NPCs (10–30 active), 3–5 factions, 5–15 institutions; work, join/leave, companion, leadership, action-heavy missions, independent control changes, visible local atmosphere, diegetic terminals |
| M3 | Organization and institutions | Charters, delegation, units, recruitment, appointments/elections, succession, coalition and split/collapse, regional institutions and permissions |
| M4 | Economy and logistics | Local stock/shipments, ledgers, labor/businesses/markets, production, utilities, property conversion, construction and service consequences |
| M5 | Physical world and vehicles | Chunk streaming, interiors, scalable NPC schedules/nav, active/abstract handoff, injuries/capture/succession, vehicle driving/component maintenance, persistent modular damage |
| M6 | Narrative and history | Authoring rules, adaptive story roles, missions resolved by NPCs, personal arcs, subjective journal, history/Legends WebUI, pre-campaign generation at useful scale, optional dialogue provider interface |
| M7 | Multi-region campaign | Hybrid world import/generation, authored occupation story arcs, larger simulation tiers, public information/news, regional variation, profiling and balancing |
| M8 | Post-revolution | Transition/constitutional frameworks, international abstractions, reconstruction, displaced populations, successor institutions, dynamic epilogue and campaign export |
| M9 | Production readiness | Accessibility, polish, content, save compatibility, distribution, mod tooling, profiling on target hardware |
| M10 | Optional multiplayer | Small co-op first, then organizational roles, then persistent sandbox; server authority, replication, security, balancing and tests |

M1 and M2 are intentionally early to protect the action-RPG identity. Economic and narrative depth should be developed through integrated slices rather than waiting until every subsystem is complete. Rearrange M3–M8 when dependencies warrant, with documented decisions.

## Parallel action development

The permanent action track runs alongside M3 society development. Foundry 01 is its separately launched industrial sandbox. A0–A2 cover the facility, a shared humanoid and physical interaction. A3 adds recorded exertion at the hall step drill and recovery at the courtyard bench. Later milestones cover encounters, NPC detail levels, modular damage and vehicles. [Action roadmap](ACTION_ROADMAP.md)

## M0 concrete boundaries

Implement 3 fictional organizations, 2–3 locations, 12–30 persistent people, 2–3 institutions. Seeded historical run 30–90 days, meaningful ordered events and a bounded repeatable observer CLI. A small autonomous daily routine includes membership/application or departure, employment/service or resource transaction, and territory/support evolution through abstract fictional scenario events. Demonstrate independent territorial controller and support; no actual combat simulation yet. One event-grounded mission/opportunity with autonomous resolution, two contradictory claims with restricted knowledge, an entity timeline and historical export/import or snapshot continuation. SQLite minimal persistence, versioned data, deterministic digest and replay. Godot bridge: run same sim core, display stable entities, step/observe, interact through one validated command, and change environment from state. Primitive geometry only. If native integration blocked, leave a documented working core, implement buildable adapter source where feasible, and report unverified checks rather than inventing success. No fake Godot game using a duplicate simulation.

No production graphics, realistic vehicles, full economy, full charters, tactical AI, full country, local LLM downloads, multiplayer, external mapping ingestion or Go engine edits in M0. Implement only seams genuinely needed by working features. Do not create a full empty crate hierarchy. If assignment runs into toolchain or time limits, prioritize complete core, tests, persistence and honest adapter status; report remaining acceptance gates explicitly.

## Development workflow

At each gate: inspect current repo, define measurable outcomes, implement a complete feature, verify invariants and run tests, document behavior/limitations, review results before expanding. Pin toolchains and preserve compatibility manifests. Use CLI fast-forward and deterministic seeds for balancing; later run Monte Carlo batches with fixed seed lists, measure failure distributions rather than asserting every scenario reaches the same victory. Maintain performance regressions and scenario fixtures. No estimates of delivery duration until workloads and assets are known.

## M0 foundation

M0 core, SQLite persistence, CLI/prehistory/replay and Linux Godot native integration are implemented. The acceptance evidence and remaining limits are in [M0_STATUS.md](M0_STATUS.md). The Godot gate is validated headlessly through the actual native library, a command round-trip and material changes; interactive feel and GPU performance are not established.

## M1 physical sandbox

The service yard supports first and third person traversal, collision, local stations, a warning-based automaton encounter, a side-console alternative and one persistent shared objective. Linux headless tests drive both routes with Godot inputs and replay a Godot-generated SQLite save through the Rust CLI. The project owner also verified the service yard on Godot for Windows.

## M2 first playable district loop

Velin now has a walkable block connecting the service yard and Canal Clinic. Players can brief at the clinic, use either existing encounter route, pick up a conserved parcel at the workshop loading bay, and physically return it to the clinic. The autonomous workshop courier can resolve the shortage without player intervention. Clinic service and its intake sign follow actual stock. SQLite retains the parcel, route, delivery credit and clinic state.

The project owner verified the clinic supply loop on Windows. The subsequent population pass brings new campaigns to 100 persistent people including Mira, with up to 16 presented on the street. Rotating clinic and workshop shifts affect production and service records. Older saves can continue with their original 12-person roster. The project owner verified the population pass on Windows. The wider district and more institutions remain part of M2.

## M2 paid workshop shifts

The workshop desk offers a daily shift with packing and checkout stations. Completed shifts add real workshop stock and transfer a wage from the finite workshop payroll. Players can keep a shift in progress across save and reload or cancel it at the desk. The same supplies are available to clinic logistics. The project owner verified the workshop shift on Windows.

## M2 clinic companion

Mira can invite the existing resident Neri Vale, ask her to wait or follow, and hand over or reclaim the clinic parcel. Both actors must reach the intake for a shared delivery. Neri takes time away from her clinical duties while accompanying Mira and returns to work after dismissal. The relationship, orders and parcel custody survive a reload.

The project owner also verified the clinic companion on Windows.

## M2 civic plaza and stewardship

A new walkable plaza adds public faction registry desks and the Civic Hall and Reserve as a third institution. Residents can join or leave each of the three organizations independently. A Civic Circle member who has completed a paid shift or helped deliver clinic supplies can request stewardship. Stewards can send real reserve stock to the clinic through the existing courier system and return the office when finished. The plaza displays public support independently of territorial control. The project owner verified the plaza and its civic route on Windows.

## M2 East Quay and water service

East Quay adds a connected waterfront block and two working institutions, the pump house and Market Cistern. Full repair, player standby and autonomous crew standby produce different daily service outcomes. The market consumes its own water stock and gains welfare when demand is met. There are now five institutions, 100 persistent people and three organizations in a fresh campaign. The current connected map remains smaller than the provisional M2 area goal.

## M2.5 district consolidation

The Service Yard now has a focused side terminal, two signaled encounter phases, an animated shared figure, and local dialogue with Neri. The consolidation also covers variable faction rosters, scenario-bound player identity, station reach and supply withdrawals. Linux native regression and timing commands are in [TESTING.md](TESTING.md). The project owner verified this increment on Windows after the asset import fix.


## M2 Freight Basin

The east end of the quay has a traversable freight basin. Marked gantry jumps and two walkway releases lead to the same freight lock. Each route is recorded, and the crew can reopen the basin on its own. Opening the link improves market welfare when water is available. The map is still below the provisional M2 area target.

## M2.6 action sandbox and visual identity

The first increment records local player control and protects that character’s political decisions while NPCs keep their autonomous affiliations. Windows and Linux CI run all seven Godot suites. The proposed reference location, faction presentation, and gameplay acceptance checks are in [the M2.6 assignment](M2_6_CODEX_PROMPT.md).

The Service Yard now has a textured relay bay, modular industrial fixtures, new automaton feedback and distinct service states. Faction styles are authored in scenario data and appear on the yard board and plaza registries.

Both Service Yard routes now converge on a physical cartridge pickup and installation. The side console and relay controls share actionable and read-only terminal pages. Rust records cartridge custody so the relay can verify the installer and preserve the object on reload. Existing Service Yard saves keep their original interaction at the relay.

The Service Yard reference slice covers a timed warning, an expanding fictional pulse wave, interruption, recovery, and a noncombat shutdown. Both routes converge at the relay and connect to the workshop and clinic. The relay bay instances Sculta-authored work lights alongside the reusable cartridge.

The project owner accepted the M2.6 Service Yard playtest at `805a908`. The larger M2 area target remains open. [Acceptance and verification](TESTING.md#m26-playable-service-yard-reference)

## Third review follow-up

The Industrial Workers’ Quarter is the second reference environment. Its first route connects a resident's home, an existing workshop shift and a project vote. Players enter from the west side of Civic Plaza. The assembly reuses the workbench and work light, and the homes share a new modular doorframe.

1. Grow the environment kit through repeated uses in working scenes. The workbench and supply crate are its first furniture props. Extend it with modular architecture, electronics, street and residential props, reusable human rigs, and environmental profiles. Verify camera clearance, readability and frame times in rendered playtests. [Asset conventions](ART_DIRECTION.md#scripted-prop-models)
2. Introduce item instances with exclusive custody, inventory and containers. Use real pickups and transfers to verify them. Extract interaction, carry, terminal application, encounter and audio components when a second working use can exercise each shared contract.
3. Give residents authored skills and personality, private beliefs and relationships, and significant memories. Connect these to deterministic choices about work and membership. Neri's first Rust-owned conversations use local service facts, current custody and shared delivery history. [Dialogue tests](TESTING.md#companion-dialogue)
4. Exercise charters, office eligibility, ranks and delegation through the quarter's organizations. Add succession and faction lifecycle changes through recorded commands and observable consequences. Keep the authenticated session boundary a separate dependency for future multiplayer.
5. Prepare longer histories by measuring journal costs and removing repeated work from transactions. The first change reuses committed journal storage during staging. Build the developer inspector on the same core queries as the CLI and Godot, beginning with world, character, organization, institution and history views before Legends, simulation controls and performance views. [Journal measurements](TESTING.md#journal-staging)

### Resident profiles and autonomous affiliations

Fresh Velin districts give six residents authored beliefs, civic engagement and fabrication skill, and publish platforms for the three factions. Profiled NPCs can join a faction whose platform matches their beliefs, resign over large disagreements, or keep their existing affiliations. The player's affiliations stay under player control. A staffed workshop gains one extra unit of daily production when a qualified fabricator is present. [Rules and verification](TESTING.md#velin-social-profiles)

### Developer inspector

The CLI can export a read-only offline HTML inspector from a SQLite campaign. It uses the core's developer snapshot and ordered event stream to show locations, characters, factions, institutions and searchable event history. Legends adds character biographies, organization chronicles and links to the recorded causes of events. The live loopback observer adds campaign stepping, pause, reseeding and journal metrics to the same views. [Inspector commands](../README.md)

### Workers’ Quarter assembly

Registered residents qualify through recorded workshop work. The player votes in person and eligible NPCs vote at closing. Quorum, tie-break and project cost come from the quarter fixture. The assembly vote can fund workshop lamps or meeting shelves from Civic Hall's reserve. The result changes the hall and survives replay. [Playtest](TESTING.md#industrial-workers-quarter)

### Shared inventory

The quarter's lending cabinet and private lockers use the same inventory commands to move individual cases between storage and a carrier. Both fixtures reuse Sculta-authored locker and case models. Existing mission cargo has its original rules and save format. [Inventory checks](TESTING.md#quarter-inventory)

### Residence schedules

Oren and Ivo have authored rest days. Their workshop participation, inspector activity and courtyard routes follow the same weekly schedule. The courtyard paths reuse the existing street actors within the district's 16-resident presentation budget. [Schedule checks](TESTING.md#quarter-residence-schedules)

### Quarter lending office

The Civic Circle charter gives a qualified resident a four-day appointment with authority over visitor access to the shared lending cabinet. An officeholder can delegate that authority to one qualified resident. The office and delegation terminals reuse the assembly's physical interaction. Term expiry resets cabinet access, and an eligible NPC can fill the vacancy on a later day. [Lending checks](TESTING.md#quarter-lending-office)

### Shared memories and courtyard conversations

Residents recall shared clinic deliveries, workshop crews and lending appointments from recorded events. Courtyard conversations reuse the district's pedestrian routes and the companion's local dialogue controls. The journal shows the controlled character's recent shared memories, and the lending terminal can suggest an eligible former deputy. [Relationship checks](TESTING.md#shared-memories)

### District atmosphere

Authored lighting and haze profiles blend across the quarter, quay, freight basin and adjoining district. The funded assembly lamps and active quay pump have local audio that follows their actual service state. The pump reuses the work light housing, and all three service sites use the same positional loop component. [Atmosphere checks](TESTING.md#district-atmosphere)

### Cooperative lifecycle

Qualified quarter residents can found, join or leave the Courtyard Co-op. The charter's public platform and the residents' existing beliefs determine autonomous enrollment. The co-op can continue after its founder leaves, and the final departure archives the organization under its original ID. The inspector shows its membership, platform, status and recorded transitions. [Cooperative checks](TESTING.md#cooperative-lifecycle)

### Shared characters and physical components

The Service Yard and Workers’ Quarter reuse local contact checks, terminal focus, multi-page applications and carried-item presentation. The cooperative registry has a separate charter page. The yard's fictional pulse encounter owns its own timing, effects and audio. The modular kit adds a counter terminal, public bench and rowhouse bed. The pawn, companion and pedestrians share a Blender-authored workwear rig with idle, walk, carry and jump animation. [Asset sources](../asset_sources/README.md)

### Public sentiment and resident aspirations

Visible clinic, quay and assembly outcomes move local public support in small recorded steps. Residents' temperament, aspirations and recent shared work inform affiliation decisions alongside their political beliefs. The inspector exposes these decisions through updated profiles and evidence links. [Rules and checks](TESTING.md#public-sentiment-and-live-observer)

### Quarter repair counter

The physical repair counter sells finite stock through the same inventory and credit rules as other item transfers. Its offer appears in the journal and reflects the fixture's merchant, price and actual remaining stock. Buyer and seller can later recall their transaction in a courtyard conversation. [Inventory checks](TESTING.md#quarter-inventory)

M3.1 introduces two charter-governed associations in Foundry. New Velin campaigns use versioned resident profiles, service attribution and inventory title. See the [cycle checklist](DEVELOPMENT_CYCLE.md).

M3.2 now exercises runtime chapter founding, concurrent elected and appointed offices, delegated permissions, and autonomous stock inspections. Version 3 social projections have an independent historical reconstruction check. The active action track brings measured condition and persistent material damage into Velin. [Implementation status and remaining acceptance checks](DEVELOPMENT_CYCLE.md#living-characters-cycle)

## M2.7 — Living Velin

Velin is the principal integrated campaign. Foundry 01 remains the independent development laboratory and Salt House remains a playable narrative action and presentation reference. These work packages can be reviewed independently and may overlap.

| Package | Scope | Status |
|---|---|---|
| M2.7A | Campaign consolidation and spatial foundations | Workshop route implemented for review |
| M2.7B | Reusable character appearances and population presentation | [Campaign integration ready for visual and movement review](POPULATION.md) |
| M2.7C | Connected buildings, rooms and interiors | [Three campaign buildings implemented. Human acceptance and hardware profiling open](BUILDINGS.md) |
| M2.7D | Living physical inhabitants and autonomous activities | [Technically complete and ready for owner acceptance. Human playtesting and RTX 4050 measurements open](INHABITANTS.md#technical-acceptance) |
| M2.7E | Narrative and action events within the ordinary campaign | [Integrated in Velin v6. Technical checks, measurements and open owner review](M2.7E.md) |
| M2.7F | Institutional, social and historical consequences | [Integrated in Velin v7. Technical verification and open human and hardware review](M2.7F.md) |
| M2.7G | Environmental presentation, atmosphere and sound | [Integrated in Velin v7. Route, recording, verification and open device checks](M2.7G.md) |
| M2.7H | Integrated acceptance, performance and playtesting | [Linux technical verification passed. Windows, device timing and human playtest open](M2.7H.md) |

[Ren V2](CHARACTER_FOUNDATION_V2.md) is provisionally approved for anatomy and skeleton. Keep the editable sources, rig, camera modes and documented limitations. Keep the fitted population keyed by persistent identity across representation and space changes. Preserve Beta Decay as the primary artistic reference. Real-world firearm appearance is a visual reference only for nonfunctional game assets.

[Campaign architecture and Salt House migration](LIVING_VELIN.md) · [Acceptance route](TESTING.md#living-velin)

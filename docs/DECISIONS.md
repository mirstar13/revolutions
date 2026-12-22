# Design decisions and assumptions

## Approved by the project owner

Phases 1–9 approved in discussion: near-future occupied fictional country, initially one region expandable to a country; hybrid authored/emergent story, player-selected ideology, optional neutral start and faction formation; complex internal politics and dynamic factions; first/third person, autonomous world, consequence-based capture/injury/death and character succession; multiple charters and affiliations, force-driven territorial control with independent influence/support dimensions; hybrid populations, persistent individuals, recruitment/departures, delegation, unique skills, local AI exploration; action-heavy hybrid combat but viable noncombat routes, detailed vehicles/maintenance, hybrid inventory, legal status, broad interiors and modular persistent destruction; all economic, infrastructure, institution and management recommendations; Godot primary, Rust engine-independent authoritative simulation, independent Go engine alternative, hybrid embedding/IPC with deterministic strategic replay; data-driven modding, future co-op then sandbox; Narrative Graph, dynamic missions and subjective knowledge; post-independence playable continuation, multiple definitions of success, constitutional/political evolution, second revolution, reconstruction, demographic history, abstract foreign countries, aging, epilogue and successor scenarios; Living History Engine with Dwarf Fortress inspiration. Dynamic visual atmosphere influenced by controller and actual public support, not a binary color filter.

## Proposed engineering decisions (not independently approved or benchmarked)

- Working title `Revolution` and `industrial_district` scenario are placeholders. Names, exact country, chronology, authored story, geography and art assets are still open.
- Prehistory generation using the same strategic rules, explicit Observer and spoiler-enabled Legends mode, and deterministic retries are an interpretation of the Dwarf Fortress direction. Treat as extensible implementation, not a claim that the owner selected exact mechanics.
- M0 fixture sizes, 30–90 day history, milestone sequencing, initial CLI command names, specific data schema, tick quantum and event order are proposed implementation defaults. Record actual selections and justify any deviation. First playable district targets are later, not M0.
- Rust stable and compatible Godot 4/godot-rust versions to be pinned after checking available toolchain. Standalone ECS to be evaluated; no mandatory ECS dependency. SQLite and serialized snapshots baseline, concrete codec/hash/RNG implementation selected with tests. No actual network protocol chosen.
- Default gameplay emphasis 35% action, 20% each narrative and exploration, 10% each organization/strategy and 5% survival is a provisional design balance, not a validated requirement. Physics, language model choices, hardware budgets, geographic extent and multiplayer policies require prototypes and profiling.
- No repository creation, code implementation, dependency installation or game testing has occurred in preparing these documents. Prior Go review is static only. This package is a design/implementation handoff, not proof of feasibility or a playable game.

When a proposed choice conflicts with approved design, preserve approved design and document the limitation or ask for approval in the appropriate development discussion. A small scoped implementation can defer features without deleting them from the long-term vision.

## Implemented M0 decisions — 2026-12-08

- Rust 1.100.1, edition 2024; Godot 4.7.2 and godot-rust 0.5.6 with minimal generated API 4.7. The core/CLI have no native-engine dependency. SQLite uses rusqlite 0.43.0 bundled compilation, removing a system-header prerequisite. Serde/TOML define versioned content/snapshots; SHA-256 hashes canonical ordered JSON. Clap provides CLI parsing. These dependencies each serve implemented behavior; Cargo.lock pins the complete graph.
- Four useful boundaries: core, SQLite adapter, CLI, native Godot adapter. No ECS, generic protocol, network listener or framework hierarchy. Snapshot schema 1 and rules `m0-daily-1-splitmix64` are rejected on mismatch; no destructive migration.
- One strategic tick is one day. Order within a day: authored transit delay and scheduled arrivals; staffed workshop production and clinic consumption/service; seeded membership decisions in person-ID order; authored day-10 control changes in location-ID order; need-based opportunity evaluation and delegated dispatch. External commands execute at the current completed tick in accepted order. IDs provide stable intra-tick order. Shipments arrive at a future tick, never by immediate inventory teleportation.
- SplitMix64 v1 uses explicit wrapping arithmetic only for the specified PRNG; quantities, clocks and allocators use checked arithmetic. State maps and history indexes use BTreeMap/BTreeSet, vectors have specified insertion order, and content entity arrays are sorted by ID at initialization. Simulation time does not use a clock or frame delta. Canonical state is serde compact JSON in schema-v1 struct field order with ordered map/set entries, including seed, RNG, genesis content, accepted log and events. SHA-256 is not a hash of database bytes. Replay equality is stronger than digest equality: the full world and ordered events must match. Only this Linux host has been tested.
- Commands run against a staged world and publish only after validation. Bounded advancement is also atomic. The scheduler screens ineligible officeholder resignations; unexpected gateway errors propagate. Invalid external actions consume neither command IDs nor randomness. RNG draws for autonomous intent selection are part of the ordered simulation, not effects of rejected external commands.
- The 12-person fixture has 3 support slots plus neutral, explicitly requiring organization IDs 1–3. This is an M0 content-format limit, not a faction/ideology taxonomy. Affiliation sets allow multiple memberships independently of employment. Officers must be active employees and members of their institution's operator; appointment delegates that office. Characters and controllers are separate typed API concepts. The local adapter is trusted, not remote authentication.
- Workshop production is a declared material source (unmodeled upstream inputs); clinic service is a declared sink. Initial stock + cumulative production = institutional stock + in-transit stock + cumulative consumption. Money has no issuance/sink in M0: person accounts transfer only between active co-located actors, with ordered events as the minimal ledger. No wages/markets are claimed. Supplies retain institutional owner/location and move through timed shipment reservations. A common-owner officer authorizes delivery. Delegated logistics continues after the one-time clinic opportunity completes, with no synthetic reward.
- The fictional delayed consignment is an actual shipment whose arrival is postponed, with an objective seeded reason. Public and courier-only claims about that same event contradict each other. Only the witness and developer capability see its objective event. Claims retain provenance internally; actor read models do not expose hidden event links/IDs, truth flags or hidden counts. Institutional inventories, affiliations and geographic support are public M0 scenario data; balances are actor-private. The future authored successor-controller setting is not included in actor snapshots.
- Locations nest under district 1; ownership/operator/property identity are separate from physical control. Support does not change just because the controller changes. Welfare changes through actual supply-backed clinic service (and unmet need), independently driving the Godot clinic material. Community support and controller banner use independent presentation signals.
- Persistence is a transactional snapshot plus ordered event/command indexes in SQLite. Metadata stores schema, content hash and canonical state digest. Loads validate domain references, allocators, history/command indexes, checksums and conservation, using a consistent read transaction. Unknown versions and unrelated/corrupt existing databases are not overwritten. A deliberate SQL trigger failure proves old snapshot/index contents survive a failed save. Snapshot continuation satisfies M0 export/import requirements; successor-scenario export and migrations are deferred.
- Godot uses the same embedded original fixture and Rust world, one actor-filtered batched JSON read model, and validated command methods. Original box geometry and stable-ID labels are presentation only. The accessible overlay is the M0 terminal equivalent; an in-world terminal mesh, first/third-person movement and combat remain M1+. All native unsafe code is the required godot-rust ExtensionLibrary declaration, with its safety contract documented.
- Godot 4.7.2/godot-rust 0.5.6 aborts (134) when loading this extension for the first time in the headless filesystem scan. Registering the extension in generated `.godot/extension_list.cfg` before import loads it at process startup and passes on a clean cache. `tools/prepare-godot.py` implements that local setup while preserving existing entries; it does not change engine verification or conceal import errors. Interactive quality and Windows remain unverified.

## M1 physical sandbox

- The service yard is an optional versioned scenario extension. A scenario and snapshot without the extension retain their previous serialization and digests. The same SQLite adapter stores either format. The existing observer defaults remain compatible with M0 saves.
- Godot owns capsule motion, gravity, collision, camera, contact timing and line of sight. A local adapter records accepted actions with centimetre-quantized ground positions through the existing character-bound command path. Rust checks site membership, proximity, encounter progression and condition. This is a trusted local input boundary. Replay applies the recorded commands and does not rerun active physics.
- The fictional automaton has one warning ring and a close-range pulse interaction. Its console provides a complete noncombat path that leaves its integrity intact. Both routes enable the same gate and relay. The route and resolution are persistent. Condition and its history events are visible to the affected actor and the developer.
- The yard save retains strategic and encounter outcomes. Loading and knockdown recovery place the pawn at the entrance. The presentation restarts windup and cooldown and does not store each frame.

## M2 clinic loop

- The district layout is optional and versioned. It binds a clinic intake and workshop loading bay to the existing district and yard. M0/M1 snapshots without the layout keep their existing wire format and digests. Godot keeps a separate SQLite slot for M2, and the M1 mode still opens its original save.
- The opening shortage is an actual clinic inventory deficit. The parcel moves from workshop stock to an actor's custody and then to clinic stock. The first real arrival resolves the original opportunity using the ordinary history index. If the courier relieves the shortage first, a parcel already collected remains deliverable as additional stock without changing the original credit. Idle simulation dispatches through the same workshop officer and shipment path as before.
- The clinic and street share the yard's physical map. Godot validates collision and interaction visibility. The Rust gateway checks the sampled position, actor and condition, briefing, gate route and stock. The district clock requests strategic days independently of physics frames. Saved state records the ordered consequences, and loads resume at the entrance. The clinic sign shows current availability and supply quantity from the existing stock model.

## M2 population and street routines

- The optional neighborhood fixture adds IDs 13–100 to the existing district roster. Older snapshots omit both the neighborhood layout and shift offsets, so they retain their original roster and replay digest. There is no save migration.
- A strategic day determines rotating clinic and workshop shifts. The scheduler uses the same attendance for the public neighborhood view and for actual daily work records. Market, canal and home routines also use the strategic day. The authored clinic and workshop crews retain their existing schedules.
- Rust projects a rotating subset of up to 16 residents with stable IDs and layout paths. Godot maintains those visual identities across snapshots and walks them locally. Street actors have no physical collisions or persistent animation positions. The rest of the roster remains authoritative in Rust. Render visibility never determines eligibility or simulation outcomes.
- Autonomous commands share the staged transaction for the requested advance. Their validation and effects still use the same command implementation, and any error discards the full advance. This avoids cloning the entire world for each of the 100 residents' potential decisions.

## M2 workshop shifts

- An optional versioned workshop layout adds a desk, a packing bench, a batch size and a financed wage. Earlier scenarios and saves omit the layout and ledger, retain their digest, and open without the new stations.
- The workshop offers one completed paid shift per strategic day. Workers reserve at the desk, pack at the bench, and complete or cancel at the desk. A pending order carries no stock or wages. Checkout transfers the wage from workshop payroll and posts declared production into the existing workshop inventory in one transaction. Normal production and courier dispatch continue independently.
- Shift history links the reservation, packing and checkout. Snapshot validation reconstructs the shift ledger from these events and rejects an attempt to restore a previously paid batch as pending. Person balances plus remaining payroll are conserved.

## M2 clinic companion

- The optional companion fixture refers to existing resident ID 7. The street view omits her duplicate routine marker. While in the party she is counted as accompanying and leaves the clinic attendance list. Older scenarios omit the fixture and retain their replay digests.
- The core records companionship orders, wait anchors and custody changes in ordered history. One existing parcel changes holder at a handoff, and intake requires both sampled positions for a shared delivery. No new stock is produced by a handoff. A companion carrying the parcel must return or deliver it before dismissal.
- The local Godot follower walks through collision-resolved player steps and avoids the active automaton's warning area. A waiting companion keeps the last sampled ground position. On load a following companion joins the player at the entrance. The physics path itself is transient and is not part of strategic replay.

## M2 civic plaza and stewardship

- The optional plaza fixture adds a nested location, the Civic Hall and Reserve, and three physical membership desks. It appoints the existing resident Vera Branik as the founding convenor. Older saves omit the plaza and keep their original geography, institutions and replay digests.
- The existing membership rules apply at the desks. A Civic Circle member without another job who has completed a workshop shift or helped deliver the clinic parcel qualifies for temporary stewardship. The convenor judges eligibility through those rules. The temporary assignment updates both the civic office and its holder's employment. Returning the office clears the assignment. Officeholders must keep the institution's affiliation until the transfer is complete.
- Stewardship authorizes a specific shipment out of Civic Hall's own finite stock when the clinic needs supplies and no shipment is in flight. The regular workshop courier carries it through the existing shipment pipeline. Arrival can resolve the shortage with distinct civic reserve credit. No special stock transfer, ownership change or territorial authority follows from holding the office. The hall displays the current territorial controller and separate popular support for the Civic Circle.

## M2 East Quay

- The optional quay fixture adds the pump house and Market Cistern as two institutions with a shared local water service. It assigns two existing residents to oversee them. Older campaigns retain their original roster, institutions and map.
- Workshop supplies and water are separate inventory kinds. Daily pumping creates water, a local pipe transfers it between the two stores, and delivery to the market consumes it. Storage and pipe limits bound each step. The service ledger and market welfare are checked against ordered history during restore.
- One physical spare has an exclusive holder until returned or installed. Preparing both standby signals lets a player start limited service. The crew can start standby without reclaiming a spare in someone else's custody. A full upgrade remains possible after either standby route.

## M2.5 consolidation

- World and scenario snapshots retain the original four-value encoding for support keyed by IDs 1, 2 and 3. Other rosters serialize explicit faction keys and neutral support. Queries always expose the keyed model. Sorted organization IDs preserve deterministic selection and old Velin RNG consumption. Local session commands and actor views share the scenario's protagonist binding.
- Clinic and workshop layouts accept an optional `contact = { radius_cm = 180 }`. Omission means the original 210 cm radius. The same range drives Rust validation and Godot prompts. Supply withdrawals from a workshop or civic reserve debit their source before staged parcel or shipment custody is committed.
- Keep staged world copies for the measured district workload. A 60-day, 100-person history increased transaction times, with the three median measurements still below 0.3 ms on the reference run. Measure longer campaigns before changing rollback.
- The workshop roster currently assigns whole-day shifts from a seven-day rotation. An opening hour would need ordered shift-start and shift-end events and a rule for a worker arriving mid-shift. Current production consumes one daily staffing decision. Keep the existing logical day until a playable schedule depends on within-day arrival.

- M2.5 added imported audio and textures. The regular launch requires Godot's import cache after a clean checkout or an asset update. The prepare script registers the extension and completes the headless import before launch. CI exercises this path on Linux and Windows.


## M2 Freight Basin

- The basin is optional East Quay content. Earlier saves keep their original layout and welfare rules. The two releases, completion route and crew opening use existing waterfront commands and the public history. That history reconstructs the deck and validates the daily welfare effect.
- Godot owns jumping, collisions and fall recovery. The core validates the actor and a sampled contact at each enabled station. The route records whether both releases were set when the east lock opened. The continuous deck stays down after access opens, and followers wait at the near bank while the gaps are exposed.

## M2.6 local player ownership

- The first local control assignment is a recorded `BindPlayer` command. It starts at tick zero in a new Godot campaign and at the loaded tick for an older campaign. Replay runs the original autonomous rules until the recorded assignment. Observer campaigns continue to run every active resident autonomously. Opening an existing campaign binds its protagonist in memory, and saving commits the binding along with later commands.
- The controlled character is excluded from daily affiliation decisions. The trusted core command can reassign local control to another active character. The former character then resumes the daily affiliation routine. Godot uses the saved binding for commands and actor views.
- Reassignment changes the local binding. Funds, item custody, affiliations and offices stay with the character IDs recorded in the simulation. The playable succession flow and authenticated remote sessions remain future work.

## M2.6 faction profiles and relay bay

- A faction can declare an RGB color and a short emblem in `Organization.appearance`. Saves from earlier content omit the field and retain their original canonical bytes. The renderer uses neutral styling when a profile is absent. Official signage takes its identity from territorial control. The local support board takes its share from public support and resolves ties in deterministic order.
- The relay bay uses the current Rust service flag for its sign, lights and audio. Decorative assemblies share surfaces and retain the established movement collision shapes, contact points and consequences.

## M2.6 relay cartridge and yard terminals

- The relay cartridge is a single object with an authored rack contact. Fresh yard layouts require its holder to confirm installation at the relay. The accepted action releases workshop supplies through the established service rules. Layouts without a rack retain the direct relay interaction and replay with their original canonical data.
- The side console and relay reuse a focus camera and two terminal pages. Navigation and cancellation are local presentation actions. Rust validates pickup, return and installation and reconstructs custody from recorded yard interactions.
- The civic sign uses the explicit controller identity when the native snapshot supplies it. With an earlier adapter it uses the public controller name already carried by that snapshot.

## M2.6 Service Yard encounter phases

- Godot owns the pulse timing, animated rings, and crossing sample. The wave can pass a jumping pawn without injury. A validated pulse during the warning interrupts the charge. A grounded wave contact goes through the existing Rust injury command. Saves retain the outcomes and reload at the entrance with fresh timing.
- The relay work light uses a Sculta housing and a Godot luminous strip. The same housing appears in three positions. Light color and ambience continue to follow the saved relay state.

## Journal staging

- Commands and bounded advances stage mutable world state and reuse the committed event, claim, accepted command and history index storage. A failed stage removes the appended suffix and restores the original journal. Successful stages still run full validation. Canonical serialization, the SQLite format and replay ordering are unchanged.

## Velin social profiles

- Social profiles are optional versioned scenario content. Actors see their own beliefs, skill and civic engagement. Public faction platforms appear in all views, and developer inspection can read every profile. Saves retain the exact profile content used for replay. Older campaigns with no profiles use their original affiliation rules and production.
- At the existing seven-day review, a profiled NPC compares their beliefs to each faction's public positions. Alignment is 100 minus the integer mean absolute distance. A profile's engagement reduces the joining threshold from 70 to as low as 20. Negative alignment permits resignation subject to officeholder eligibility. The NPC submits the strongest eligible intent through the ordinary command gateway. Equal scores favor the lower organization ID. Current player control continues to exclude the character from affiliation scheduling.
- A configured fabrication bonus pays out as declared production when a sufficiently skilled worker is present. One qualifying worker is sufficient and additional qualifying workers do not stack the bonus. The player can still take the existing paid shift at the workshop stations.

## Workers’ Quarter assembly

- An optional, versioned quarter layout attaches three residences and one assembly to Civic Plaza. Player views show the player's own residence assignment. Earlier campaigns omit the quarter and keep the original plaza boundary.
- Residents qualify with an actual production or paid shift event that names them. NPC residents use the same ballot command at closing, and choose a project using their civic engagement. The local player votes at the nearby proposal station. The authored charter sets the closing day, quorum, tie-break and material cost.
- Each private ballot links to the qualifying work event. The public decision records counts and project funding. A funded project debits actual civic reserve supplies and records their consumption. On reload, validation reconstructs the tally, decision and reserve balance from the journal. Godot places the project fixtures from that result.

## Shared inventory

- An optional inventory layout defines stable item and cabinet IDs, an initial container per item, a use radius and cabinet access. Each item occupies exactly one cabinet slot or one character's carry slot. Cabinet access and item custody are distinct. Actor views omit the contents of inaccessible lockers. The initial inventory supports single-case carrying and cabinets with one or two slots.
- The Godot adapter supplies local contact through the existing character-bound command path. On load, Rust matches each inventory event to its accepted transfer, reconstructs the custody map and checks equality against the saved placements. Mission parcel, relay and pump custody keep their existing formats. Campaigns without inventory content omit the custody map from their snapshots.

## Quarter residence schedules

- Residences can author rest days on the existing seven-day calendar. The same schedule excludes residents from routine workshop production and places them on their courtyard path. The path is public local activity. Residence assignments are still scoped to the resident and the developer view. Earlier layouts omit the weekly rest days and replay under their original attendance rules.
- Courtyard walkers count toward the existing street presentation budget. The frontend updates their stable person IDs using the shared pedestrian scene. A controlled character has no duplicate pedestrian representation.

## Quarter lending office

- An optional charter binds the public office to an organization, two contact stations and one residents-only cabinet. Qualification requires a registered residence and a recorded workshop contribution. Employment and faction membership follow their existing rules. The player can volunteer in person while the office is vacant. From the first scheduled appointment day, qualified NPCs fill vacancies in stable person-ID order starting after the previous holder. Term expiry provides a vacancy day for in-person volunteers.
- The holder can appoint or revoke one deputy who meets the same qualifications. Both can change visitor access to the cabinet during the term. Expiry removes the deputy and restores residents-only borrowing. An item in a visitor's hands can always be returned to the cabinet that issued it, subject to range and capacity checks.
- Appointment, delegation, access changes and expiry enter the ordinary history. Restore validates the qualifying events, term and inventory together in event order, so a transfer is checked under the access rule that existed when it happened. Earlier campaigns omit the charter and preserve their original cabinet rules.

## Shared memories

- Rust derives shared memories from each participant's existing history index. Workshop production, joint parcel delivery, and lending appointment events record the participants. A memory requires both people to have access to the event. The actor journal displays at most six recent entries, with the most recent occurrence per peer and experience. A former deputy remains eligible for a new appointment under the usual charter rules. The terminal suggests the holder's most recent eligible former deputy before other candidates.
- Courtyard dialogue checks the scheduled resident and their current path, along with the submitted position and reach. Godot checks line of sight. Dialogue and memories read the restored journal directly. They leave the campaign clock, state and replay stream intact.

## District atmosphere

- Godot selects an authored sky color, daylight, ambient light and haze profile from the loaded area at the pawn's position. The original district light is the base profile. The blend completes over 0.65 seconds and can resume from its current values when crossing another boundary.
- The assembly's lamp project and the quay pump mode drive local fixtures and positional audio through the existing Rust views. The relay, assembly and pump share loop and fade handling. Removing an area releases its loop. Saved campaigns retain their existing formats. A load restores the lights and sound from the recorded project and service state.

## Cooperative lifecycle

- The optional charter reserves the co-op's identity, public platform and registry contact. A resident with a recorded workshop contribution can found it or join an active one. Founding inserts a real organization and zero support shares while retaining the current distribution of support. The registry governs the co-op's membership. Employment, institutional authority and territorial control follow their existing rules.
- After daily production, the eligible NPC with the lowest stable ID can enroll if their beliefs meet the charter's alignment threshold. They can found a vacant co-op from the charter's founding day. Player-controlled residents make their own decisions. The last member's departure records dissolution. The retained identity keeps earlier history references valid and prevents reuse.
- Restore reconstructs the co-op's lifecycle and membership from the accepted registry commands, their location and their recorded work evidence. Campaigns that predate the optional charter keep their original organization roster and replay rules.

## Developer Legends

- The offline inspector exports event IDs from the core's existing person and organization history indexes. Each event body appears once in the report. Legends pages combine the current developer snapshot with a newest-first view of those recorded events. Key events are a display filter, and the full timeline remains available.
- Direct links use stable person, organization and event IDs. Expanding an event exposes only the causal links recorded by the simulation. The read-only developer report includes spoilers and works for earlier campaigns through their existing history indexes.

## Review batch simulation and presentation

- Optional public sentiment rules transfer basis points between neutral support and the organization responsible for visible clinic care, market water service or a funded assembly project. The source share caps each shift. Each recorded shift points to its actual outcome. Restore reconstructs support from those outcomes, and territorial authority continues to follow the campaign's control rules.
- Authored caution affects the threshold for joining a faction. Aspirations and recent shared experience with current members contribute to joining utility. Profiles without optional traits and aspirations preserve their original utility. Player control still reserves affiliation choices to the player.
- A sale fixture uses the same item placements and contact validation as lending. Payment transfers existing credits to the recorded merchant in the same transaction that moves the item. Buyer and seller can view the sale. Public stock and prices remain readable as the counter sells out.
- The live observer binds a loopback port and loads a separate in-memory world. Step and reseed use Rust's campaign APIs. The original SQLite save remains the source for each session. The memory reading covers the primary event and accepted-input vector buffers. The network-facing authorization model remains a future multiplayer dependency.

The content embedded in each campaign selects its social, service attribution and commerce rules. Version 2 records the institution operator at delivery in the service event and uses that record for later political credit. Personal title changes on purchase. Storage and borrowing preserve title. Old rules and their digest fixtures remain available.

Foundry's local spatial layout gives encounter and custody contacts a stable district, building and room frame in centimetres. Authored rooms have disjoint bounds. Inventory transfer validates both room contact and the acting character's district. Equipment issued to a persistent character occupies an explicit item place. Issuing a Foundry emitter leaves title with Foundry Operations and preserves the actor’s carrying capacity. A camera switch only changes its presentation.

## M2.7A shared campaign

Use the engine-independent compiled Velin recipe for new games and the embedded Scenario for restore and replay. Keep the existing World, actor-bound adapter and SQLite transaction. A lazy Godot autoload retains only the ordinary bridge. Independent regression campaigns must now end explicitly. Use existing LocationId plus local space identity, recording crossings in the accepted input stream and verifying presence against restricted crossing events. See [Living Velin](LIVING_VELIN.md).

## M2.7B appearance projection

The immutable Velin 3 manifest selects appearance recipe 1. Its input is already present in historical saves. Keep this recipe, its asset identifiers and the seed-42 wardrobe fixture frozen. A future generator needs explicit version dispatch and continued support for existing content. Mutable clothing would require explicit authoritative changes and replay coverage. Physical activation, animation, mesh reduction and camera switches remain local. See [population review](POPULATION.md).

## M2.7C local volumes

Keep one presented indoor floor at a time. This bounds scene construction, preserves the existing street and permits several rooms and a real stair run on one floor. No per-frame transform enters the journal. X confirms the spatial change after approaching a threshold. A named landing height disambiguates the bottom and top in presentation. Rust still trusts local physics for height and validates the submitted X/Z contact, identity, source and destination. Occupancy is at floor or suite granularity. Current content is v4. Old scenarios retain their embedded layouts and accepted input rules.

## M2.7D · One activity owner per interval

Velin v5 adds a district clock to the existing World. The CLI and the native adapter construct the same campaign. An active floor submits one validated observation batch every three game seconds. Off-screen travel, journal waits and unobserved days use the same Rust tasks. Only the day settlement credits production and service for employee attendance. The separate posted job retains its original wage and completion rules.

A resident reserves one named position by holding the active task. A suspension frees that position and retains unfinished work. A resumed task must reclaim it. Godot can propose physical movement and contact outcomes. Rust determines access, eligibility, reassignment, custody and completion. Accepted contact batches are replay inputs. Outcomes needed for character history have their own restricted events.

Bind transfer of control and credit exchanges to the participants’ actual rooms. The core records any additional resident room evidence on the accepted input, checks historical interactions against it, and regenerates it during independent replay. Preserve complete journal checks at commit and full replay at v5 import and export. See [the review](INHABITANTS.md) for costs and the proposal for future validation.

Keep one mounted floor and one collision grid. Reuse the wardrobe at all three visual detail levels. Compatible sections share a skinned mesh per material. Grip morphs and first-person visibility remain separate. This keeps the character recipe and art editable without multiplying submissions per garment.

## M2.7E · One district session at the loading slip

Keep V1–V5 reproducible. V6 appends one assigned site to the V4 building layout, pins the same 80-interval resident cadence in its own plan and includes only the two people and two inventory items needed by the shift. The old Ren Vale reference remains a development launch. The campaign uses Mira’s existing controller, wardrobe, account and condition. An explicit wait order keeps Neri and any parcel in her care on the quay.

Use the normal actor-bound command stream for the notice, slip crossing, issue, patrol result, fixture damage and release. A Begin receipt moves custody and starts the shift atomically. Restrict reading to the reader and local incident observations to the participants, including the seal record. Loading a prior edition clears the new presentation. Political reactions remain separate work.

The pump floor is a streamed interior. While it is unloaded there is no tactical advancement. The district still schedules and settles work. An unresolved patrol resumes from its authored post and an accepted escape resumes with Mara safe. [Restoration details](LIVING_VELIN.md#restoration-contract)

## M2.7F · Written accounts and civic review

[Velin v7](M2.7F.md) reuses the V6 roster, spaces, inventory and shift. Only a terminal intervention can start a review. The restricted event records the curfew mandate in force. The two assigned people remember their own involvement with Mira. Their accounts differ, and each writer shares only their own statement with the staffed Hall.

Use the existing steward and office history. Neither testimony nor control of Mira gives her jurisdiction over her own case. A change of steward grants no access to the prior holder’s private correspondence. Wait for an eligible recipient to return. The intervenor may volunteer a corroborating statement during review at the actual Hall terminal. It is private and cannot displace either assigned return. The material outcome is a recorded assignment and formal case closure. An unresolved access finding leaves the worker inside. Neither finding orders repairs, changes custody, pays a reward or consumes reserve stock.

Keep local opinion separate from control and office ownership. A single limited publication can move the mandate holder’s support to neutral at the plaza. Rereading the notice has no side effects. An individual's private assessment contributes to the same bounded political evidence and scheduled affiliation review used elsewhere. Keep the public decision, private evidence and objective incident separately inspectable.

## M2.7G · Public signals and local sound

In [the v7 presentation](M2.7G.md) the street headline, service windows and assembly lights use the existing actor projection. A close reader renders the permitted page at viewport resolution. Leaving the reader clears the private preview. Only Mira’s own journal can retain her filed receipt. A successful load replaces transient guidance along with the projected state.

Scene ownership also governs sound. Rooms own their loops, the street releases playback while hidden, and the listener can change cameras without creating another set. Interaction cues follow an accepted change. Restoring a snapshot sets the service level directly without replaying the action. None of these presentation choices creates an event in the Rust campaign.

## M2.7H · Separate route correctness, first draws and owner play

Keep the native v7 campaign and its save format. The integrated walk extends existing input tests and uses private temporary checkpoints. Normal incident review writes four checkpoints. Timing explicitly skips their writes while retaining the markers. Keep stills, movies and listening outside timing runs.

[Review evidence](M2.7H.md) pairs each fresh process with a second visit to the same doors. Report synchronous input, core, mount, physics and renderer callback spans with their nesting intact. Preserve the full day’s initial upstairs interval in the ordinary sample. A long draw callback span alone cannot justify changing gameplay, residency, caching or render quality. Keep hardware timing and player acceptance separate from software rendering.

## M2.8A · Physical continuity in playable spaces

All accessible buildings and floors in new gameplay must connect physically. Open thresholds admit ordinary movement. A latch, access check or job offer may need interaction. Interaction must never move the player. Keep the pawn, aim, motion, selected camera, objects, actors, sight and sound continuous on both sides. Danger and pursuit persist across the opening. Loading screens, fades, forced cuts, hidden teleports, mirrored substitutes, input locks, automatic respawns and hard scene swaps cannot disguise travel. Background streaming, culling and simulation detail changes are allowed if these invariants hold.

Velin v8 locates rooms and apertures in district centimetres. The active frontend resolves collisions and observes a directed sweep. Rust checks the aperture, source and permissions, derives the other side and journals the accepted contact. Historical layouts retain their own commands and digests.

For player-facing changes keep a reviewable recording from the normal cameras. A replay can prove the ledger agrees while a wall still hides the street. Check the actual frames for motion, sight, physical contact and lighting, and state what audio or human testing remains.

## M2.8B.1 · Mira's appearance in Velin v8

An appearance recipe can describe more than one person. At startup and restore the frontend selects the dedicated cut only for actor 1 in Velin v8. The wardrobe caches its parts separately while keeping RenV2, both Grip hands and the boots. This preserves historical presentation and lets the studio verify the same resources as the live pawn. See [Mira's review](M2.8B1.md).

## M2.8B.1.1 · Mira's two hand poses

Mira now has her own hands on the same skeleton. The stock and case need different thumb positions, so the wardrobe restores Grip or Cradle at all three detail levels. The visual pose follows the moving prop, including its lag. Moving the prop to fit a fixed reach would change play. The controls, shared hand bank and campaign selector stay intact. See [the contact checks and remaining limits](M2.8B1.1.md).

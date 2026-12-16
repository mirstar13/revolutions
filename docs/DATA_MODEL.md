# Data model — logical contracts

These are conceptual entities, not a request for empty Rust structs for every future feature. Implement the subset needed for each milestone; record schema evolution. Use typed instance IDs and separate definition IDs, stable across saves. Lifecycle status and event references persist for historical entities. IDs generated deterministically within world namespace; explicit import/merge remapping if future campaigns require it. Display labels are not keys.

| Entity | Core fields and relationships |
|---|---|
| Campaign | schema/rules/content version, world namespace, seed/RNG, calendar/tick, difficulty, allocator, parent scenario provenance |
| Character | ID, identity/background, age, lifecycle, residence/location, employment, membership refs, skills/traits, beliefs, needs, relationships, memories, ambitions, legal status |
| Controller | session/controller ID, eligible playable roster, active character, capability; separate from character |
| Organization | ID, identity, capabilities, public/private objectives, ideology, charter, units, offices, assets, reputation, lifecycle |
| Charter | authority/voting/selection rules, amendment rules, membership restrictions, office scopes |
| Unit / Office | parent org/unit, role, duties, scope, appointment and authority, incumbent |
| Affiliation | person/organization, type, status, start/end, visibility, eligibility, historical provenance |
| Relationship | typed directional endpoints, trust/respect/affection/etc or organizational relation metrics, effective interval |
| Location | ID, type, parent, spatial reference, controller/contested, influence/support, condition, aggregate population, environment inputs |
| Population group | location, count, cohort attributes, support/needs/employment aggregates, linkage policy for materialized people |
| Property / room | geographic ref, owner/lease, condition, access, equipment, occupants, utility edges, institution assignment |
| Institution | capability/service type, owner/operator, facilities, staff/roles, funds, supply, service capacity, regulations, lifecycle |
| Item / stack / container | definition, instance or aggregate quantity, owner, location/container, condition, mass/volume/capacity |
| Account / transaction | owner, balance, currency, ledger postings, tick and provenance |
| Shipment | source/destination, stock reserved/in-transit, arrival schedule, status |
| Utility node / edge | network kind, supply/demand/capacity, connection state and location |
| Vehicle | ownership, current location, assignment, components, fuel, cargo, history |
| Project | facility/organization, responsible actor, required resources, status, actual progress |
| Claim | assertion, source, subject, created/received tick, confidence, provenance, permissions, corroboration |
| Knowledge relation | observer, claim/fact reference, learned tick, visibility and confidence |
| Command | ID, tick/order, actor/controller, payload, validated result or rejection |
| Event | ID, logical tick/order, type, participants and roles, location, payload, cause refs, visibility |
| Memory | character, event/claim ref, emotional impact, decay rule, permanence |
| Story definition / instance | content ID, triggers, role bindings, state, objectives, resolution/cooldown, historical refs |
| History link | typed source/target, causal/correlated/claimed type, provenance |
| Foreign polity | abstract government, trade, diplomacy, objectives and historical relationships |

## Important distinctions

- `Location.controller` is not owner of every property, employer of every person, popular majority or legitimacy. Support can include neutral and undecided. Administrative institution and physical controller can differ.
- A hospital is an institution; the hospital building is a property. A business can be an organization operating one or more service institutions. A faction can be a coalition member without losing identity. Define lifecycle constraints, not inheritance trees.
- Employment, political sympathy, membership, office, rank and operational duty are distinct relationships with effective dates. Do not put an exclusive `faction_id` on Character as the sole affiliation mechanism.
- `Claim` is not `Event`. An actor may know a report about an event without knowing the event payload or even whether it happened. Objective history is not automatically public.
- Physical instance IDs (nodes) are ephemeral and mapped to persistent entity IDs. A property or character unloaded by Godot remains in world state.
- Explicit `Unknown`, `None`, `Contested`, and missing/unobserved states are different. Do not overload zero or empty string.

## Initial fixture subset

Campaign, 3 organizations, 2–3 locations, 12–30 persistent characters, basic affiliation and office, 2–3 institutions, at least one resource/account transaction, support/controller/condition state, claims and knowledge, commands and events. Define typed schemas and validated scenario input. This smaller M0 fixture is an engineering choice; the eventual playable district grows to ~100 persistent NPCs. Add more only with behavior and tests.

## Velin v5 activity records

The optional `Campaign.routines` plan identifies enabled residents by `PersonId` and contacts by `Place`. A `Site` uses the stable space plus whole district centimetres. The spatial manifest resolves its building and level. The same coordinates on two floors identify distinct contacts. A personal locker also references the existing `ContainerId`. A staff role resolves the current officer from the institution.

`World.routines` holds a clock interval and ordered agent map. An agent has a safe position, active task, optional suspended task, selection reason, performance state, checked travel progress, retry state, attendance and latest outcome. Task progress counts completed intervals at a reserved site. A reservation is the active task’s unique place. Counters survive remounts for the resident's time in the cohort. There is no saved body, rig, local path, transient door pose or camera.

`RoutineStep` is a versioned external observation in the accepted stream. `CrossTogether` derives the accompanying person from the order. Rust generates any resident room evidence on ordinary inputs. A private `Routine` event stores the intended place, actual floor and position, outcome and settled fatigue. Building and public site bindings index the event at its strategic location. An interruption on the approach can therefore be recorded outside the intended workplace. Employment keeps its institutional location. Money, case custody and supply changes remain in the existing ledgers. Absent v5 fields are omitted for older campaigns. See [Living physical inhabitants](INHABITANTS.md).

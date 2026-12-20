# Living Velin · M2.7A
> Historical M2.7A design. See [Connected buildings](BUILDINGS.md) for v4 presentation and [Living physical inhabitants](INHABITANTS.md) for v5 controls and execution. [Integrated Salt House](M2.7E.md) covers the v6 encounter. [Civic consequences](M2.7F.md) covers v7. [Seamless Velin](M2.8A.md) covers the current v8 campaign and [its physical layout](BUILDINGS.md#walking-velin-v8).


[Playable route and Windows setup](../README.md#living-velin) · [Verification](TESTING.md#living-velin)

| Street entrance | Upstairs arrival |
|---|---|
| ![Shift office door](living-velin/street.png) | ![Indoor checkpoint](living-velin/office.png) |
| **Reservation** | **Street desk after indoor reload** |
| ![Reserved](living-velin/reserved.png) | ![Same work order](living-velin/return.png) |

These are Godot 4.7.2 viewport captures from living_smoke on Linux with Mesa llvmpipe.

## One campaign

The authoritative recipe has two parts. [velin_v3.toml](../scenarios/velin_v3.toml) identifies the campaign, base version, supported schema, rules and local layout. [campaign::velin](../crates/sim-core/src/campaign.rs) embeds required source paths once, parses each typed definition in dependency order, validates the assembled scenario and issues the same initial BindPlayer for a given seed. Social rules are v3, commerce and public sentiment v2. Retaining industrial-district-2 as the base preserves the existing seeded profile input. Missing compiled sources fail the build. Wrong component versions, absent required definitions, incompatible frames and invalid references fail construction. CLI custom scenarios and historical fixture flags remain a separate explicit path.

The content hash covers the complete embedded Scenario. Loading and replay reconstruct it from SQLite and validate its own versions. Old layouts default to level zero and omit new fields on serialization. An old campaign without the office keeps its former route. Never fill missing extensions from current files. Keep prior version validators and rule dispatch when introducing v4. A save whose geometry cannot be represented by the frontend must fail the layout checks or receive an explicit compatible renderer.

CampaignSession is a lazy autoload. It retains a single RefCounted SimBridge for ordinary play and asks for a fresh actor view when a scene remounts. The bridge owns the Rust World. Identity, local control, inventory, condition, affiliations, institutions, time, fixture damage and the journal stay there. Explicit load replaces the world inside the bridge after validation. The session ends on process exit or explicit end_campaign. Street and office share one pawn and clock. The office is a separate child scene loaded on entry and disposed on departure. The street stays resident, local yard interactions stop indoors, and a following companion waits outside. Only whole simulation days persist. The sub-day presentation timer and physical poses are transient.

## Local space contract

The region contains a settlement and a district identified by the existing LocationId. Room IDs are unique in the layout. Building keys group rooms and signed level numbers distinguish floors. An exterior ID names the open space with an empty building key. Room bounds are inclusive centimetres. X and Z follow Godot axes, +Y is up. Convert metres with round(100 × coordinate). The office root translates its desk origin to (6.6, 40, 11.3) metres. Its 40 m offset isolates local collision geometry and has no strategic meaning. For this aligned interior, district X/Z equal scene X/Z. Use room_on for explicit levels and room_at for historical ground contacts.

A named bidirectional connection links two space and point pairs. Rust checks the controlled actor, district, current space, target, bounds and 145 cm reach on Cross. It stores only non-exterior presence by PersonId, emits restricted SpaceEntered events and reconstructs the mapping from ordered input during verification. Ground and upper desks share one workshop order. Only desk phases are available upstairs. Other local station commands reject there and direct transfers require the same space. Godot supplies trusted local contact samples as in the yard. There is no per-frame movement log, stair traversal animation, NPC indoor routing or general streaming. Reload restores the office landing or the existing exterior checkpoint.

## Salt House migration for C and E

The original migration sequence follows. See the [implemented contract](#salt-house-in-velin-6) below.

1. Preserve the reference fixture. Today last_shift.gd starts FoundryBridge.start_salt_house with salt_house.toml and seed 1. Its checkpoint, replay, reset and content-checked user://salt-house.sqlite are isolated. Both adapters now use submit_local for actor binding and ordered envelopes. Only the reference bridge exposes sandbox controls.
2. In a new campaign version map local tidal works 1 and Salt House 101 into the Velin hierarchy. Connect East Quay to the loading slip and define pump floor, intake and exit contacts. Check existing waterfront operator, pump and employment records before assigning institutional ownership. Reuse an existing service ledger where appropriate. Avoid importing the reference clinic, fabrication economy and organization roster wholesale.
3. Resolve Ren 101, Orra 102 and Mara 103 against the campaign person registry, reserving collision-free IDs and employment or duty assignments. Resolve encounter 41, items 211 and 212 and sluice.seal by stable references. Bind the actual controlled actor and validate eligibility and custody. Do not silently switch control to Ren. Replace encounters[0] with an ID lookup and scenario-specific spawn constants with authored local anchors for the slip, patrol, witness and exit.
4. Reuse EncounterDefinition, actor-filtered encounter views, condition, item ownership, fixture damage and journal commands. Gate the ordinary adapter's future encounter methods by presence and phase. Keep the existing Begin, Escaped and Overrun outcomes. Project the saved phase, custody and broken seal when remounting. Leave patrol motion, cameras, audio, fragments and accessibility settings in presentation scripts.
5. Save through the ordinary campaign slot. Never splice a standalone shift journal into a live campaign. Verify entry, departure, revisit and mid-encounter reload for each outcome, exact replay, no duplicate wages or items and uninterrupted autonomous activity elsewhere. Add institutional reactions as separately reviewed F work.

## Salt House in Velin 6

The [V6 addition](../scenarios/velin_v6.toml) extends the frozen V4 building graph. The district frame is still location 2. Salt House is site 101 under East Quay (5) in Velin district (1). Its marshal Orra Dain (102) and worker Mara Tern (103) have Directorate and Civic Circle affiliations respectively. Neither supplies extra staff, money or water. Pump House 4 keeps the existing ledger. Mira Venn (1) takes Ren’s part in this campaign. The standalone scenario retains Ren and its original identities.

The `quay.slip` crossing links street (33, 42.5) to slip (0, 7.5) in metres. Loading slip, pump floor and intake are contiguous parts of `salt.house` at level −1. Godot translates its root by (0, 40, 0) to isolate collision. The local X/Z axes remain aligned. Contact observations use rounded local centimetres. Rust checks the directed landing within 145 cm and validates phase, actor, custody, floor bounds and action-specific reach. Godot checks the sight ray, collision, stagger and warning timing. The trusted local input records significant contacts, never every frame.

### Restoration contract

* The ordinary campaign slot saves the full embedded scenario and ordered inputs. The public notice can be read once. Reading records private knowledge for Mira. Visiting the slip directly also makes the report available through crossing history. A player can decline the issue and return. A follower must be given the ordinary **C** wait order before crossing. Neri keeps her recorded position and custody until asked to follow again.
* The first **E** on the slip accepts the incident and issues item 211 from locker 241 in one staged transaction. No payment or consumable is involved. Orra already holds 212. The issued Kestrel stays in Mira’s ledger and is stowed outside or after resolution. A carried case, clinic parcel, pump spare or relay cartridge prevents its use. Return the load through its ordinary system first.
* Loading or re-entering the interior starts Mira on the slip. The district restores her condition and inventory. Before intervention Orra watches and Mara waits at the intake. During Begin the patrol resumes from its authored anchor. Repelled places Orra aside and preserves any damage to the seal. Escaped puts Mara at the safe anchor even if her walk was interrupted. Overrun leaves her inside and applies ordinary strain and stress to Mira. The existing clinic and daily recovery still apply. The steel seal stays in its own recorded state in either ending.
* Journal pause stops patrol decisions and the ordinary clock. A deliberate time skip runs the remaining resident work and settlements. Walking out, remounting or passing days never resolves the fight. Physical patrol motion, partial stagger, warnings, cooldown, loose cases, fragments, ragdoll and foot placement are transient. Camera changes do not remount the floor. The district exterior uses the existing entrance checkpoint on file load.
* A save retains the last accepted three-second interval of the 80-interval day. No additional clock, world or player binding is created. V1–V5 saves use their original embedded rules. Development snapshots from the intermediate V6 checkpoints are not release fixtures.

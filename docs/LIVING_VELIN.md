# Living Velin · M2.7A
> Historical M2.7A design. See [Connected buildings](BUILDINGS.md) for v4 presentation and [Living physical inhabitants](INHABITANTS.md) for v5 controls and execution.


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

1. Preserve the reference fixture. Today last_shift.gd starts FoundryBridge.start_salt_house with salt_house.toml and seed 1. Its checkpoint, replay, reset and content-checked user://salt-house.sqlite are isolated. Both adapters now use submit_local for actor binding and ordered envelopes. Only the reference bridge exposes sandbox controls.
2. In a new campaign version map local tidal works 1 and Salt House 101 into the Velin hierarchy. Connect East Quay to the loading slip and define pump floor, intake and exit contacts. Check existing waterfront operator, pump and employment records before assigning institutional ownership. Reuse an existing service ledger where appropriate. Avoid importing the reference clinic, fabrication economy and organization roster wholesale.
3. Resolve Ren 101, Orra 102 and Mara 103 against the campaign person registry, reserving collision-free IDs and employment or duty assignments. Resolve encounter 41, items 211 and 212 and sluice.seal by stable references. Bind the actual controlled actor and validate eligibility and custody. Do not silently switch control to Ren. Replace encounters[0] with an ID lookup and scenario-specific spawn constants with authored local anchors for the slip, patrol, witness and exit.
4. Reuse EncounterDefinition, actor-filtered encounter views, condition, item ownership, fixture damage and journal commands. Gate the ordinary adapter's future encounter methods by presence and phase. Keep the existing Begin, Escaped and Overrun outcomes. Project the saved phase, custody and broken seal when remounting. Leave patrol motion, cameras, audio, fragments and accessibility settings in presentation scripts.
5. Save through the ordinary campaign slot. Never splice a standalone shift journal into a live campaign. Verify entry, departure, revisit and mid-encounter reload for each outcome, exact replay, no duplicate wages or items and uninterrupted autonomous activity elsewhere. Add institutional reactions as separately reviewed F work.

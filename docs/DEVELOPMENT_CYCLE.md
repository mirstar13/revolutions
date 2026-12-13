# Action and society development cycle

Reviewed baseline `70d3609`. The workspace began at that revision. Velin and Foundry share the Rust command journal, inventory transfer commands, pawn and workwear skeleton. Foundry has an isolated bridge. The observer reads privileged world views. Existing campaign snapshots embed their genesis content. New rules must be selected by content version to retain the old replay path.

| Requirement | Implementation checkpoint |
|---|---|
| Historical service attribution | Version 2 stamps each consequential service event with its operating organization at delivery. Support reconstruction reads that event. Version 1 retains the original rule. |
| Custody and title | Version 2 merchant stock starts with its merchant. A validated purchase changes legal title. Taking or storing tools preserves their personal or organizational owner. |
| Mutable condition, locomotion, animation, reactions | Partial. Bounded sprint and landing inputs, staffed first aid, recovery and work restrictions. Shared rig supports crouch, run, lateral movement, physical falls and return to animation. |
| Encounter configurations and autonomous residents | Partial. Lamp calibration and load-triggered receiving discrepancy use the same commands. Two persistent helpers have local routines, assistance, interruption and withdrawal. |
| Breakable props and Velin reuse | Partial. The load bench sheds two transient seat slats. A checkpoint retains significant damage. Velin inventory cases now use the Foundry prop representation. |
| Charters, leadership and delegation | Partial. Shift Stewards appoint a coordinator and Workshop Assembly members vote. Both use common rules for succession, delegated admissions and archival. IDs are charter-reserved. |
| Generated profiles, interpreted experiences and relationships | Partial. Version 2 generates seed-dependent private resident profiles. Directed ties and belief changes are derived from indexed experiences and affect affiliation and conversation. |
| Visual and sound assessment | Human playtest pending |
| Full structural collapse, mergers, coalitions and country-scale economy | Deferred |

### Inspect the two Foundry charters

Run the following from the repository root with a fresh save filename. Advance to day 14 to see both charters elect or appoint successors without a player.

```sh
cargo run --locked -p sim-cli -- run --scenario scenarios/foundry_01.toml --inventory scenarios/foundry_01_inventory.toml --seed 1 --days 14 --save foundry-governance.db
cargo run --locked -p sim-cli -- developer-observe --save foundry-governance.db
```

Open the observer’s local address and select **Shift Stewards** or **Workshop Assembly** in Legends. Each profile shows the active position, selection rule, term end, deputy, admissions policy and ordered history. Shift Stewards give the lowest-ID member appointment authority at a vacancy. Workshop Assembly members cast one replaceable ballot each until a candidate has a majority of the current membership. Either office can delegate admissions. A deputy can close or reopen admissions, and new membership commands enforce that decision. The holder can revoke the delegation.

Another association can use a new `[[charters]]` entry in scenario content. Its authored ID is reserved through dissolution. Membership stays on the existing persistent person, and location support starts at zero when the association forms. The registry tracks the office, term, ballots and admission rule. The current slice supports one position, one deputy and one delegable responsibility per association. Rank hierarchies, multiple simultaneous posts and runtime generation of new charter definitions remain open.

### Verification and remaining work

On Linux the workspace passed 78 Rust tests, including the legacy digests, and six previous SQLite campaigns replayed exactly. The 13 Godot suites include the new physical motion test. Scripted rendered routes complement a pending Windows comfort, appearance and sound playtest. Documented physical restrictions include short local NPC routes, a small fixed active crew, single-use incidents per reset, and one destructible bench type. Wardrobe and silhouettes share one rig. General multi-room navigation, broader damage materials, planted feet, multiple concurrent posts, rank hierarchies and population-scale benchmarks remain open.

Journal staging retains committed buffers. Full verification still reconstructs event indexes and checks content-specific histories. Registry-free campaigns skip a separate association pass. Three interleaved debug CLI runs of the original 180-day default scenario, seed 42, had median wall time 53 ms on both the baseline and this cycle. This workload includes observer serialization and provides no isolated estimate of validation cost. Measure transaction validation against increasing event counts before changing its integrity guarantees.

## Living characters cycle

Development branch `living-characters-cycle`, starting from `9c429e8114b38d0dd8acc96065fb6e9df1c02cde`.

| Area | Implemented and exercised | Partial or deferred |
|---|---|---|
| A3–A5 | Foundry solo and doubles rounds, issued emitters, aimed contacts in either camera, cell cycling, receiver overload and recovery, animated equipment and articulated falls | Human review of aim response, first-person comfort, recovery transitions and spatial sound. Close combat and permanent character loss remain open. |
| A6 and A9 | Persistent crew route around obstructions, advance assignments, join encounters and resume activity. Relay participants restore from checkpoints. | Wider civilian routines, distant conflict resolution and large autonomous groups. Crowd benchmark extras exercise skeletal throughput only. |
| A8 and Velin | Material-driven bench and barrier damage, transient fragments and reconstruction. Velin shares fixture damage and measured sprint, landing, rest and care through its campaign bridge. | Wider fixture and material library, structural damage and placement beyond mapped rooms. |
| M3.2 | Chapters allocate fresh IDs, govern simultaneous offices with distinct permissions and pursue stock-inspection objectives. Sparse social projections rebuild from history. | Additional organizational objectives and broader individual interpretations. |
| Verification | Version 1 and version 2 long-duration fixtures, SQLite replay, population workloads, rendered scene benchmarks and automated Foundry and campaign routes. | Hardware-GPU profiling and interactive acceptance of this revision on Windows. |

For a Windows playtest, launch the independent Foundry scene, visit the east courtyard desk and start a solo round with E or doubles with G. Use V during a round, hold the right mouse button to aim, fire with the left, switch emitters with Q and cycle cells with R. Let a receiver overload, observe recovery, then restore a checkpoint in F1. Check clothing clearance, sound direction, camera continuity and whether the teammate's contribution is readable. Historical compatibility, benchmark methodology and the governance fixture are documented in [testing](TESTING.md), [action testing](ACTION_TESTING.md) and [registry programs](REGISTRY_PROGRAMS.md).

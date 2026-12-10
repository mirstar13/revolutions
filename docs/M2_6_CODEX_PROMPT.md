# Codex assignment — M2.6 action sandbox and visual identity

Use the second development review at `1129396` as the baseline. Read AGENTS.md, the roadmap, architecture, decisions, art direction and testing docs. Keep M2.6 within the existing Velin map. Use the existing Service Yard relay enclosure and its adjoining approach as the reference industrial location. Preserve the clinic, civic, East Quay and Freight Basin loops and the ability to keep playing after the encounter.

## A and I — Player ownership and regression coverage

A local player’s controlled character keeps their political affiliations until the player changes them through the ordinary command gateway. NPCs continue to make affiliation decisions autonomously. Record the start of local control and any reassignment so replay can reproduce both the legacy and player-controlled phases. Former controlled characters resume the NPC routine after reassignment. Keep the ability to read and replay untouched pre-binding saves and test continuation across the ownership boundary. Verify private information stays scoped to the active character.

Run the seven Godot smoke suites on Linux and Windows with the pinned engine and freshly built native adapter. Treat import errors, GDScript errors, failed assertions and timeout as failures. Replay new engine-produced saves and keep a pre-change save for a compatibility check.

## B — Faction presentation

Give factions authored names, symbols, colors and presentation profiles keyed by organization identity. Drive signs, banners and registry displays from those definitions. Author a neutral fallback for unprofiled factions. Verify a nonconsecutive faction ID renders correctly and that a change in territorial controller can update official signage while public support and service conditions retain their own visual signals. Keep old content loadable and original campaign history replayable.

## C, D and H — One industrial reference location

Build a modular set of original low-poly walls, frames, floors, industrial props and textured materials. Use the set to turn the relay enclosure and approach into a recognizable industrial workplace. Make doors, sightlines, walkways and hazards legible in both camera modes. Give the worker and automaton distinct silhouettes with clear movement, interaction and recovery poses. Author ambient spatial sound and bounded light and atmosphere changes for closed and operating states. Measure on the Compatibility renderer at desktop and smaller resolutions. Verify that the player can read prompts and navigate with audio muted.

## E, F and G — One persistent playable encounter

Reuse the Service Yard’s existing outcomes and add a fictional action encounter that exercises reusable warning, active, interrupted and recovery states. Use stylized automaton behavior and audiovisual cues. Provide feedback for missed actions, a clear means of recovery, and a noncombat path through the same objectives. Persist the character and institutional consequences through the Rust gateway. Keep transient motion and timing in Godot.

Give the encounter one inspectable and movable object with visible pickup, carry and placement, and one terminal that uses the shared focus, navigation, confirmation and cancel controls. Place information at the terminal that its user can legitimately read. Test object custody, range, conflicting or duplicate actions, and terminal cancellation without a gameplay write. Connect the outcome to the relay’s actual service state and the public history.

## Acceptance

- Ship work in playable increments. Exercise the reference location through normal input from a fresh campaign and with a copy of an earlier campaign. Complete the action and noncombat paths, inspect their persistent consequences, and revisit the location after reload.
- Add or extract a reusable system when two working uses show the common behavior. Keep the strategic clock daily unless an implemented loop requires a finer schedule. Profile the existing transaction path before revisiting cloning. Extend the benchmark to 365 and 1,000 days at 100 characters when measuring longer histories. Larger populations require a separate scaling pass.
- Report verification commands and results, comparative rendered captures where available, and instructions for an interactive Windows playtest. Keep new regions, banking, networking, local language models and M3 progression out of this assignment.

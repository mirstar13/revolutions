# Action gameplay design

Action gameplay is a permanent track alongside the society simulation. Revolutions supports an open-world, story-driven action RPG and a deterministic world. Both tracks contribute to the playable campaign.

## Foundry 01

Foundry 01 is an industrial test facility with a receiving courtyard, a workshop, a fabrication hall, offices, a control room and a reserved vehicle apron. Walking routes, service signage and recognizable machinery communicate what each space is for. Reused low-poly assets, worn materials, cool courtyard light and warm task lights connect it visually to Velin.

First and third person share one physical pawn, collider, inventory identity and movement state. Full-body first person hides the head and uses a forward eye mount to preserve clearance. The chase camera retracts around architecture. Camera choice changes presentation and aiming information. Walking, sprinting, jumping, low steps and ramps should be equally accessible from both views. Acceleration, deceleration and carry load communicate weight without withholding immediate directional control.

Contextual interaction serves doors, stations and labeled storage. Free manipulation serves ordinary rigid props. A player can lift, move, rotate and set down an ordinary object. Mass, surface, contact and obstruction should communicate why an action succeeds. Tagged case movements between floor-marked stations commit custody through Rust. The developer panel provides a condition preset and wardrobe selectors, as well as controlled test tools.

Completing the step drill leaves the character winded. Walking, sprinting and jumping use the same reduced mobility in both views. The marked courtyard bench restores readiness. F1 offers a practice mode that suppresses new station consequences and a separate movement preset for clearance testing. Switching either setting preserves recorded condition.

## Design commitments

Skeletal blends, IK, procedural and authored reactions, and ragdoll will share the existing humanoid conventions. Loaded NPCs represent the same identities as scheduled or abstract NPCs. Authored and systemic fictional encounters, modular damage, physical fragments, material-dependent spatial audio, conventional and diegetic interfaces, and interchangeable low-poly clothing remain core design requirements. Permanent consequences are configurable at the appropriate campaign tier. Sandbox reset is always explicit. See [Action roadmap](ACTION_ROADMAP.md).

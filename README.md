# Revolution — Development foundation package

Working title only | Design baseline 1.0 | December 2026

This package translates the nine approved design phases into specifications and a bounded first Codex Cloud assignment. It is documentation, not an implemented game. The country, characters, faction names, exact dates, content and project name remain provisional.

## Start here

1. Create or select a **new game repository** (not the existing graphics engine repository). Unzip the package at its root, preserving paths, and commit the files. If a repository already contains code, review and merge instructions rather than overwriting them.
2. Select the repository in a Codex Cloud environment with Rust/Cargo and, where possible, a compatible Godot 4 executable and native build tools. Consult the current environment instructions: https://learn.chatgpt.com/docs/environments/cloud-environments.
3. Paste `CODEX_MASTER_PROMPT.md` into Codex. The repository-level `AGENTS.md` is durable guidance. The master prompt is also usable as a standalone first assignment, although the detailed specifications should be committed for future work.
4. Review the resulting changes, test output and limitations before starting the next milestone. Do not treat generated code or a headless scene import as proof of interactive gameplay quality.

## Documents

| File | Purpose |
|---|---|
| `AGENTS.md` | Permanent implementation and verification rules |
| `CODEX_MASTER_PROMPT.md` | First bounded implementation task |
| `docs/GAME_DESIGN.md` | Creative vision, approved systems and player experience |
| `docs/ARCHITECTURE.md` | Rust/Godot boundary, adapters, runtime and content |
| `docs/SIMULATION_SPEC.md` | Strategic rules, scheduling, invariants, physics boundary |
| `docs/DATA_MODEL.md` | Persistent identities and relationships |
| `docs/NARRATIVE_SPEC.md` | Narrative Graph, history generation, Legends, dialogue |
| `docs/ART_DIRECTION.md` | Retro rendering and dynamic local atmosphere |
| `docs/ROADMAP.md` | Milestones, dependencies and scope controls |
| `docs/TESTING.md` | Acceptance tests, replay, benchmarks and validation |
| `docs/ENGINE_ROADMAP.md` | Separate Go engine integration plan |
| `docs/DECISIONS.md` | Approved design vs proposed implementation details |

## Priority

The first assignment implements a minimal deterministic simulation, a reproducible district fixture, history and knowledge views, and a small Godot adapter/demo if the environment supports it. Later phases add the action loop, economic and governance depth, the complete campaign and alternative frontends. Do not generate empty systems to simulate progress.

References for inspiration and setup: [Dwarf Fortress world generation](https://dwarffortresswiki.org/index.php/World_generation), [Legends](https://dwarffortresswiki.org/index.php/Legends), [Historical figures](https://dwarffortresswiki.org/index.php/Historical_figure), [Codex repository instructions](https://learn.chatgpt.com/docs/agent-configuration/agents-md), [existing Go renderer](https://github.com/mirstar13/3d-graphics). These are references, not source material to copy into the game.

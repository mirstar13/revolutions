# Independent Go graphics engine roadmap

Repository: https://github.com/mirstar13/3d-graphics. Main reviewed at `1664d65cb354d68841bee08281439285d36d90e4`; Go module still uses `github.com/mirstar13/go-3d-graphics`. Historical branches `renderers/opengl` and `renderers/vulkan` both pointed to `9e3acad10b174a5e90b53df1262de3f7179418b6` during review. MIT license; retain notices and check third-party assets/dependencies. Review was static, not a build or GPU benchmark. Reverify repository state before work.

Existing: terminal CPU renderer, render/input contracts, scene graph, transforms, math, OBJ assets, material/lighting/shadow infrastructure, LOD/culling, instancing, spatial partitioning, parallel rendering and profiling. Historical GPU backends are pre-refactor, not supported by main registration. No established production skeletal animation, physics, nav, streaming or glTF pipeline identified. Core remains Rust regardless of frontend. Go engine is an independent genuine candidate, not required for initial game. Do not change this repository during game M0.

| Gate | Work |
|---|---|
| E0 | Build/test/race/vet current main; inspect asset counter writes under RLock/outside lock, singleton race, scene name keys/map ordering and variable-delta behavior; document GPU branch status |
| E1 | Extract public importable engine API from internal packages; stable scene identity, renderer-neutral contracts, explicit lifecycle and coordinate convention |
| E2 | Port historical OpenGL backend to current interface; validate native lifecycle, input, shaders, rendering and threading |
| E3 | Port historical Vulkan backend similarly; real native tests and benchmarks, no claim of parity until measured |
| E4 | glTF import, materials/textures, resource lifecycle; asset compatibility checks with Godot pipeline |
| E5 | Retro shading, low-resolution framebuffer, fog, lighting and dynamic palette |
| E6 | Engine-neutral versioned IPC adapter consuming Rust simulation snapshots/events and submitting validated intents; terminal spatial inspector first |
| E7 | Chunk streaming, stable entity projection, load/unload consistency and local coordinate rebasing |
| E8 | Active physics/navigation integration with recorded authoritative outcomes; do not assume deterministic native physics |
| E9 | Skeletal animation and blending |
| E10 | Graphical and world-space UI, input, audio and accessibility |
| E11 | Experimental playable frontend using same scenarios and core without duplicated gameplay rules |
| E12 | Compare feature parity, tooling, frame time, memory, developer effort and stability against Godot; choose only on evidence |

Initial Go frontend can remain a read-only terminal spatial debugger over a future local IPC adapter. Define schema/version compatibility, entity IDs, bounded snapshots, event cursor and units/axis conversions. Test disconnect/reconnect, stale revisions and replay. Do not prematurely optimize with unsafe shared memory or Go/Rust FFI. Never share unfiltered developer snapshots with ordinary clients. Future replacement of Godot requires separate approval and proof of actual game feature parity.

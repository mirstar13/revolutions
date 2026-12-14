# Last Shift at Salt House · Character art review

Ren's cropped tobacco jacket, Mara's ochre bib and work gloves, and Orra's long patrol coat and peaked cap distinguish the three residents at the intake. The fourth fitting combines an orange oilskin, layered vest, gloves and protective helmet. The gameplay still runs the Salt House encounter reviewed at `a2d4a471`. The two carbine exteriors present the existing issued equipment. Strategic saves continue to reference their original equipment IDs.

![Ren, Mara and Orra under neutral studio light](media/character-art/residents.png)

## Visual evidence

| Review | Render |
|---|---|
| Face, hairline, skin and age detail | [Three facial close-ups](media/character-art/faces.png) |
| Front, side and rear at the same scale | [Ren](media/character-art/ren-turn.png) · [Mara](media/character-art/mara-turn.png) · [Orra](media/character-art/orra-turn.png) · [Protective outfit](media/character-art/rigger-turn.png) |
| Previous workwear, Ren and protective outfit, left to right | [Before and after](media/character-art/comparison.png) |
| Exterior materials and silhouettes, wood above polymer | [Slip and Watch carbines](media/character-art/carbines.png) |
| Topology and surface authoring | [Wireframes](media/character-art/wire.png) · [Original atlases with UV overlays](media/character-art/atlases-and-uv.png) |
| Player cameras | [First person](media/character-art/01-loading-slip.png) · [Looking down](media/character-art/01-body.png) · [Third person](media/character-art/02-third-person.png) |
| Pump-floor lighting and encounter | [Inside the works](media/character-art/03-pump-floor.png) · [Intake seal](media/character-art/04-seal-burst.png) · [Mara at the rail](media/character-art/05-shift-worker.png) |
| Movement, camera switching, case handling and recovery | [16.5-second gameplay recording](media/character-art/presentation.mp4) |

The sheets use runtime GLBs in a Godot orthographic studio. The recording uses normal scene input for the rescue, then stages Ren beside a surviving case. It switches camera while Ren holds the case, sets it down and applies a test fall. The existing articulated simulator chooses the recovery pose. This last impulse is part of the recording harness.

## Authoring and runtime

Each resident has one skin on the shared 13-joint rest rig and the existing 16 named clips. Knees, elbows and waists blend skin weights across joints. A grip shape curls the fingers. Two-bone arm IK reaches different contact points on equipment and the tool case. The Salt House pawn samples the floor beneath its ankles and releases a stance contact as its foot lifts or moves beyond reach. Walking, running and sidestepping crossfade between clips while retaining their gait phase. Camera switching uses the same pawn, hands and equipped model. Tool cases are local physics props. Lifting one changes the carried load and hand targets during play. The existing Rust inventory and encounter commands still govern issued possessions and outcomes.

Wardrobe slots are editable in Blender. An assembly export was checked with Ren's jacket, the rigger's helmet and Orra's duty belt. The resulting GLB had one skin, the 16 clips and 4,036 triangles. Body breadth is fitted around common joint positions. [Editable meshes, source textures, rig, rights and build instructions](../asset_sources/characters/salt/README.md) · [Art direction](ART_DIRECTION.md) · [Windows launch](../README.md#windows-launch)

| Runtime model | Indexed triangles at full detail | Mesh objects |
|---|---:|---:|
| Ren | 3,748 | 9 |
| Mara | 3,928 | 10 |
| Orra | 4,236 | 12 |
| Protective outfit | 4,512 | 12 |
| Slip carbine | 540 | 1 |
| Watch carbine | 832 | 1 |

Godot read back 1,048,575 bytes per 512 × 512 RGB8 resident atlas and 262,143 bytes per 256 × 256 RGB8 equipment atlas, including mipmaps. The three residents and two equipment imports total 3,670,011 bytes of image payload. Driver allocation, meshes, shadows and the building's textures are additional. Each carbine batches its exterior by material.

## Verification

The Linux run passed 91 Rust workspace tests, rustfmt, all-target Clippy and the 16 Godot suites from the repository workflow. The export audit checks joint order, clip names, normalized weights and UV bounds. The Salt House regression exercises rescue, overrun, SQLite save/load, native replay, case pickup across a camera switch, setting it down and pose-dependent recovery. It also checks both palms against the carbine grip points in the post-IK standing pose.

The rendered rescue replay matched six events at tick zero with digest `116634038c876c7513a05f20a7165dce05db5dce099f6cb484a780e9500f88c0`. Resuming that run to day three and replaying matched all twelve events. The CLI separately replayed the original checked-in action-slice save. Native tests compare strategic state for identical accepted inputs. Different sampled contact positions can produce different valid input streams.

```sh
cargo fmt --all -- --check
cargo clippy --locked --workspace --all-targets -- -D warnings
cargo test --locked --workspace
cargo build --locked -p godot-extension
bash tools/test-godot.sh smoke yard_smoke district_smoke workshop_smoke companion_smoke civic_smoke quay_smoke quarter_smoke inventory_smoke lending_smoke cooperative_smoke fixture_smoke foundry_smoke motion_smoke echo_smoke salt_house_smoke
python3 asset_sources/characters/salt/check_exports.py
```

## Frame time at the loading slip

Godot 4.7.2 Compatibility ran at 960 × 600 with the project's 75% 3D scale on Linux, using Mesa 25.0.7 llvmpipe on a Xeon Platinum 8573C. Each process warmed up for 30 draws and sampled 90 more. A checkout of the reviewed commit ran immediately before the character branch in each pair. The fixed simulation step kept the encounter at a comparable point. Times below are elapsed milliseconds between rendered frames.

| Pair | Reviewed median / P95 | Character cycle median / P95 |
|---|---:|---:|
| 1 | 55.74 / 109.58 | 63.94 / 104.54 |
| 2 | 145.71 / 217.56 | 96.37 / 133.55 |
| 3 | 107.63 / 269.61 | 88.15 / 171.70 |

The final frame used 284 draw calls in each reviewed run and 216 in each character-cycle run. The updated scene groups static equipment surfaces by material. Absolute timings varied considerably even across runs of the reviewed executable. The paired results show no consistent slowdown at the slip. A hardware-GPU run through the pump floor would be needed for a broader performance claim.

```sh
SALT_BENCH=1 SALT_BENCH_ONLY=1 godot --audio-driver Dummy --path frontends/godot --resolution 960x600 --disable-vsync --fixed-fps 60 --script salt_house_smoke.gd
```

## Visual assessment and limits

In the interactive Linux check the entryway and marshal remained visible above Ren's equipment. Pressing V showed Ren from behind at shoulder height. The first-person check exposed a gap between the support hand and the fore-end. The revised solve uses the palm centre and a nearer grip point. The standing-pose regression allows 2.5 cm of separation from each specified contact point.

The frontal paint carries more facial detail than the side of the jaw and the ears. Hair has a visibly faceted outline. Several folds and pockets rely on painted relief, and the fingers curl as a group. Thick sleeves and the long coat can overlap neighbouring garments in deep bends. The foot anchor has a limited reach, especially at running speed. The studio views, live entrance check and scripted route sample those behaviours; arbitrary outfits, slopes and poses still need artistic review. The movie-mode process reported two live ObjectDB instances at shutdown. It completed the save and all 496 frames; the ownership of those instances remains unresolved. Windows play feel and hardware-GPU frame times remain unverified.

# Ren Vale at Salt House

Starting point · [character-art-cycle at c3ad028](https://github.com/mirstar13/revolutions/commit/c3ad028af0f8cff3c071b5bd5905524ea2a13437) · [Windows launch](../README.md#windows-launch) · [Editable sources, licenses and rebuild instructions](../asset_sources/characters/foundation/README.md)

Ren is the only resident refitted. The pawn, viewpoint switch, strategic commands and save schema remain shared. The new mesh is a candidate for art review. Further work on ground contact, sleeve clearance and hand placement is needed before fitting the population.

## Matched review

The four images use the same metre scale, camera, light placement relative to the camera and Cycles settings. The first pair uses the preserved Salt House Ren source and the second uses the new source. Both are in rest pose.

| Original | Original at 60° | V2 | V2 at 60° |
|---|---|---|---|
| ![Original](media/foundation/before0.png) | ![Original rotated](media/foundation/before60.png) | ![V2](media/foundation/after0.png) | ![V2 rotated](media/foundation/after60.png) |

The visual references use broad areas of dark fabric, smaller high-contrast closures, directional light and sharply separated silhouettes. In the previous [turn](media/character-art/ren-turn.png) the straight shoulder line, wide cranium and uniform sleeve volume dominated even under neutral light. The old [face sheet](media/character-art/faces.png) showed much more structure in the paint than the [wire](media/character-art/wire.png). The former [route](media/character-art/presentation.mp4) also showed the forearms merging at the near camera. The [new concept](../asset_sources/characters/foundation/study.png) carries the brow and tobacco workwear forward with a short swept crop, red knit and occupational tag.

## Form and face

| Front | Profile | Rear | Three-quarter |
|---|---|---|---|
| ![Clay front](media/foundation/base0.png) | ![Clay profile](media/foundation/base90.png) | ![Clay rear](media/foundation/base180.png) | ![Clay turn](media/foundation/base45.png) |

The first clay inspection showed a forward head, flat chest and inward fingers. The next fitting moved the skull back 33 mm, expanded the rib cage and opened the resting hand clearance. The base has a smooth shorts shell over the pelvis and remains separate from the dressed cut. The runtime character omits hidden anatomy.

| Front | Three-quarter | Profile |
|---|---|---|
| ![Brow and jaw](media/foundation/face0.png) | ![Temple](media/foundation/face45.png) | ![Profile](media/foundation/face90.png) |

The initial close-ups showed a dark patch below the ear and mechanical spacing across the fringe. The second pass changed the temple boundary and varied lock depth, height and sweep. A separate iris and a lower upper lid softened the wide stare. A hard colour change still shows beneath the sideburn. The back locks repeat and the facial paint does not support facial animation.

## Garments and deformation

| Front | Profile | Rear | Three-quarter |
|---|---|---|---|
| ![Front](media/foundation/coat0.png) | ![Profile](media/foundation/coat90.png) | ![Rear](media/foundation/coat180.png) | ![Three-quarter](media/foundation/coat45.png) |

The first fitting exposed shoulder skin beyond the neck opening. The second trimmed that cut, added the standing band and reduced sharp calf folds. After pose review the tag moved closer to the fabric and the review frame widened to include the hands. A UV check caught the fingertips extending outside the atlas. The corrected hand islands now fit. Inspect the [garment wire](media/foundation/wire30.png), [facial loops](media/foundation/loops45.png) and [paint and UVs](media/foundation/uv.png).

| Walk | Run | Crouch | Carry | Seated |
|---|---|---|---|---|
| ![Walk](media/foundation/Walk60.png) | ![Run](media/foundation/Run60.png) | ![Crouch](media/foundation/Crouch60.png) | ![Carry](media/foundation/Carry60.png) | ![Seat](media/foundation/SitDown60.png) |

These are Blender samples without gameplay contacts. The new rig adds eight deform joints to the 13 original roles. The same 16 clips receive a second authoring pass with pelvis sway, timed leg flexion, counter-rotation, breathing, wrist and toe motion. SitDown is a seventeenth clip for authoring review. Playback in reverse provides the return. The existing clip crossfade, skeletal contact modifier, Grip morph and physical fall simulator remain in use. There is no seat interaction in this scenario.

## Playable review

[Scripted gameplay recording](media/foundation/route.mp4) · [First person](media/foundation/01-loading-slip.png) · [Looking down](media/foundation/01-body.png) · [Third person](media/foundation/02-third-person.png) · [Inside the works](media/foundation/03-pump-floor.png) · [Crouch](media/foundation/07-crouch.png) · [Lift](media/foundation/08-pickup.png) · [Carry](media/foundation/08-carry.png)

The 22.17-second recording contains 665 frames at 1280 × 800 and 30 FPS with AAC audio. It drives the real encounter with scripted input. It stages the viewpoint at the surviving tool case and returns to the slip for movement review. The side orbits use the existing spring arm in the capture script. The fall is explicitly triggered. This is a fixed-step presentation recording, with representative frames inspected, and no human playtest.

The first run exposed excessive case reach and a chase camera that dropped toward the floor. The next pass shortened the case target, used the rest palm for case IK and set a lower bound on chase height during falls. The camera now smooths vertical movement independently of skeletal animation. The lens moves separately from the contact mount because moving both together failed the original palm-distance test. The next recording showed a hidden case in rear view. Rotating the arm revealed the contact, then leveling the pitch removed a tilted horizon.

Known limits include grouped finger curl, imperfect thumb opposition, a stiff rear hairline, occasional collar and trim separation and sleeve overlap at deep bends. The case uses force-based following and can lag the hands. No continuous per-finger or intersection test was performed. Fast strides can slip, recovery still blends quickly back to standing and the scripted worker tracking can point steeply downward. The first-person camera masks the head and torso while keeping the arms, hands, legs and boots on the same actor. Looking down still puts both sleeves across the frame. The jacket uses a shared rough material with painted differences between metal, leather and cloth.

## Verification

The runtime GLB has 22,176 indexed triangles across 13 mesh objects, 21 joints, 17 clips and one 512² atlas. Godot reported 1,048,575 image bytes with mipmaps. This excludes geometry, driver overhead and shadows. At the loading slip the Compatibility renderer on Mesa 25.0.7 llvmpipe recorded 216 scene draw calls on the final frame. After 30 warm-up frames, 90 drawn frames at 960 × 600 with the project scale gave a 46.665 ms median and 70.764 ms P95. The driver warned that VSync changes were unsupported. One software-rendered sample cannot establish hardware performance or a speedup.

Linux Rust 1.100.1 passed formatting, all-target Clippy and 91 tests. Godot 4.7.2 passed all 16 headless suites including both outcomes, custody, damage, save/load, camera switching and recovery. The headless save and the earlier checked-in shift each replayed six events at tick zero with digest `2f9d6b8d8c779b686548d5f019b542817b43243b58da2ee7f0b34ea269cb3cb9`. The resumed save matched 12 events at tick three with `badcdebb138707c4a10977ec922d8b722c08894c8c89d5d6559780e560fbc610`. The 30 FPS movie's sampled inputs produced the earlier rendered digest `116634038c876c7513a05f20a7165dce05db5dce099f6cb484a780e9500f88c0`. Determinism is checked for a given input stream.

Verbose movie shutdown identified the two leaked references as AudioStreamWAV and AudioStreamPlaybackWAV. Stopping spatial players, clearing their streams and allowing eight physics frames before quitting eliminated the warning on repeated captures. This isolates the class of outstanding resources. The individual sound was not identified.

Run from the repository root with the pinned tools. For the CLI replay commands see [Salt House](SALT_HOUSE.md#verification).

```sh
cargo fmt --all -- --check
cargo clippy --locked --workspace --all-targets -- -D warnings
cargo test --locked --workspace
cargo build --locked -p godot-extension
python3 asset_sources/characters/foundation/audit.py
SALT_TEST_SAVE=/tmp/salt-house.sqlite bash tools/test-godot.sh smoke yard_smoke district_smoke workshop_smoke companion_smoke civic_smoke quay_smoke quarter_smoke inventory_smoke lending_smoke cooperative_smoke fixture_smoke foundry_smoke motion_smoke echo_smoke salt_house_smoke
SALT_BENCH=1 SALT_BENCH_ONLY=1 godot --audio-driver Dummy --path frontends/godot --resolution 960x600 --disable-vsync --fixed-fps 60 --script salt_house_smoke.gd
mkdir -p /tmp/review
SALT_CAPTURE=/tmp/review godot --verbose --audio-driver Dummy --path frontends/godot --resolution 800x500 --disable-vsync --fixed-fps 30 --write-movie /tmp/review/route.avi --script salt_house_smoke.gd
ffmpeg -i /tmp/review/route.avi -c:v libx264 -crf 18 -pix_fmt yuv420p -c:a aac -movflags +faststart /tmp/review/route.mp4
```

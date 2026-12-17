# Velin asset sources

Source files in this directory are the editable originals. Godot loads the exported GLBs from `frontends/godot/assets`. Sculta is an optional authoring tool.

| Model | Source | Engine export | Dimensions (X × Y × Z) | Triangles |
|---|---|---|---|---:|
| Relay cartridge | [Sculta source](industrial/relay_cartridge.sculta) | [Godot GLB](../frontends/godot/assets/industrial/models/relay_cartridge.glb) | 0.48 × 0.22 × 0.32 m | 200 |
| Relay work light housing | [Sculta source](industrial/relay_worklight.sculta) | [Godot GLB](../frontends/godot/assets/industrial/models/relay_worklight.glb) | 1.54 × 0.201 × 0.28 m | 108 |
| Workbench | [Sculta source](industrial/workbench.sculta) | [Godot GLB](../frontends/godot/assets/industrial/models/workbench.glb) | 1.92 × 1 × 0.83 m | 140 |
| Supply crate | [Sculta source](industrial/supply_crate.sculta) | [Godot GLB](../frontends/godot/assets/industrial/models/supply_crate.glb) | 0.9 × 0.58 × 0.65 m | 176 |
| Rowhouse doorframe | [Sculta source](industrial/rowhouse_doorframe.sculta) | [Godot GLB](../frontends/godot/assets/industrial/models/rowhouse_doorframe.glb) | 2.036 × 2.6 × 0.28 m | 96 |
| Repair tool case | [Sculta source](industrial/repair_tool_case.sculta) | [Godot GLB](../frontends/godot/assets/industrial/models/repair_tool_case.glb) | 0.43 × 0.231 × 0.262 m | 172 |
| Steel locker | [Sculta source](industrial/steel_locker.sculta) | [Godot GLB](../frontends/godot/assets/industrial/models/steel_locker.glb) | 1.01 × 0.82 × 0.647 m | 132 |
| Counter terminal | [Sculta source](industrial/terminal_monitor.sculta) | [Godot GLB](../frontends/godot/assets/industrial/models/terminal_monitor.glb) | 1.37 × 0.67 × 0.194 m | 68 |
| Courtyard bench | [Sculta source](industrial/courtyard_bench.sculta) | [Godot GLB](../frontends/godot/assets/industrial/models/courtyard_bench.glb) | 1.76 × 0.501 × 0.46 m | 108 |
| Rowhouse bed | [Sculta source](industrial/rowhouse_bed.sculta) | [Godot GLB](../frontends/godot/assets/industrial/models/rowhouse_bed.glb) | 1.12 × 0.643 × 1.85 m | 136 |

## Rebuild a model

From the repository root, with Node.js and npm available, run the pinned exporter.

```sh
npx --yes --package=sculta-3d@0.4.6 sculta eval --strict --scene --out frontends/godot/assets/industrial/models/relay_cartridge.glb asset_sources/industrial/relay_cartridge.sculta
```

Substitute the model's filename stem in both paths to rebuild another model. Godot instances the work light housing over each relay bay light and controls the luminous tube through the relay state.

Add `--render relay-cartridge.png --view iso --size 768` before the source argument for a studio preview. The source models in millimetres. GLB exports in metres and converts to Godot's Y-up orientation. The cartridge origin is centered on its overall bounds. Godot uses the same model on the rack and at the relay. The held view uses half scale to fit the camera composition.

The workbench and supply crate origins sit at the center of the footprint on the bottom face. The workbench serves as the shift desk and packing station. The supply crate appears at the packing station and the clinic parcel pickup. Both share the muted green enamel palette used in Velin's industrial fixtures.

The rowhouse doorframe uses the same floor-centered origin. Its clear opening is 1.728 m wide and 2.414 m high. Three quarter homes use the same frame and collision dimensions. The assembly reuses the workbench for both ballot stations and the existing light housing for the lamps project.

The steel locker and tool case use the same floor-centered origin. One locker model serves both the lending cabinet and private lockers. Godot reparents the same tool case node between a cabinet slot and the player's carried view when the Rust custody changes.

Use the project's usual Godot import and launch commands after rebuilding a model. Commit the source and GLB together. Keep collision and interaction in the owning Godot scene and Rust layouts.

The geometry and materials are original project assets authored in Sculta. The exporter is distributed independently under GPL-3.0-or-later. The project includes the authored source and exported mesh. [Sculta 0.4.6](https://github.com/wrong-nebula/sculta/releases/tag/v0.4.6) · [Sculta license](https://github.com/wrong-nebula/sculta/blob/v0.4.6/LICENSE)

## Velin district fixtures

The new signs, pipe runs, light housings, painted lines, canal and domestic objects use original metre-scale geometry authored in [the court kit](../frontends/godot/court/kit.gd), its street and room builders, [Civic Hall](../frontends/godot/civic_plaza.gd) and [Salt House](../frontends/godot/salt_house/pump_house.gd). Godot builds them at load time with the existing court, industrial and Salt House surfaces and models. The same kit batches fixed details independently of interactive items. No external reference artwork ships in these materials.

## Velin street and interior sound

Run `python3 asset_sources/court/district_audio.py` from the repository root to reproduce the seven original 22.05 kHz mono WAVs in `frontends/godot/assets/district`. The [generator](court/district_audio.py) uses seeded filtered noise, periodic tones, pressure envelopes and damped impacts. The six looping clips overlap their ends. The sliding door has a 430 ms travel followed by a ringing latch. Cartons and the relay switch reuse the original Foundry wood and steel contacts.

## East Quay pump sound

The original two-second mono pump loop is synthesized from periodic components with a pulsing pressure rhythm. Regenerate the WAV from the repository root with `python3 asset_sources/waterfront/pump_loop.py`. The Godot emitter applies the pitch and level for the pump's current mode. [Audio source](waterfront/pump_loop.py)

## Workwear character

The original Blender source builds a 1.73 m figure with a skinned armature and named idle, walk, carry and jump clips. The playable pawn, companion and pedestrians share the same GLB and apply coat variants in Godot. Rebuild the model from the repository root with Blender 4.3.

```sh
blender --background --factory-startup --python-exit-code 1 --python asset_sources/characters/workwear.py
```

The model's origin is at the feet. Its face points toward −Z in Godot, and the gameplay capsule remains part of the owning character scene. [Blender source](characters/workwear.py)

## Foundry 01 models and contact audio

The original workwear source exports the body, camera-filtered head, skinned canvas overvest and utility belt on a shared skeleton. The head shares the standard rig and remains visible in third person. The wardrobe meshes share the body pose and can be changed independently. Foundry uses the same workbench, crate, tool case, bench, locker, doorframe, monitor and luminaire as the district.

| Foundry model | Editable Sculta source | Export | Dimensions (X × Y × Z) |
|---|---|---|---|
| Office door | [Source](foundry/office_door.sculta) | [GLB](../frontends/godot/assets/foundry/office_door.glb) | 1.68 × 2.38 × 0.198 m |
| Fabrication press | [Source](foundry/fabrication_press.sculta) | [GLB](../frontends/godot/assets/foundry/fabrication_press.glb) | 3.28 × 2.346 × 1.40 m |

Both models were authored for Revolutions. The editable sources and exports are included with the project. Sculta’s GPL covers the authoring tool. They use a floor-centered origin. The door scene offsets the leaf half its width from the hinge. Rebuild with the Sculta 0.4.6 command above, using `asset_sources/foundry` and `frontends/godot/assets/foundry`.

Rebuild the original 22.05 kHz mono concrete, wood and steel contact samples with `python3 asset_sources/foundry/contact_audio.py`. The same spatial emitter pool serves footsteps, the hinged door and rigid-body impacts. [Editable audio source](foundry/contact_audio.py)

The workwear rig also exports an interchangeable service-cap head with a broad jaw and tied hair. Velin assigns silhouettes by stable resident ID, including modest height and shoulder-width differences. All heads use the camera head layer. The same Blender source authors separate run, lateral step, crouch and crouch-walk loops. Each uses the existing 13-bone rig, metre scale and feet origin. The pawn's temporary physical bones and grip targets are created in Godot.

Foundry's load-test bench reuses the named component meshes in `industrial/courtyard_bench.sculta`. The two detachable boards are `seat_front` and `seat_middle`. Preserve these names and individual mesh origins when exporting. The remaining slat and legs supply the damaged silhouette and colliders. Both configurations use the original bench materials.

The 2.4 m industrial guard rail uses original octagonal steel tubes, cast feet and joint sleeves. Its shared scene places a capsule-blocking collider at a floor-centred origin. East Quay and the Foundry vehicle apron use the same scene. Rebuild with `blender -b --factory-startup --python-exit-code 1 --python asset_sources/industrial/guard_rail.py`.

## Foundry signal game

The original induction hoop spans 0.24 m and uses a grip-centered origin. The receiver rosette spans 0.16 m with its origin against the chest. The Prism paddle has a three-cornered open frame and two raised crystal inserts. The equipment uses shared low-poly, metre-scale geometry and matte enamel, ceramic and brass materials. Godot attaches them to the workwear forearm and chest. Two short, original mono tones distinguish a sent signal and a returned signal by pitch contour. Rebuild the models with Blender 4.3 and the tones with Python 3.

```sh
blender -b --factory-startup --python-exit-code 1 -P asset_sources/foundry/signal_equipment.py
python3 asset_sources/foundry/signal_tones.py
```

The workwear source includes a third spectacle-wearing head, idle and signaling poses for the hoop game, and separate prone and supine rise clips. Godot samples the physical chest orientation after settling and blends the corresponding clip into the same skeleton.

## Salt House

The Salt House masonry, ribbed sheet, curfew notice and two discharge sounds are original procedural assets. Rebuild the PNGs with Python 3, Pillow and DejaVu Sans Bold installed. The WAV generator uses the Python standard library. The fork inductor, header tank, instrument panel and pump-house architecture use metre-scale Godot geometry in the scene source. The shift uses the shared workwear Blender export.

```sh
python3 asset_sources/salt_house/surfaces.py
python3 asset_sources/salt_house/discharge.py
blender -b --factory-startup --python-exit-code 1 -P asset_sources/characters/workwear.py
```

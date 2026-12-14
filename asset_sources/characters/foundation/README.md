# Ren · Salt House fitting

Base derived from [MakeHuman](https://github.com/makehumancommunity/makehuman/tree/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/makehuman/data) at a8bc2d54ff0ac92e78ff71431b1023eda42bf482. The body, eye and tights groups in 3dobjs/base.obj, the targets listed in base.py and rigs/default_weights.mhw are CC0. See LICENSE.ASSETS.md. Credit Manuel Bastioni, Data Collection AB, Joel Palmius, Jonas Hauquier and MakeHuman contributors. No MakeHuman application code is included. Set MH_DATA to the absolute path of that revision's makehuman/data. Run Blender 4.3.2 from this directory with `blender -b -P build.py -- clay` for Form.blend and the four anatomical plates. Keep +Y forward and Z up in metres.

## Rebuild and edit

Open Form.blend for the neutral cut and RenV2.blend for the clothed rig with packed image. Unmute one NLA track for playback at 24 fps. Edit the individual meshes and vertex groups directly or change the recipes below. Save hand edits separately before regenerating. Rebuilding overwrites the corresponding named files.

Use Python 3 with Pillow for the atlas and audit, and Blender with its bundled NumPy for authoring. Obtain the data by checking out the MakeHuman revision above. The environment variable points at the directory containing 3dobjs, targets and rigs. From this directory run each stage separately and inspect docs/media/foundation between stages.

```sh
export MH_DATA=/absolute/path/to/makehuman/makehuman/data
blender -b -P build.py -- clay
python3 atlas.py
blender -b -P build.py -- face
blender -b -P build.py -- dress
blender -b -P build.py -- export poses
blender -b -P build.py -- compare
blender -b -P build.py -- wire
python3 audit.py
python3 ../../../tools/prepare-godot.py
```

The original ImageGen concept in study.png supplies painted face, side, hair, brass and knit samples. atlas.py also reuses project paint from ../salt/Ren.png for canvas, hands, denim, leather and shoes. The eye is drawn separately. No reference screenshot pixels or emblems are baked. The original project asset terms still apply to the composite. Rebuild the atlas before exporting it. Godot extracts the embedded PNG during import. Commit the extracted PNG and both import sidecars with the GLB.

base.py fits the arms using the source shoulder, elbow and wrist reference points and blends rotations with the MakeHuman weights. For the dressed cut we omit covered skin and shape trousers over the tights cage. build.py uses the existing Panel helper for shaped sections. Adjust both sides of the jacket opening before applying thickness. The fitted meshes share one atlas with stacked islands. Inspect profile seams and the exposed inner collar after changing the landmarks. Retain Hand and Sleeve name prefixes and the Footwear and TrousersAndBoots names for first-person visibility.

## Rig migration

motion.extend inserts Spine, Neck, two clavicles, two wrists and two toes. Keep the 13 original names. Chest and Head pivots and several parent links change. Regenerate clips through workwear.clips and the refinement callback. For imported legacy actions, sample each original bone in armature space, apply its pose relative to its original rest to the new rest, then key the result relative to the evaluated new parent. Start added joints at rest and distribute the twist and roll before baking. Check hand and foot positions after runtime IK. Direct track copying across rigs can offset the chest and head.

Use the same DistrictFigure and pawn. The deform rig carries animation without runtime control bones. The existing physical proxies drive the major bones during a fall. The intervening deform joints inherit their simulated ancestors. The Grip morph bends the fingers together. SitDown can be played backwards for rising from a seat. Salt House has no seat command and only exercises this transition in the review file. The audit checks names, normalized weights and UV bounds. It cannot assess clipping or validate a new garment combination.

# Velin wardrobe source

Open Fittings.blend in Blender 4.3.2. It is an overlapping library in rest coordinates. Isolate a body prefix, a head, EyesBase, hair, hands and footwear. The Dock cut uses both DockJacket and Facings. Knot adds Chignon and Bob adds Bangs. The packed foundation atlas previews UVs. Godot applies the individual colours.

The dressed mesh, armature, weights, animation and atlas come from [Ren V2](../foundation/README.md). Its [MakeHuman data license](../foundation/LICENSE.ASSETS.md) is CC0. The V2 .blend already contains that fitted topology. The Salt House Panel helper provides additional layered shells. The four portraits in study.png were generated for Revolutions using ImageGen with RenV2.png as the reference. No outside clothing, motion packs, logos or reference screenshot pixels were imported. Original paint, models, derivative atlases and scripts remain under the project's existing terms. CC0 applies to the MakeHuman input.

From this directory with Pillow installed in Python 3 and the extension built, run

```sh
python3 bake.py
blender -b ../foundation/RenV2.blend -P fit.py
python3 audit.py
python3 ../../../tools/prepare-godot.py
```

This overwrites Fittings.blend, the eleven 512-square RGB atlases and the shared uncompressed GLB. Keep hand edits separately or incorporate them in fit.py. Preserve object names, skin bindings, atlas orientation and all import sidecars. The original complete-model pipeline remains unchanged. Blender's optional Draco module is unused. The exporter validates the reduced meshes after modifier application. Inspect the resulting deformations in Godot after editing.

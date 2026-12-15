# Salt House wardrobe

The four resident Blender files contain the editable meshes, packed image, rest armature, skin weights, hand-grip shape keys and sixteen NLA tracks. Each exported resident uses one instance of the same rest skeleton. Ren, Mara and Orra appear in the shift. Rigger is a protective-clothing configuration for the neutral studio. The original workwear GLB remains the comparison model and serves the earlier districts.

## Sources and rights

The mesh profiles, face topology, UV layouts, skinning, grip shapes, wardrobe recipes and equipment exteriors were authored for Revolutions in this development cycle. The rig and animation clips derive from the project's workwear source. OpenAI ImageGen produced the original fictional faces, tailoring and material studies in `paint.png`, `swatch-paint.png` and `finish-paint.png`. The two bake scripts crop, downsample and assign those studies to UV regions. The Beta Decay screenshots were visual references. None of their pixels, logos or character designs are distributed in these assets. These files are supplied as project assets. The repository has no public asset licence granting third-party redistribution.

## Rebuild

From the repository root, use Blender 4.3.2 and Python 3 with Pillow. The Blender Python used for the equipment exporter must also be able to import Pillow.

```sh
python3 asset_sources/characters/salt/atlases.py
blender -b -P asset_sources/characters/salt/residents.py
blender -b -P asset_sources/characters/salt/equipment.py
python3 asset_sources/characters/salt/check_exports.py
python3 tools/prepare-godot.py
```

The check reads the runtime GLBs, compares their joint order and animation names to workwear, checks UV bounds and normalized skin weights, counts indexed triangles and draws the UV sheet. Packed Blender sources can also be edited directly. Regeneration rebuilds the named sources and exports from the scripts.

## Fit and assembly

Use metres with the floor at zero, Blender +Y forward, Z up. Keep bone names, rest matrices and mesh object transforms in character space. Shape shoulders, knees, jaw and garment hems in mesh space. Blend at the elbows, knees and waist. Keep solid footwear weighted to its foot. The `Grip` shape curls each hand on its forearm bone. The controller applies it to both hands during handling.

A mesh carries a `wardrobe_slot` property. The torso slot is `Outerwear`. Left and right sleeves and hands have individual slots. Hair, headwear, footwear, trousers, belt, quilted vest and pockets can travel independently with their original material. A separate outfit export shares the controller and animation library. To make a studio combination from the saved sources:

```sh
blender -b -P asset_sources/characters/salt/assemble.py -- Ren /tmp/porter.glb Headwear=Rigger Belt=Orra
```

Use a writable absolute output path on Windows. Set an optional slot to an empty donor to remove it. Pair both sleeves with the coat donor for matching dye. Select hand meshes from Mara or Rigger for gloves. Mesh breadth varies around fixed joints. Long garments need a crouch and walk inspection after a swap. The recipes establish fitted combinations; arbitrary combinations may intersect.

## Surface conventions

The 512-square resident atlas gives the front face a 192-square region and the garment front a 256-square region. Separate areas carry nape and temples, hair, cuffs, glove backs, boot laces, the coat back, pockets and trouser knees. Mirrored and stacked islands intentionally reuse cloth. The colour texture node uses nearest sampling. Keep the nose and chin legible in profile and stitch lines wide enough to survive a gameplay camera. The two 256-square hardware atlases carry walnut, blued steel, polymer and alloy. Editable equipment profiles stay separate in Blender. The runtime exporter applies edge bevels and batches the exterior by material.

Use the Godot studio for neutral-light review. Set `SALT_CAPTURE` to an existing absolute output directory and run `godot --path frontends/godot --resolution 1152x720 --script salt_house/portrait_studio.gd`. The studio loads the same exported GLBs as the playable scene. [Rendered review](../../../docs/CHARACTER_ART_CYCLE.md)

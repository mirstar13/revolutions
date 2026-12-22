# Mira Venn for Velin v8

Work from the repository root with Sculta 0.4.7, Blender 4.3.2 and Python 3 with Pillow and NumPy. Keep both executables on PATH. The Blender script invokes Sculta and uses Blender's bundled Python. The paint script runs in system Python. Use the existing locked debug extension for import.

```sh
python3 asset_sources/characters/mira/paint.py
blender -b asset_sources/characters/population/Fittings.blend --python-exit-code 1 -P asset_sources/characters/mira/build.py
python3 asset_sources/characters/population/audit.py
python3 tools/prepare-godot.py
```

These write only Mira.glb, MiraDock.png, MiraVenn.png and MiraDenim.png in the people bank before import. Keep their import sidecars with generated LODs disabled on the mesh and mipmaps enabled on the textures. The paths in both scripts are relative to source. No external portrait, cached OBJ or network access is needed. Leave the shared population generators alone.

Edit the six Z-up lofts in [dock.sculta](dock.sculta) in metres. Inspect the closed forms with `sculta eval --strict --scene --render ../study.png asset_sources/characters/mira/dock.sculta` from the root, writing the study outside Git. [build.py](build.py) reads Sculta's OBJ quads in section order, opens the front and hairline, forms the cloth edges, adds trim, sculpts the face and assigns UVs and weights. Change section counts only together with those cuts. For interactive inspection open the source blend, run the script with its own file path and inspect the resulting rest meshes before closing. Godot supplies the final materials.

The shared [population source and licenses](../population/README.md) cover the starting rig, topology and painted islands. The CC0 MakeHuman base remains subject to [the foundation provenance](../foundation/README.md). [paint.py](paint.py) uses the existing freckle, oxide and RenV2 textures with original procedural paint. The three dedicated atlases replace the bound materials on Mira, including the new hands and shared lace boots.

[Hands](hands.py) builds three resolutions from the Sculta palm sections and swept digits. Grip fits the Kestrel. Cradle wraps the case corners. Coordinates are millimetres relative to the wrist sockets in workwear_contacts.gd. Rotating the wrist about X by a quarter turn takes the Blender rest coordinates into the prop frame. The first sleeve overlap blends onto the forearm. Run `bash tools/test-godot.sh mira_smoke` to exercise stow, fire, pickup, release and both morphs after detail changes.

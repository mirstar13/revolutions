"""Rebind selected wardrobe slots from donor .blend files to one resident rig.

blender -b -P assemble.py -- Ren /tmp/porter.glb Headwear=Rigger Belt=Orra
Run residents.py first. An empty donor removes an optional slot, e.g. Belt=.
"""
from pathlib import Path
import sys
import bpy

source=Path(__file__).resolve().parent
base,output,*choices=sys.argv[sys.argv.index("--")+1:]
bpy.ops.wm.open_mainfile(filepath=str(source/(base+".blend")))
rig=next(o for o in bpy.context.scene.objects if o.type=="ARMATURE")
for choice in choices:
    slot,donor=choice.split("=",1)
    if donor:
        # Read donor objects separately. Preserve their packed images, UVs and weights.
        with bpy.data.libraries.load(str(source/(donor+".blend"))) as (library,loaded):
            loaded.objects=library.objects
        parts=[o for o in loaded.objects if o and o.type=="MESH" and o.get("wardrobe_slot")==slot]
        if not parts:
            raise ValueError(f"{donor} has no {slot} mesh")
    else:
        parts=[]
    for obj in list(rig.children):
        if obj.get("wardrobe_slot")==slot:
            bpy.data.objects.remove(obj,do_unlink=True)
    for part in parts:
        bpy.context.collection.objects.link(part)
        part.parent=rig
        part.modifiers["Resident skin"].object=rig
        if slot=="FaceAndHair":
            part.name="FaceAndHair"
bpy.ops.export_scene.gltf(filepath=str(Path(output).resolve()),export_animation_mode="NLA_TRACKS",
                          use_active_scene=True,export_force_sampling=True)

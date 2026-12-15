"""Original 2.4 m painted steel rail with cast feet. Blender 4.3, metre units."""
from pathlib import Path
import bpy
from mathutils import Vector

bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete()
steel = bpy.data.materials.new("Weathered green enamel")
steel.diffuse_color = (0.13, 0.21, 0.18, 1)
iron = bpy.data.materials.new("Cast iron")
iron.diffuse_color = (0.11, 0.12, 0.10, 1)


def tube(name, start, end, radius, material):
    axis = Vector(end) - Vector(start)
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=radius, depth=axis.length,
                                        location=(Vector(start) + Vector(end)) / 2)
    piece = bpy.context.object
    piece.name = name
    piece.rotation_euler = axis.to_track_quat("Z", "Y").to_euler()
    piece.data.materials.append(material)


for x in (-1.12, 1.12):
    tube("Anchor shoe", (x, 0, 0), (x, 0, 0.08), 0.115, iron)
    tube("Upright", (x, 0, 0.08), (x, 0, 1.04), 0.044, steel)
for h, r in [(0.51, 0.028), (1.02, 0.045)]:
    tube("Cross rail", (-1.20, 0, h), (1.20, 0, h), r, steel)
    for x in (-1.12, 1.12):
        tube("Joint sleeve", (x - 0.052, 0, h), (x + 0.052, 0, h), r + 0.008, iron)

out = Path(__file__).resolve().parents[2] / "frontends/godot/assets/industrial/models/guard_rail.glb"
bpy.ops.export_scene.gltf(filepath=str(out), export_format="GLB")

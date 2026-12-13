"""Generate original Foundry induction-game equipment in metre units."""
from math import pi
from pathlib import Path
import bpy

ROOT = Path(__file__).resolve().parents[2] / "frontends/godot/assets/foundry"


def material(name, rgb):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*rgb, 1)
    return mat


def part(name, mat):
    obj = bpy.context.object
    obj.name = name
    obj.data.materials.append(mat)
    return obj


def hoop(name, radius, thickness, at, mat):
    bpy.ops.mesh.primitive_torus_add(major_segments=16, minor_segments=6,
        major_radius=radius, minor_radius=thickness, location=at)
    return part(name, mat)


def stud(name, radius, depth, at, mat, sides=8):
    bpy.ops.mesh.primitive_cylinder_add(vertices=sides, radius=radius, depth=depth, location=at)
    return part(name, mat)


def export(name):
    bpy.ops.export_scene.gltf(filepath=str(ROOT / (name + ".glb")), export_format="GLB")
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()


bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete()
shell = material("Slate enamel", (0.12, 0.18, 0.18))
trim = material("Aged brass", (0.48, 0.32, 0.14))
coil = material("Ceramic winding", (0.35, 0.64, 0.58))
dial = material("Indicator ivory", (0.78, 0.71, 0.50))

# A handheld, open loop with two grip saddles and a calibration dial.
hoop("Loop housing", 0.105, 0.017, (0, 0.104, 0), shell)
hoop("Contact winding", 0.095, 0.006, (0, 0.104, 0.012), coil)
for side in [-1, 1]:
    stud("Grip saddle", 0.026, 0.033, (side * 0.052, 0.014, 0), trim)
handle = stud("Grip", 0.020, 0.095, (0, 0.008, 0), shell)
handle.rotation_euler.y = pi / 2
stud("Trim dial", 0.030, 0.013, (0, 0.196, 0.015), trim)
stud("Trim inset", 0.021, 0.009, (0, 0.196, 0.023), dial)
export("induction_hoop")

# A receiver rosette with three raised stud bars, legible without color.
stud("Insulated backing", 0.080, 0.018, (0, 0, 0), shell)
hoop("Receiving coil", 0.063, 0.010, (0, 0, 0.011), trim)
stud("Locator face", 0.049, 0.015, (0, 0, 0.012), coil)
for x in [-0.020, 0, 0.020]:
    stud("Index mark", 0.005, 0.012, (x, 0, 0.024), dial)
export("receiver_rosette")

# The second game paddle has a three-cornered open frame and two stacked crystals.
for a, b in [((-0.090, 0.042), (0.090, 0.042)), ((0.090, 0.042), (0, 0.223)), ((0, 0.223), (-0.090, 0.042))]:
    from math import atan2, hypot
    dx, dy = b[0] - a[0], b[1] - a[1]
    edge = stud("Ceramic frame edge", 0.012, hypot(dx, dy), ((a[0]+b[0])/2, (a[1]+b[1])/2, 0), coil, 6)
    edge.rotation_euler = (pi/2, 0, atan2(dx, -dy))
stud("Grip socket", 0.030, 0.035, (0, 0.034, 0), trim)
handle = stud("Paddle grip", 0.020, 0.088, (0, 0, 0), shell)
handle.rotation_euler.y = pi/2
for y, size in [(0.088, 0.028), (0.145, 0.021)]:
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=size, location=(0, y, 0))
    crystal = part("Resonator insert", dial)
    crystal.scale = (1, 1.4, 0.65)
# Faceted pulse-projector housing with a suspended prism at the open nose.
housing = stud("Faceted projector housing", 0.045, 0.20, (0, 0.092, -0.024), shell, 6)
housing.rotation_euler.x = pi / 2
for x in [-0.037, 0.037]:
    runner = stud("Glazed side runner", 0.012, 0.22, (x, 0.15, -0.016), trim, 5)
    runner.rotation_euler.x = pi / 2
grip = stud("Angled palm grip", 0.031, 0.105, (0, 0.019, -0.066), shell, 5)
grip.rotation_euler.x = -0.32
export("prism_paddle")

"""Build the original Velin workwear figure, rig and clips for Godot."""

from collections import defaultdict
from math import cos, sin, tau
from pathlib import Path

import bpy


def material(name, color):
    result = bpy.data.materials.new(name)
    result.use_nodes = True
    shader = result.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Roughness"].default_value = 0.88
    return result


class FigureMesh:
    def __init__(self):
        self.vertices = []
        self.faces = []
        self.face_materials = []
        self.groups = defaultdict(list)

    def section(self, bone, surface, rings, sides=8):
        # A tapered polygon section is skinned to the bone at its joint.
        first = len(self.vertices)
        for x, y, z, width, depth in rings:
            for side in range(sides):
                angle = tau * (side + 0.5) / sides
                self.vertices.append((x + width * cos(angle), y + depth * sin(angle), z))
                self.groups[bone].append(len(self.vertices) - 1)
        self.faces.append(tuple(reversed(range(first, first + sides))))
        for lower_ring in range(len(rings) - 1):
            low = first + lower_ring * sides
            high = low + sides
            for side in range(sides):
                following = (side + 1) % sides
                self.faces.append((low + side, low + following, high + following, high + side))
        self.faces.append(tuple(range(len(self.vertices) - sides, len(self.vertices))))
        self.face_materials.extend([surface] * (2 + (len(rings) - 1) * sides))

    def object(self, rig, materials, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices, [], self.faces)
        mesh.update()
        actor = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(actor)
        for surface in materials:
            mesh.materials.append(surface)
        for polygon, surface in zip(mesh.polygons, self.face_materials):
            polygon.material_index = surface
        for bone, vertices in self.groups.items():
            actor.vertex_groups.new(name=bone).add(vertices, 1.0, "REPLACE")
        skin = actor.modifiers.new("Workwear skin", "ARMATURE")
        skin.object = rig
        actor.parent = rig


def armature():
    bones = bpy.data.armatures.new("Workwear rig")
    rig = bpy.data.objects.new("Resident", bones)
    bpy.context.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")

    def bone(name, start, end, parent=None):
        joint = bones.edit_bones.new(name)
        joint.head = start
        joint.tail = end
        if parent:
            joint.parent = bones.edit_bones[parent]

    bone("Hips", (0, 0, 0.92), (0, 0, 1.02))
    bone("Chest", (0, 0, 1.02), (0, 0, 1.39), "Hips")
    bone("Head", (0, 0, 1.42), (0, 0, 1.69), "Chest")
    for sign, side in [(-1, "L"), (1, "R")]:
        shoulder = (sign * 0.225, 0, 1.38)
        elbow = (sign * 0.258, 0, 1.135)
        wrist = (sign * 0.262, 0, 0.925)
        hip = (sign * 0.111, 0, 0.94)
        knee = (sign * 0.111, 0.012, 0.52)
        ankle = (sign * 0.111, 0, 0.115)
        bone("UpperArm." + side, shoulder, elbow, "Chest")
        bone("Forearm." + side, elbow, wrist, "UpperArm." + side)
        bone("Thigh." + side, hip, knee, "Hips")
        bone("Shin." + side, knee, ankle, "Thigh." + side)
        bone("Foot." + side, ankle, (ankle[0], 0.14, 0.07), "Shin." + side)
    bpy.ops.object.mode_set(mode="OBJECT")
    for joint in rig.pose.bones:
        joint.rotation_mode = "XYZ"
    return rig


def workwear(rig):
    mesh = FigureMesh()
    trousers = FigureMesh()
    head = FigureMesh()
    vest = FigureMesh()
    belt = FigureMesh()
    coat, fabric, leather, skin, hair, pin, canvas, webbing = range(8)
    materials = [
        material("Workwear", (0.18, 0.26, 0.24)),
        material("Trousers", (0.084, 0.107, 0.111)),
        material("Boots", (0.069, 0.055, 0.041)),
        material("Skin", (0.51, 0.32, 0.20)),
        material("Hair and trim", (0.052, 0.039, 0.032)),
        material("Safety brass", (0.50, 0.34, 0.15)),
        material("Ochre canvas", (0.52, 0.32, 0.15)),
        material("Utility webbing", (0.24, 0.21, 0.16)),
    ]
    trousers.section("Hips", fabric, [(0, 0, 0.87, 0.195, 0.104), (0, 0, 1.00, 0.19, 0.108)])
    mesh.section("Chest", coat, [(0, 0, 0.965, 0.192, 0.106), (0, 0, 1.29, 0.218, 0.128), (0, 0, 1.38, 0.218, 0.105), (0, 0, 1.42, 0.107, 0.079)])
    mesh.section("Chest", hair, [(0, 0.02, 1.375, 0.106, 0.081), (0, 0.015, 1.435, 0.088, 0.066)])
    mesh.section("Chest", hair, [(0, 0.107, 1.03, 0.009, 0.011), (0, 0.121, 1.31, 0.009, 0.01), (0, 0.097, 1.381, 0.008, 0.01)], 4)
    mesh.section("Chest", pin, [(-0.10, 0.114, 1.255, 0.03, 0.013), (-0.10, 0.118, 1.278, 0.03, 0.012)], 4)
    head.section("Head", skin, [(0, 0.014, 1.39, 0.066, 0.057), (0, 0.025, 1.47, 0.118, 0.085), (0, 0.009, 1.60, 0.139, 0.113), (0, -0.003, 1.686, 0.111, 0.092)])
    head.section("Head", hair, [(0, -0.025, 1.607, 0.139, 0.099), (0, -0.015, 1.697, 0.139, 0.112), (0, -0.014, 1.729, 0.106, 0.088)])
    head.section("Head", skin, [(0, 0.106, 1.515, 0.019, 0.022), (0, 0.104, 1.565, 0.021, 0.016)], 4)
    for sign, side in [(-1, "L"), (1, "R")]:
        head.section("Head", hair, [(sign * 0.056, 0.105, 1.565, 0.017, 0.012), (sign * 0.056, 0.107, 1.576, 0.016, 0.012)], 4)
        mesh.section("UpperArm." + side, coat, [(sign * 0.257, 0, 1.12, 0.065, 0.081), (sign * 0.226, 0, 1.37, 0.084, 0.091), (sign * 0.215, 0, 1.40, 0.071, 0.073)])
        mesh.section("Forearm." + side, coat, [(sign * 0.262, 0, 0.938, 0.050, 0.058), (sign * 0.258, 0, 1.152, 0.064, 0.081)])
        mesh.section("Forearm." + side, skin, [(sign * 0.262, 0.014, 0.859, 0.039, 0.043), (sign * 0.262, 0, 0.952, 0.046, 0.050)])
        trousers.section("Thigh." + side, fabric, [(sign * 0.111, 0.009, 0.505, 0.074, 0.075), (sign * 0.108, 0, 0.965, 0.093, 0.097)])
        trousers.section("Shin." + side, fabric, [(sign * 0.111, 0, 0.128, 0.061, 0.067), (sign * 0.111, 0.015, 0.541, 0.072, 0.077)])
        trousers.section("Foot." + side, leather, [(sign * 0.111, 0.048, 0.0, 0.078, 0.137), (sign * 0.111, 0.042, 0.067, 0.077, 0.125), (sign * 0.111, -0.005, 0.173, 0.065, 0.073)])
    vest.section("Chest", canvas, [
        (0, 0.006, 1.034, 0.222, 0.127),
        (0, 0.006, 1.267, 0.234, 0.145),
        (0, 0.006, 1.361, 0.231, 0.121),
        (0, 0.006, 1.389, 0.117, 0.100),
    ])
    for side in (-1, 1):
        # Box pleats, flap edges and brass studs separate the vest from the sleeves.
        x = side * 0.115
        vest.section("Chest", webbing, [(x,0.122,1.12,0.064,0.011),(x,0.129,1.22,0.065,0.014)],4)
        vest.section("Chest", canvas, [(x,0.14,1.195,0.068,0.012),(x,0.14,1.225,0.070,0.012)],4)
        vest.section("Chest", pin, [(x,0.152,1.201,0.009,0.006),(x,0.152,1.214,0.009,0.006)],6)
        vest.section("Chest", webbing, [(side*0.165,0.081,1.286,0.019,0.014),(side*0.134,0.073,1.382,0.018,0.012)],4)
        mesh.section("UpperArm."+("L" if side < 0 else "R"),webbing,[(side*0.245,0,1.196,0.076,0.087),(side*0.242,0,1.217,0.077,0.089)])
    vest.section("Chest", leather, [(0,0.121,1.04,0.01,0.012),(0,0.143,1.268,0.01,0.013),(0,0.104,1.38,0.01,0.013)],4)
    belt.section("Hips", webbing, [(0, 0, 0.914, 0.205, 0.113), (0, 0, 0.966, 0.204, 0.114)])
    belt.section("Hips", webbing, [(0.131, 0.082, 0.881, 0.062, 0.048), (0.131, 0.082, 0.979, 0.065, 0.048)], 4)
    mesh.object(rig, materials, "Workwear")
    trousers.object(rig, materials, "TrousersAndBoots")
    # Lip, lower eyelids and ears catch the side light on the pump floor.
    head.section("Head", leather, [(0, 0.109, 1.487, 0.031, 0.005), (0, 0.111, 1.492, 0.027, 0.005)], 6)
    for side in (-1, 1):
        head.section("Head", skin, [(side * 0.123, 0, 1.52, 0.015, 0.017), (side * 0.132, 0, 1.561, 0.019, 0.024), (side * 0.128, 0, 1.577, 0.014, 0.018)], 6)
        head.section("Head", webbing, [(side * 0.055, 0.106, 1.58, 0.027, 0.009), (side * 0.055, 0.104, 1.586, 0.021, 0.008)], 5)
    head.object(rig, materials, "FaceAndHair")
    # Second head has a broader jaw, tied hair and a worn service cap.
    broad = FigureMesh()
    broad.section("Head", skin, [(0, 0.008, 1.39, 0.073, 0.062), (0, 0.02, 1.47, 0.134, 0.099), (0, 0, 1.61, 0.145, 0.115), (0, 0, 1.67, 0.125, 0.10)])
    broad.section("Head", hair, [(0, -0.084, 1.42, 0.063, 0.046), (0, -0.116, 1.54, 0.083, 0.079), (0, -0.08, 1.63, 0.127, 0.089)])
    broad.section("Head", webbing, [(0, 0, 1.603, 0.153, 0.129), (0, 0, 1.684, 0.148, 0.124), (0, 0, 1.712, 0.102, 0.093)])
    broad.section("Head", canvas, [(0, 0.085, 1.602, 0.138, 0.104), (0, 0.085, 1.615, 0.138, 0.104)])
    broad.section("Head", skin, [(0, 0.111, 1.505, 0.028, 0.027), (0, 0.102, 1.558, 0.023, 0.021)], 4)
    for sign in (-1, 1):
        broad.section("Head", hair, [(sign * 0.058, 0.104, 1.558, 0.021, 0.012), (sign * 0.058, 0.105, 1.571, 0.018, 0.012)], 4)
    # Lip, lower eyelids and ears catch the side light on the pump floor.
    broad.section("Head", leather, [(0, 0.109, 1.487, 0.031, 0.005), (0, 0.111, 1.492, 0.027, 0.005)], 6)
    for side in (-1, 1):
        broad.section("Head", skin, [(side * 0.123, 0, 1.52, 0.015, 0.017), (side * 0.132, 0, 1.561, 0.019, 0.024), (side * 0.128, 0, 1.577, 0.014, 0.018)], 6)
        broad.section("Head", webbing, [(side * 0.055, 0.106, 1.58, 0.027, 0.009), (side * 0.055, 0.104, 1.586, 0.021, 0.008)], 5)
    broad.object(rig, materials, "ServiceCapHead")
    # Narrow face and swept-back hair; geometric spectacle rims read in profile.
    optician = FigureMesh()
    optician.section("Head", skin, [(0, 0.01, 1.395, 0.057, 0.057), (0, 0.021, 1.48, 0.105, 0.090), (0, 0, 1.61, 0.129, 0.105), (0, 0, 1.71, 0.084, 0.085)])
    optician.section("Head", hair, [(0, -0.035, 1.60, 0.13, 0.09), (0, -0.026, 1.696, 0.117, 0.104), (0, -0.041, 1.742, 0.072, 0.071)])
    optician.section("Head", skin, [(0, 0.11, 1.50, 0.017, 0.030), (0, 0.095, 1.57, 0.016, 0.026)], 5)
    for sign in (-1, 1):
        for z in (1.552, 1.587):
            optician.section("Head", webbing, [(sign * 0.054, 0.105, z, 0.038, 0.009), (sign * 0.054, 0.105, z + 0.007, 0.038, 0.009)], 4)
        for x in (0.023, 0.086):
            optician.section("Head", webbing, [(sign * x, 0.105, 1.552, 0.005, 0.008), (sign * x, 0.105, 1.592, 0.005, 0.008)], 4)
        optician.section("Head", hair, [(sign * 0.054, 0.103, 1.567, 0.011, 0.011), (sign * 0.054, 0.103, 1.577, 0.011, 0.011)], 4)
    # Lip, lower eyelids and ears catch the side light on the pump floor.
    optician.section("Head", leather, [(0, 0.109, 1.487, 0.031, 0.005), (0, 0.111, 1.492, 0.027, 0.005)], 6)
    for side in (-1, 1):
        optician.section("Head", skin, [(side * 0.123, 0, 1.52, 0.015, 0.017), (side * 0.132, 0, 1.561, 0.019, 0.024), (side * 0.128, 0, 1.577, 0.014, 0.018)], 6)
        optician.section("Head", webbing, [(side * 0.055, 0.106, 1.58, 0.027, 0.009), (side * 0.055, 0.104, 1.586, 0.021, 0.008)], 5)
    optician.object(rig, materials, "SpectacleHead")
    vest.object(rig, materials, "CanvasVest")
    belt.object(rig, materials, "UtilityBelt")


def clips(rig, refine=None, extra=()):
    rig.animation_data_create()
    for name in ("Idle", "Walk", "CarryIdle", "Carry", "Jump", "Run", "Crouch", "CrouchWalk", "Sidestep", "SignalReady", "SignalPulse", "InductorReady", "InductorWalk", "InductorKick", "RiseProne", "RiseSupine") + extra:
        action = bpy.data.actions.new(name)
        rig.animation_data.action = action
        for frame in range(0, 25, 2 if refine else 4):
            phase = tau * frame / 24
            for joint in rig.pose.bones:
                joint.rotation_euler = (0, 0, 0)
                joint.location = (0, 0, 0)
            rig.pose.bones["Chest"].rotation_euler.z = sin(phase) * 0.026
            for sign, side in [(-1, "L"), (1, "R")]:
                stride = sign * sin(phase)
                joints = rig.pose.bones
                if name in {"Idle", "CarryIdle"}:
                    joints["Chest"].rotation_euler.x = 0.018 + 0.011*cos(phase)
                    joints["Head"].rotation_euler.z = -0.014*sin(phase)
                    joints["Forearm." + side].rotation_euler.x = 0.13 + sign*0.04
                if name in {"Walk", "Carry", "InductorWalk"}:
                    joints["Thigh." + side].rotation_euler.x = stride * 0.40
                    joints["Shin." + side].rotation_euler.x = max(0, stride) * -0.55
                    joints["UpperArm." + side].rotation_euler.x = -stride * 0.35
                    joints["Forearm." + side].rotation_euler.x = 0.15
                if name == "Run":
                    joints["Chest"].rotation_euler.x = -0.13
                    joints["Thigh." + side].rotation_euler.x = stride * 0.74
                    joints["Shin." + side].rotation_euler.x = -0.29 - max(0, stride) * 0.77
                    joints["UpperArm." + side].rotation_euler.x = -stride * 0.62
                    joints["Forearm." + side].rotation_euler.x = 0.88
                if name in {"Crouch", "CrouchWalk"}:
                    swing = 0.22 * stride if name == "CrouchWalk" else 0
                    joints["Hips"].location.y = -0.30
                    joints["Thigh." + side].rotation_euler.x = 0.87 + swing
                    joints["Shin." + side].rotation_euler.x = -1.55 - swing
                    joints["Foot." + side].rotation_euler.x = 0.68
                    joints["Chest"].rotation_euler.x = -0.20
                if name == "Sidestep":
                    joints["Thigh." + side].rotation_euler.z = sin(phase) * 0.30
                    joints["Shin." + side].rotation_euler.x = -max(0, stride) * 0.26
                if name in {"Carry", "CarryIdle"}:
                    joints["UpperArm." + side].rotation_euler.x = 0.42
                    joints["Forearm." + side].rotation_euler.x = 0.82
                if name.startswith("Inductor"):
                    kick = (1 - cos(phase)) * 0.5 if name == "InductorKick" else 0
                    rock = 0.045 * stride if name == "InductorWalk" else 0
                    joints["Chest"].rotation_euler.z = -0.07 + 0.02*sin(phase)
                    joints["UpperArm."+side].rotation_euler.x = (1.11 if side=="R" else 1.04) + rock + 0.11*kick
                    joints["UpperArm."+side].rotation_euler.z = -sign * (0.25 if side=="R" else 0.42)
                    joints["Forearm."+side].rotation_euler.x = (0.61 if side=="R" else 0.76) + 0.19*kick
                if name in {"SignalReady", "SignalPulse"}:
                    sweep = (1 - cos(phase)) * 0.5 if name == "SignalPulse" else 0
                    if side == "R":
                        joints["UpperArm.R"].rotation_euler.x = 1.26 + 0.22 * sweep
                        joints["UpperArm.R"].rotation_euler.z = 0.18 - 0.13 * sweep
                        joints["Forearm.R"].rotation_euler.x = 0.84 - 0.16 * sweep
                    else:
                        joints["Forearm.L"].rotation_euler.x = 0.31
                if name in {"RiseProne", "RiseSupine"}:
                    fold = (1 + cos(phase / 2)) * 0.5
                    face_down = name == "RiseProne"
                    joints["Hips"].location.y = -0.50 * fold
                    joints["Hips"].rotation_euler.x = (-0.74 if face_down else 0.92) * fold
                    joints["Thigh." + side].rotation_euler.x = fold * (1.04 if sign < 0 else 0.72)
                    joints["Shin." + side].rotation_euler.x = -1.60 * fold
                    joints["Chest"].rotation_euler.x = -0.30 * fold
                    joints["UpperArm." + side].rotation_euler.x = (1.20 if face_down else -0.61) * fold
                    joints["Forearm." + side].rotation_euler.x = (0.30 if face_down else 0.74) * fold
                if name == "Jump":
                    joints["Thigh." + side].rotation_euler.x = sign * 0.28
                    joints["Shin." + side].rotation_euler.x = -0.45
                    joints["UpperArm." + side].rotation_euler.x = 0.55
            if refine:
                refine(joints, name, phase)
            for joint in rig.pose.bones:
                joint.keyframe_insert("rotation_euler", frame=frame)
                joint.keyframe_insert("location", frame=frame)
        rig.animation_data.action = None
        track = rig.animation_data.nla_tracks.new()
        track.name = name
        track.strips.new(name, 0, action)


def main():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    bpy.context.scene.render.fps = 24
    rig = armature()
    workwear(rig)
    clips(rig)
    root = Path(__file__).resolve().parents[2]
    output = root / "frontends/godot/assets/characters/workwear.glb"
    output.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(output), export_format="GLB", export_animation_mode="NLA_TRACKS",
        export_force_sampling=True, export_animations=True,
    )


if __name__ == "__main__":
    main()

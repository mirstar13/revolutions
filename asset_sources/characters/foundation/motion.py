"""Rest extensions and stride pass over the shared workwear library."""

import bpy
from math import sin, cos, pi


def extend(rig):
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    bones = rig.data.edit_bones

    def add(name, a, b, parent, child=None):
        bone = bones.new(name)
        bone.head = a
        bone.tail = b
        bone.parent = bones[parent]
        if child:
            bones[child].parent = bone

    add("Spine", (0, 0, 1.016), (0, 0, 1.14), "Hips", "Chest")
    bones["Chest"].head.z = 1.14
    add("Neck", (0, 0, 1.422), (0, 0, 1.535), "Chest", "Head")
    bones["Head"].head.z = 1.535
    bones["Head"].tail.z = 1.749
    for s, k in [(-1, ".L"), (1, ".R")]:
        add("Clavicle" + k, (s * 0.042, 0, 1.4), (s * 0.208, 0, 1.38), "Chest", "UpperArm" + k)
        add("Wrist" + k, (s * 0.269, 0.009, 0.932), (s * 0.269, 0.009, 0.844), "Forearm" + k)
        add("Toe" + k, (s * 0.111, 0.132, 0.047), (s * 0.111, 0.202, 0.04), "Foot" + k)
    bpy.ops.object.mode_set(mode="OBJECT")
    for b in rig.pose.bones:
        b.rotation_mode = "XYZ"


def refine(j, name, p):
    hips = j["Hips"]
    chest = j["Chest"].rotation_euler
    spine = j["Spine"].rotation_euler
    neck = j["Neck"].rotation_euler
    run = name == "Run"
    crouch = name in ("CrouchWalk", "Crouch")
    travel = name in ("Walk", "Carry", "InductorWalk", "Run", "CrouchWalk", "Sidestep")
    seated = name == "SitDown"
    rest = name in ("Idle", "CarryIdle", "InductorReady")
    if rest:
        chest.x = -0.023 + 0.015 * cos(p)
        spine.x = -0.016 + 0.009 * cos(p)
        hips.location.x = 0.009 * sin(p)
        neck.x = 0.032 - 0.014 * cos(p)
    if travel:
        hips.location.y = (-0.245 if crouch else -0.024) - (0.035 if run else 0.017) * cos(2 * p)
        hips.location.x = 0.022 * sin(p)
        hips.rotation_euler.y = 0.073 * cos(p)
        spine.y = -0.09 * cos(p)
        chest.y = -0.065 * cos(p)
        spine.x = -0.09 if run else -0.047
        neck.x = -0.68 * (chest.x + spine.x)
    if seated:
        t = 0.5 - 0.5 * cos(p * 0.5)
        hips.location.y = -0.418 * t
        hips.location.z = 0.272 * t
        spine.x = -0.32 * sin(pi * t)
        chest.x = -0.19 * sin(pi * t)
    if name.startswith("Rise"):
        spine.x = -0.19 * sin(p / 2)
        neck.x = 0.14 * sin(p / 2)
    for s, k in [(-1, ".L"), (1, ".R")]:
        thigh = j["Thigh" + k].rotation_euler
        shin = j["Shin" + k].rotation_euler
        foot = j["Foot" + k].rotation_euler
        wrist = j["Wrist" + k].rotation_euler
        arm = j["UpperArm" + k].rotation_euler
        collar = j["Clavicle" + k].rotation_euler
        if travel:
            stride = s * cos(p)
            swing = max(0, -s * sin(p))
            flex = 0.13 + (0.96 if run else 0.68) * swing**2
            arc = 0.66 if run else 0.415
            if crouch:
                flex = 1.44 + 0.24 * swing
                arc = 0.292
            thigh.x = flex * 0.5 + (0 if name == "Sidestep" else arc * stride)
            if name == "Sidestep":
                thigh.z = -stride * 0.318
            shin.x = -flex
            foot.x = -thigh.x - shin.x - 0.32 * swing
            j["Toe" + k].rotation_euler.x = 0.2 * swing
            collar.x = -0.075 * stride
            if name in ("Walk", "Run", "Sidestep", "CrouchWalk"):
                arm.x = -stride * (0.64 if run else 0.32) - (0.36 if run else 0.06)
                j["Forearm" + k].rotation_euler.x = (1.03 if run else 0.21) + s * 0.1 * sin(p)
                wrist.x = -0.11
        if seated:
            thigh.x = 1.54 * t
            shin.x = -1.24 * t
            foot.x = -0.30 * t
            arm.x = 0.43 * t
            j["Forearm" + k].rotation_euler.x = 0.66 * t
        if rest:
            collar.z = 0.022 * s * cos(p)
        if name.startswith("Carry"):
            wrist.x = -0.21

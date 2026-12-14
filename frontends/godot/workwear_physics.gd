extends PhysicalBoneSimulator3D
## Colliders use workwear rest-bone axes (+Y along each joint) and metre units.

const LIMBS := {
    # Height, radius and mass. Capsules span the limb rather than its pivot.
    "Head": Vector3(0.255, 0.109, 3.8),
    "UpperArm": Vector3(0.240, 0.061, 1.65),
    "Forearm": Vector3(0.253, 0.048, 1.20),
    "Thigh": Vector3(0.405, 0.083, 5.65),
    "Shin": Vector3(0.381, 0.059, 2.90),
}
const BOXES := {
    "Hips": Vector3(0.338, 0.141, 0.191),
    "Chest": Vector3(0.360, 0.331, 0.203),
    "Foot": Vector3(0.119, 0.204, 0.104),
}
var chest: PhysicalBone3D
var hips: PhysicalBone3D
var head: PhysicalBone3D

func configure(rig: Skeleton3D, actor: CharacterBody3D) -> void:
    for index in rig.get_bone_count():
        var joint := rig.get_bone_name(index)
        var segment := joint.get_slice(".", 0)
        # Intermediate deform joints inherit their nearest simulated ancestor.
        if not BOXES.has(segment) and not LIMBS.has(segment): continue
        var bone := PhysicalBone3D.new()
        bone.name = "Physical_" + joint.replace(".", "_")
        bone.bone_name = joint
        var collider := CollisionShape3D.new()
        var center: Vector3
        if BOXES.has(segment):
            var box := BoxShape3D.new()
            box.size = BOXES[segment]
            collider.shape = box
            center = Vector3.UP * box.size.y * (0.25 if segment == "Hips" else 0.50)
            bone.mass = 8.6 if segment == "Chest" else (5.4 if segment == "Hips" else 0.9)
        else:
            var size: Vector3 = LIMBS[segment]
            var capsule := CapsuleShape3D.new()
            capsule.height = size.x
            capsule.radius = size.y
            collider.shape = capsule
            center = Vector3.UP * size.x * 0.5
            bone.mass = size.z
        bone.body_offset = Transform3D(Basis.IDENTITY, center)
        bone.collision_layer = 0
        bone.collision_mask = 1
        bone.friction = 0.73
        bone.angular_damp = 1.4
        _configure_joint(bone, segment)
        bone.add_child(collider)
        add_child(bone)
        bone.add_collision_exception_with(actor)
        match segment:
            "Head": head = bone
            "Chest": chest = bone
            "Hips": hips = bone

func _configure_joint(bone: PhysicalBone3D, segment: String) -> void:
    if segment == "Hips":
        return
    if segment in ["Forearm", "Shin"]:
        bone.joint_type = PhysicalBone3D.JOINT_TYPE_HINGE
        bone.joint_rotation = Vector3(0, PI * 0.5, 0)
        bone.set("joint_constraints/angular_limit_enabled", true)
        bone.set("joint_constraints/angular_limit_lower", -115.0 if segment == "Shin" else -8.0)
        bone.set("joint_constraints/angular_limit_upper", 8.0 if segment == "Shin" else 125.0)
    else:
        bone.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
        bone.joint_rotation = Vector3(0, 0, PI * 0.5)
        var span := 55.0 if segment in ["UpperArm", "Thigh"] else 26.0
        bone.set("joint_constraints/swing_span", span)
        bone.set("joint_constraints/twist_span", 24.0)

func topple(direction: Vector3) -> void:
    influence = 1.0
    physical_bones_start_simulation()
    # A differential impulse tips the torso over the hips.
    chest.apply_central_impulse(direction * chest.mass * 2.35)
    head.apply_central_impulse(direction * head.mass * 1.65)
    hips.apply_central_impulse(-direction * hips.mass * 0.32)

func is_settled() -> bool:
    return chest.linear_velocity.length_squared() < 0.32 and hips.linear_velocity.length_squared() < 0.32 and chest.angular_velocity.length_squared() < 1.15

func recovery_pose() -> StringName:
    return &"RiseSupine" if -chest.global_basis.z.dot(Vector3.UP) > 0 else &"RiseProne"

extends Node3D
## Shared workwear rig. Motion changes its pose without changing the collision body.

const Model := preload("res://assets/characters/workwear.glb")
const CLIPS := [&"Idle", &"Walk", &"CarryIdle", &"Carry", &"Jump", &"Run", &"Crouch", &"CrouchWalk", &"Sidestep", &"SignalReady", &"SignalPulse", &"Rise"]

var figure := Model.instantiate() as Node3D
var animator: AnimationPlayer
var skeleton: Skeleton3D
var motion: StringName = &""
var simulator: PhysicalBoneSimulator3D
var regular_head: MeshInstance3D
var service_head: MeshInstance3D
var spectacle_head: MeshInstance3D
var recovering := false
var signal_equipped := false
var signal_sweep := 0.0
var vest: MeshInstance3D
var belt: MeshInstance3D

func _ready() -> void:
    add_child(figure)
    animator = figure.find_child("AnimationPlayer", true, false) as AnimationPlayer
    skeleton = figure.find_children("*", "Skeleton3D", true, false).front() as Skeleton3D
    service_head = figure.find_child("ServiceCapHead", true, false) as MeshInstance3D
    spectacle_head = figure.find_child("SpectacleHead", true, false) as MeshInstance3D
    regular_head = figure.find_child("FaceAndHair", true, false) as MeshInstance3D
    vest = figure.find_child("CanvasVest", true, false) as MeshInstance3D
    belt = figure.find_child("UtilityBelt", true, false) as MeshInstance3D
    set_appearance(0)
    for face: MeshInstance3D in [regular_head, service_head, spectacle_head]:
        face.set_layer_mask_value(1, false)
        face.set_layer_mask_value(2, true)
    set_workwear(false, false)
    if animator == null:
        push_error("The workwear rig has no animation player")
        return
    for clip in CLIPS:
        if not animator.has_animation(clip):
            push_error("The workwear rig is missing %s" % clip)
            return
        animator.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
    animator.get_animation(&"Rise").loop_mode = Animation.LOOP_NONE
    set_process(false)
    pose(0.0)

func set_workwear(canvas_vest: bool, utility_belt: bool) -> void:
    if vest != null:
        vest.visible = canvas_vest
    if belt != null:
        belt.visible = utility_belt

func set_coat(tint: Color) -> void:
    for node in figure.find_children("*", "MeshInstance3D", true, false):
        var mesh := node as MeshInstance3D
        for surface in range(mesh.mesh.get_surface_count()):
            var material := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
            if material != null and material.resource_name == "Workwear":
                var dyed := material.duplicate() as StandardMaterial3D
                dyed.albedo_color = tint
                mesh.set_surface_override_material(surface, dyed)

func pose(speed: float, grounded := true, carrying := false, crouched := false, direction := Vector2.ZERO) -> void:
    if animator == null:
        return
    var moving := speed > 0.12
    var clip: StringName = &"Walk" if moving else &"Idle"
    if speed > 5.1:
        clip = &"Run"
    elif moving and absf(direction.x) > absf(direction.y):
        clip = &"Sidestep"
    if carrying:
        clip = &"Carry" if moving else &"CarryIdle"
    if signal_equipped and not moving and not carrying:
        clip = &"SignalPulse" if signal_sweep > 0 else &"SignalReady"
    if crouched:
        clip = &"CrouchWalk" if moving else &"Crouch"
    if not grounded:
        clip = &"Jump"
    if recovering:
        clip = &"Rise"
    if not animator.has_animation(clip):
        return
    if clip != motion:
        animator.play(clip, 0.16)
        motion = clip
    animator.speed_scale = clampf(speed / 3.4, 0.25, 1.65) if moving and grounded else 1.0
    if clip == &"Rise":
        animator.speed_scale = 2.8
    if clip == &"SignalPulse":
        animator.speed_scale = 2.4
    if moving and grounded and (direction.y > 0.3 or (clip == &"Sidestep" and direction.x < 0.0)):
        animator.speed_scale *= -1.0

func _process(delta: float) -> void:
    signal_sweep = maxf(0.0, signal_sweep - delta)
    if signal_sweep == 0.0:
        set_process(false)

func animate_signal() -> void:
    set_process(true)
    signal_sweep = 0.42
    if motion == &"SignalPulse":
        animator.seek(0, true)

func set_appearance(variant: int) -> void:
    regular_head.visible = variant % 3 == 0
    service_head.visible = variant % 3 == 1
    spectacle_head.visible = variant % 3 == 2
    figure.scale = Vector3(1.06, 0.97, 1.04) if service_head.visible else (Vector3(0.96, 1.035, 0.97) if spectacle_head.visible else Vector3.ONE)

func start_fall(actor: CharacterBody3D) -> void:
    if simulator == null:
        simulator = PhysicalBoneSimulator3D.new()
        skeleton.add_child(simulator)
        for index in skeleton.get_bone_count():
            var bone := PhysicalBone3D.new()
            var joint_name := skeleton.get_bone_name(index)
            bone.name = "Physical_" + joint_name.replace(".", "_")
            bone.bone_name = joint_name
            bone.joint_type = PhysicalBone3D.JOINT_TYPE_NONE if index == 0 else PhysicalBone3D.JOINT_TYPE_PIN
            bone.collision_layer = 0
            bone.collision_mask = 1
            bone.mass = 4.0 if joint_name in ["Hips", "Chest"] else 1.0
            var shape := SphereShape3D.new()
            shape.radius = 0.14 if bone.mass > 1.0 else 0.075
            var collider := CollisionShape3D.new()
            collider.shape = shape
            bone.add_child(collider)
            simulator.add_child(bone)
            bone.add_collision_exception_with(actor)
    simulator.influence = 1.0
    simulator.physical_bones_start_simulation()
    for child: PhysicalBone3D in simulator.get_children():
        child.apply_central_impulse(actor.global_basis.x * 0.8)

func stop_fall() -> void:
    if simulator != null:
        simulator.physical_bones_stop_simulation()
        simulator.influence = 0.0

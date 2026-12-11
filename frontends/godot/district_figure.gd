extends Node3D
## Shared workwear rig. Motion changes its pose without changing the collision body.

const Model := preload("res://assets/characters/workwear.glb")
const CLIPS := [&"Idle", &"Walk", &"CarryIdle", &"Carry", &"Jump"]

var figure := Model.instantiate() as Node3D
var animator: AnimationPlayer
var skeleton: Skeleton3D
var motion: StringName = &""
var vest: MeshInstance3D
var belt: MeshInstance3D

func _ready() -> void:
    add_child(figure)
    animator = figure.find_child("AnimationPlayer", true, false) as AnimationPlayer
    skeleton = figure.find_children("*", "Skeleton3D", true, false).front() as Skeleton3D
    var face := figure.find_child("FaceAndHair", true, false) as MeshInstance3D
    vest = figure.find_child("CanvasVest", true, false) as MeshInstance3D
    belt = figure.find_child("UtilityBelt", true, false) as MeshInstance3D
    if face != null:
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

func pose(speed: float, grounded := true, carrying := false) -> void:
    if animator == null:
        return
    var moving := speed > 0.12
    var clip: StringName = &"Walk" if moving else &"Idle"
    if carrying:
        clip = &"Carry" if moving else &"CarryIdle"
    if not grounded:
        clip = &"Jump"
    if not animator.has_animation(clip):
        return
    if clip != motion:
        animator.play(clip, 0.16)
        motion = clip
    animator.speed_scale = clampf(speed / 3.4, 0.25, 1.65) if moving and grounded else 1.0

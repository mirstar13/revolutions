extends Node3D
## Shared workwear rig. Motion changes its pose without changing the collision body.

const Model := preload("res://assets/characters/workwear.glb")
const CLIPS := [&"Idle", &"Walk", &"CarryIdle", &"Carry", &"Jump"]

var figure := Model.instantiate() as Node3D
var animator: AnimationPlayer
var motion: StringName = &""

func _ready() -> void:
    add_child(figure)
    animator = figure.find_child("AnimationPlayer", true, false) as AnimationPlayer
    if animator == null:
        push_error("The workwear rig has no animation player")
        return
    for clip in CLIPS:
        if not animator.has_animation(clip):
            push_error("The workwear rig is missing %s" % clip)
            return
        animator.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
    pose(0.0)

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

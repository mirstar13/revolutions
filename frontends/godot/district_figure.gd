extends Node3D
## Shared workwear rig. Motion changes its pose without changing the collision body.

const WorkwearPhysics := preload("res://workwear_physics.gd")
const Model := preload("res://assets/characters/workwear.glb")
const CLIPS := [&"Idle", &"Walk", &"CarryIdle", &"Carry", &"Jump", &"Run", &"Crouch", &"CrouchWalk", &"Sidestep", &"SignalReady", &"SignalPulse", &"InductorReady", &"InductorWalk", &"InductorKick", &"RiseProne", &"RiseSupine"]

var presentation: PackedScene = Model
var figure: Node3D
var animator: AnimationPlayer
var skeleton: Skeleton3D
var motion: StringName = &""
var simulator: WorkwearPhysics
var fall_actor: CharacterBody3D
var fall_time := 0.0
var fall_age := 0.0
var quiet_time := 0.0
var rise_clip: StringName = &"RiseProne"
const RISE_TIME := 0.54
const MAX_SETTLE_TIME := 2.30
var regular_head: MeshInstance3D
var service_head: MeshInstance3D
var spectacle_head: MeshInstance3D
var recovering := false
var signal_equipped := false
var inductor_equipped := false
var signal_sweep := 0.0
var grasp := -1.0
var cradle := false
var hands: Array[MeshInstance3D] = []
var vest: MeshInstance3D
var belt: MeshInstance3D

const Wardrobe = preload("res://wardrobe.gd")
var appearance := {}
var slots := {}
var detail := -1
var local_player := false

var mira := false

func dress(spec: Dictionary, use_mira := false) -> bool:
    if not Wardrobe.compatible(spec):
        return false
    if appearance != spec or mira != use_mira:
        mira = use_mira
        appearance = spec.duplicate()
        if skeleton:
            Wardrobe.assemble(self, appearance, local_player)
        else:
            presentation = preload("res://assets/characters/RenV2.glb")
    return true

func set_detail(level: int) -> void:
    if level != detail and not slots.is_empty() and level in [0,1,2]:
        detail = level
        Wardrobe.swap(self, level)

func update_distance(metres: float) -> void:
    if metres < 4.5: set_detail(0)
    elif metres > 13: set_detail(2)
    elif (detail == 0 and metres > 5.5) or (detail == 2 and metres < 11): set_detail(1)

func _ready() -> void:
    figure = presentation.instantiate() as Node3D
    add_child(figure)
    animator = figure.find_child("AnimationPlayer", true, false) as AnimationPlayer
    skeleton = figure.find_children("*", "Skeleton3D", true, false).front() as Skeleton3D
    service_head = figure.find_child("ServiceCapHead", true, false) as MeshInstance3D
    spectacle_head = figure.find_child("SpectacleHead", true, false) as MeshInstance3D
    regular_head = figure.find_child("FaceAndHair", true, false) as MeshInstance3D
    vest = figure.find_child("CanvasVest", true, false) as MeshInstance3D
    belt = figure.find_child("UtilityBelt", true, false) as MeshInstance3D
    for hand: MeshInstance3D in figure.find_children("Hand*","MeshInstance3D",true,false):
        if hand.find_blend_shape_by_name("Grip") >= 0: hands.append(hand)
    set_appearance(0)
    for face: MeshInstance3D in [regular_head, service_head, spectacle_head]:
        if face == null: continue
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
    animator.get_animation(&"RiseProne").loop_mode = Animation.LOOP_NONE
    animator.get_animation(&"RiseSupine").loop_mode = Animation.LOOP_NONE
    if not appearance.is_empty(): Wardrobe.assemble(self, appearance, local_player)
    set_physics_process(false)
    set_process(false)
    pose(0.0)

func set_grasp(amount: float, case_pose := false) -> void:
    if is_equal_approx(amount,grasp) and cradle == case_pose: return
    grasp = amount
    cradle = case_pose
    for hand in hands:
        pose_hand(hand)

func pose_hand(hand: MeshInstance3D) -> void:
    hand.set_blend_shape_value(hand.find_blend_shape_by_name("Grip"),0.0 if mira and cradle else maxf(0,grasp))
    if mira:
        hand.set_blend_shape_value(hand.find_blend_shape_by_name("Cradle"),grasp if cradle else 0.0)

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
    if inductor_equipped and not carrying and (presentation == Model or clip not in [&"Run", &"Sidestep"]):
        clip = &"InductorWalk" if moving else (&"InductorKick" if signal_sweep > 0 else &"InductorReady")
    if crouched:
        clip = &"CrouchWalk" if moving else &"Crouch"
    if not grounded:
        clip = &"Jump"
    if recovering:
        clip = rise_clip
    if not animator.has_animation(clip):
        return
    if clip != motion:
        var cycle := animator.current_animation_position if animator.is_playing() else 0.0
        var strides := [&"Walk",&"Run",&"Sidestep",&"InductorWalk",&"CrouchWalk",&"Carry"]
        animator.play(clip, 0.055 if clip == &"InductorKick" else 0.16)
        if presentation != Model and clip in strides and motion in strides:
            animator.seek(fmod(cycle,animator.current_animation_length),true)
        motion = clip
    animator.speed_scale = clampf(speed / 3.4, 0.25, 1.65) if moving and grounded else 1.0
    if presentation != Model:
        if moving and grounded:
            var stride_length := 2.15 if clip == &"Run" else 1.50
            animator.speed_scale = clampf(speed/stride_length,0.35,3.2)
        elif clip in [&"Idle",&"CarryIdle"]:
            animator.speed_scale = 0.32
    if recovering:
        animator.speed_scale = 1.0 / RISE_TIME
    if clip in [&"SignalPulse", &"InductorKick"]:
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
    if service_head == null or spectacle_head == null: return
    regular_head.visible = variant % 3 == 0
    service_head.visible = variant % 3 == 1
    spectacle_head.visible = variant % 3 == 2
    figure.scale = Vector3(1.06, 0.97, 1.04) if service_head.visible else (Vector3(0.96, 1.035, 0.97) if spectacle_head.visible else Vector3.ONE)

func start_fall(actor: CharacterBody3D, direction := Vector3.ZERO) -> void:
    if fall_time > 0:
        return
    if simulator == null:
        simulator = WorkwearPhysics.new()
        skeleton.add_child(simulator)
        simulator.configure(skeleton, actor)
    fall_actor = actor
    fall_age = 0.0
    quiet_time = 0.0
    recovering = false
    fall_time = MAX_SETTLE_TIME + RISE_TIME
    if direction.length_squared() < 0.01:
        direction = Vector3(actor.velocity.x, 0.0, actor.velocity.z)
        if direction.length_squared() < 0.01:
            direction = -actor.global_basis.z
    simulator.topple(direction.normalized())
    set_physics_process(true)

func _physics_process(delta: float) -> void:
    if recovering:
        fall_time = maxf(0.0, fall_time - delta)
        simulator.influence = smoothstep(0.0, RISE_TIME, fall_time)
        if fall_time == 0:
            stop_fall()
        return
    fall_age += delta
    fall_time = maxf(RISE_TIME, MAX_SETTLE_TIME + RISE_TIME - fall_age)
    quiet_time = quiet_time + delta if simulator.is_settled() else 0.0
    # Ground contact and a brief still interval let a landing finish. A bounded
    # fallback permits recovery when an articulated joint jitters on a step.
    if fall_actor.is_on_floor() and ((fall_age > 0.50 and quiet_time >= 0.18) or fall_age >= MAX_SETTLE_TIME):
        rise_clip = simulator.recovery_pose()
        recovering = true
        fall_time = RISE_TIME
        pose(0.0)

func stop_fall() -> void:
    if simulator != null:
        simulator.physical_bones_stop_simulation()
        simulator.influence = 0.0
    fall_time = 0.0
    recovering = false
    set_physics_process(false)

extends CharacterBody3D
## Presentation-owned motion. Only consequential contacts go into the Rust log.

const WALK_SPEED := 4.6
const DistrictFigure = preload("res://district_figure.gd")
const ACTION_KEYS := {
    &"yard_forward": KEY_W, &"yard_back": KEY_S,
    &"yard_left": KEY_A, &"yard_right": KEY_D,
    &"yard_run": KEY_SHIFT, &"yard_jump": KEY_SPACE, &"yard_crouch": KEY_CTRL,
}

signal foot_contact(surface: StringName, strength: float)

var collision := CollisionShape3D.new()
var standing := CapsuleShape3D.new()
var crouched := false
var sensitivity := 0.0026
var chase_arm := SpringArm3D.new()
var contacts := preload("res://workwear_contacts.gd").new()
var fall_time: float:
    get: return body_mesh.fall_time
var head := Node3D.new()
var eyes := Camera3D.new()
var chase := Camera3D.new()
var body_mesh := DistrictFigure.new()
var landing := 0.0
var third_person := false
var movement_enabled := true
var reset_count := 0
var pose_paused := false
var carrying_parcel := false
var carrying_cartridge := false
var carrying_case := false
var full_body_first_person := false
var movement_factor := 1.0
var condition_allows_sprint := true
var condition_allows_jump := true
var acceleration := 48.0
var deceleration := 66.0
var step_height := 0.0
var foot_contacts_enabled := false
var step_distance := 0.0
var carried_load_kg := 0.0

func _ready() -> void:
    for action: StringName in ACTION_KEYS:
        if not InputMap.has_action(action):
            InputMap.add_action(action)
            var key := InputEventKey.new()
            key.physical_keycode = ACTION_KEYS[action]
            InputMap.action_add_event(action, key)
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.35
    capsule.height = 1.7
    standing.radius = capsule.radius
    standing.height = capsule.height
    collision.shape = capsule
    collision.position.y = 0.85
    add_child(collision)

    add_child(body_mesh)

    if full_body_first_person:
        contacts.mira = body_mesh.mira
        body_mesh.skeleton.add_child(contacts)
    else:
        contacts.free()
    head.position.y = 1.58
    if full_body_first_person:
        head.position.z = -0.23
        eyes.set_cull_mask_value(2, false)
        floor_snap_length = 0.20
    add_child(head)
    eyes.near = 0.05
    head.add_child(eyes)
    var arm := chase_arm
    arm.position = Vector3(0.27, 0.30, 0.0)
    arm.rotation.x = -0.22
    arm.spring_length = 3.2
    arm.margin = 0.11
    arm.collision_mask = 5 if full_body_first_person else 1
    arm.add_excluded_object(get_rid())
    var probe := SphereShape3D.new()
    probe.radius = 0.16
    arm.shape = probe
    head.add_child(arm)
    arm.add_child(chase)
    set_third_person(false)

# Only replacing the campaign across presentation generations needs a new rig.
func refit(look: Dictionary, mira := false) -> void:
    body_mesh.free()
    body_mesh = DistrictFigure.new()
    body_mesh.local_player = true
    full_body_first_person = not look.is_empty() and body_mesh.dress(look, mira)
    add_child(body_mesh)
    if full_body_first_person:
        contacts = preload("res://workwear_contacts.gd").new()
        contacts.mira = body_mesh.mira
        body_mesh.skeleton.add_child(contacts)
    head.position = Vector3(0,1.58,-0.23 if full_body_first_person else 0.0)
    eyes.set_cull_mask_value(2, not full_body_first_person)
    floor_snap_length = 0.20 if full_body_first_person else 0.10
    chase_arm.collision_mask = 5 if full_body_first_person else 1
    crouched = false
    collision.shape.height = 1.7
    collision.position.y = 0.85
    fit_camera()
    set_third_person(third_person)

func fit_camera() -> void:
    if body_mesh.appearance.is_empty():
        return
    head.position.z = -0.21
    contacts.plant_feet = true

func set_third_person(enabled: bool) -> void:
    third_person = enabled
    body_mesh.visible = enabled or full_body_first_person
    if enabled:
        chase.make_current()
    else:
        eyes.make_current()

func look_motion(motion: Vector2) -> void:
    rotate_y(-motion.x * sensitivity)
    var down_limit := -1.30 if full_body_first_person and not third_person else -1.12
    head.rotation.x = clampf(head.rotation.x - motion.y * sensitivity, down_limit, 0.98)

func reset_at(spawn: Vector3) -> void:
    reset_count += 1
    if fall_time > 0:
        body_mesh.stop_fall()
    global_position = spawn
    rotation.y = 0.0
    head.rotation.x = 0.0
    velocity = Vector3.ZERO
    step_distance = 0.0

func _physics_process(delta: float) -> void:
    if pose_paused: return
    if full_body_first_person:
        _update_stance(delta)
    var direction := Vector2.ZERO
    if movement_enabled and fall_time == 0.0:
        direction = Input.get_vector(&"yard_left", &"yard_right", &"yard_forward", &"yard_back")
    var world_direction := basis * Vector3(direction.x, 0, direction.y)
    var can_sprint := condition_allows_sprint and not crouched and not carrying_parcel and not carrying_cartridge and carried_load_kg <= 4.0
    var load_factor := clampf(1.0 - carried_load_kg / 56.0, 0.57, 1.0)
    var speed := WALK_SPEED * movement_factor * load_factor * (1.45 if Input.is_action_pressed(&"yard_run") and can_sprint else 1.0)
    if crouched:
        speed *= 0.48
    var rate := deceleration if direction == Vector2.ZERO else acceleration * movement_factor
    var horizontal := Vector2(velocity.x, velocity.z).move_toward(Vector2(world_direction.x, world_direction.z) * speed, rate * delta)
    velocity.x = horizontal.x
    velocity.z = horizontal.y
    var grounded := is_on_floor()
    if not is_on_floor():
        velocity.y -= 16.0 * delta
    elif movement_enabled and condition_allows_jump and not crouched and fall_time == 0.0 and Input.is_action_just_pressed(&"yard_jump"):
        velocity.y = 5.0 * movement_factor * sqrt(load_factor)
    elif step_height > 0.0 and horizontal.length_squared() > 0.02 and direction != Vector2.ZERO:
        _try_low_step(Vector3(horizontal.x, 0, horizontal.y).normalized() * 0.14)
    var impact_speed := -velocity.y
    move_and_slide()
    if full_body_first_person:
        var lateral_loss := basis.x.dot(Vector3(horizontal.x, 0, horizontal.y) - get_real_velocity())
        var tilt := clampf(lateral_loss * -0.024, -0.09, 0.09) if is_on_wall() else 0.0
        body_mesh.rotation.z = move_toward(body_mesh.rotation.z, tilt, delta * 0.7)
    var pace := Vector2(get_real_velocity().x, get_real_velocity().z).length()
    if not grounded and is_on_floor():
        if full_body_first_person and impact_speed > 9.0:
            begin_fall()
        landing = 0.10
        if foot_contacts_enabled:
            foot_contact.emit(_floor_surface(), 0.9)
            step_distance = 0.0
    landing = move_toward(landing, 0.0, delta * 0.55)
    body_mesh.position.y = -landing
    body_mesh.pose(pace, is_on_floor(), carrying_parcel or carrying_cartridge or carrying_case or carried_load_kg > 0.0, crouched, direction)
    if full_body_first_person:
        contacts.active = fall_time == 0.0
        for i in 2:
            var origin := to_global(Vector3(-0.11 if i == 0 else 0.11, 0.35, 0.0))
            if contacts.plant_feet:
                var bone := body_mesh.skeleton.find_bone("Foot.L" if i == 0 else "Foot.R")
                var ankle := body_mesh.skeleton.to_global(body_mesh.skeleton.get_bone_global_pose(bone).origin)
                origin = Vector3(ankle.x,global_position.y+0.35,ankle.z)
            var ray := PhysicsRayQueryParameters3D.create(origin, origin + Vector3.DOWN * 0.55, collision_mask, [get_rid()])
            var hit := get_world_3d().direct_space_state.intersect_ray(ray)
            if contacts.plant_feet:
                contacts.floor_heights[i] = hit.position.y if not hit.is_empty() and is_on_floor() else -INF
                if not hit.is_empty() and is_on_floor() and hit.collider.has_meta("tread_rise"):
                    var rise: float = hit.collider.get_meta("tread_rise")
                    contacts.floor_heights[i] = ceilf(hit.position.y/rise-.0001)*rise
                    contacts.floor_normals[i] = Vector3.UP
                    continue
            contacts.floor_normals[i] = hit.get("normal", Vector3.UP)
    if foot_contacts_enabled and is_on_floor() and pace > 0.15:
        step_distance += pace * delta
        if step_distance >= 0.98:
            step_distance -= 0.98
            foot_contact.emit(_floor_surface(), clampf(pace / WALK_SPEED, 0.45, 0.85))

func _try_low_step(ahead: Vector3) -> void:
    var pose_at := global_transform
    var obstacle := KinematicCollision3D.new()
    if not test_move(pose_at, ahead, obstacle) or obstacle.get_normal().dot(Vector3.UP) > 0.50:
        return
    var up := Vector3.UP * (step_height + 0.035)
    if test_move(pose_at, up):
        return
    pose_at.origin += up
    if test_move(pose_at, ahead):
        return
    pose_at.origin += ahead
    var floor_hit := KinematicCollision3D.new()
    if test_move(pose_at, -up - Vector3.UP * 0.06, floor_hit) and floor_hit.get_normal().dot(Vector3.UP) >= 0.70:
        var rise := up.y + floor_hit.get_travel().y
        if rise > 0.035 and rise <= step_height + 0.01:
            global_position += ahead + Vector3.UP * (rise + 0.005)

func _floor_surface() -> StringName:
    for index in get_slide_collision_count():
        var contact := get_slide_collision(index)
        if contact.get_normal().dot(Vector3.UP) > 0.70:
            var surface := contact.get_collider() as Node
            if surface != null:
                return surface.get_meta(&"surface", &"concrete")
    return &"concrete"

func begin_fall(direction := Vector3.ZERO) -> void:
    if fall_time == 0.0:
        body_mesh.start_fall(self, direction)

func _update_stance(delta: float) -> void:
    var low := movement_enabled and Input.is_action_pressed(&"yard_crouch")
    if crouched and not low:
        var query := PhysicsShapeQueryParameters3D.new()
        query.shape = standing
        query.transform = global_transform.translated_local(Vector3.UP * 0.86)
        query.collision_mask = collision_mask
        query.exclude = [get_rid()]
        low = not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()
    if low != crouched:
        crouched = low
        var capsule := collision.shape as CapsuleShape3D
        capsule.height = 1.24 if low else 1.70
        collision.position.y = capsule.height * 0.5
    var target_height := 1.15 if crouched else 1.58
    if fall_time > 0.0:
        var physical_head := body_mesh.simulator.get_node("Physical_Head") as PhysicalBone3D
        target_height = clampf(to_local(physical_head.global_position).y + 0.10, 0.35, 1.58)
        if third_person:
            target_height = maxf(target_height, 1.05)
    head.position.y = lerpf(head.position.y, target_height, 1.0 - exp(-14.0 * delta))

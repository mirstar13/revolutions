extends CharacterBody3D
## Presentation-owned motion. Only consequential contacts go into the Rust log.

const WALK_SPEED := 4.6
const ACTION_KEYS := {
    &"yard_forward": KEY_W, &"yard_back": KEY_S,
    &"yard_left": KEY_A, &"yard_right": KEY_D,
    &"yard_run": KEY_SHIFT, &"yard_jump": KEY_SPACE,
}

var head := Node3D.new()
var eyes := Camera3D.new()
var chase := Camera3D.new()
var body_mesh := MeshInstance3D.new()
var third_person := false
var movement_enabled := true
var carrying_parcel := false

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
    var collision := CollisionShape3D.new()
    collision.shape = capsule
    collision.position.y = 0.85
    add_child(collision)

    var mesh := CapsuleMesh.new()
    mesh.radius = capsule.radius
    mesh.height = capsule.height
    body_mesh.mesh = mesh
    body_mesh.position = collision.position
    var material := StandardMaterial3D.new()
    material.albedo_color = Color("#d6a86a")
    body_mesh.material_override = material
    add_child(body_mesh)

    head.position.y = 1.58
    add_child(head)
    eyes.near = 0.05
    head.add_child(eyes)
    var arm := SpringArm3D.new()
    arm.spring_length = 3.2
    arm.margin = 0.11
    arm.collision_mask = 1
    arm.add_excluded_object(get_rid())
    var probe := SphereShape3D.new()
    probe.radius = 0.16
    arm.shape = probe
    head.add_child(arm)
    arm.add_child(chase)
    set_third_person(false)

func set_third_person(enabled: bool) -> void:
    third_person = enabled
    body_mesh.visible = enabled
    if enabled:
        chase.make_current()
    else:
        eyes.make_current()

func look_motion(motion: Vector2) -> void:
    rotate_y(-motion.x * 0.0026)
    head.rotation.x = clampf(head.rotation.x - motion.y * 0.0026, -1.12, 0.98)

func reset_at(spawn: Vector3) -> void:
    global_position = spawn
    rotation.y = 0.0
    head.rotation.x = 0.0
    velocity = Vector3.ZERO

func _physics_process(delta: float) -> void:
    var direction := Vector2.ZERO
    if movement_enabled:
        direction = Input.get_vector(&"yard_left", &"yard_right", &"yard_forward", &"yard_back")
    var world_direction := basis * Vector3(direction.x, 0, direction.y)
    var speed := WALK_SPEED * (1.45 if Input.is_action_pressed(&"yard_run") and not carrying_parcel else 1.0)
    velocity.x = world_direction.x * speed
    velocity.z = world_direction.z * speed
    if not is_on_floor():
        velocity.y -= 16.0 * delta
    elif movement_enabled and Input.is_action_just_pressed(&"yard_jump"):
        velocity.y = 5.0
    move_and_slide()

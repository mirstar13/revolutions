extends CharacterBody3D
## Follows collision-resolved footsteps. Only orders and parcel contacts cross into Rust.

const Resident = preload("res://street_resident.gd")
const GAP := 1.0
const STEP := 0.53
const MAX_STEPS := 160

var model: Dictionary
var yard: Node3D
var figure: Resident
var parcel := MeshInstance3D.new()
var footsteps: Array[Vector3] = []
var last_step: Vector3
var paused := false
var mounted := true
var room

func show_in_space(here: bool, arrived: bool, interior) -> void:
    room = interior
    mounted = here
    visible = here
    paused = yard.paused or not here
    if here and arrived and mode() == "Following":
        footsteps.clear()
        last_step = yard.pawn.position
        position = last_step + Vector3(.58, .02, 0)
        velocity = Vector3.ZERO
    set_physics_process(here)
    figure.process_mode = Node.PROCESS_MODE_INHERIT if here else Node.PROCESS_MODE_DISABLED

func _ready() -> void:
    collision_layer = 0
    collision_mask = 1
    add_collision_exception_with(yard.pawn)
    var capsule := CapsuleShape3D.new()
    floor_snap_length = .34
    capsule.radius = 0.30
    capsule.height = 1.6
    var collision := CollisionShape3D.new()
    collision.shape = capsule
    collision.position.y = 0.80
    add_child(collision)

    figure = Resident.new()
    figure.route_motion = false
    figure.set_meta("person_id", int(model.layout.resident))
    if not yard.companion_look.is_empty():
        figure.set_meta("look", yard.companion_look)
    else:
        figure.scale = Vector3.ONE * 1.15
    add_child(figure)
    var box := BoxMesh.new()
    box.size = Vector3(0.35, 0.32, 0.23)
    parcel.mesh = box
    parcel.position = Vector3(0, 0.89, -0.29)
    var material := StandardMaterial3D.new()
    material.albedo_color = Color("#d1ad68")
    parcel.material_override = material
    figure.add_child(parcel)
    reset_at_checkpoint()

func mode() -> String:
    if model.order is Dictionary:
        return "Waiting"
    return str(model.order)

func update_model(snapshot: Dictionary) -> void:
    var previous := mode()
    model = snapshot
    if mode() != previous:
        footsteps.clear()
        if yard.connected and mode()=="Waiting":
            velocity = Vector3.ZERO
        elif yard.connected and mode()=="AtPost":
            var nav := preload("residents/navigation.gd").new()
            nav.build(yard.get_parent(),model.space,true)
            footsteps.assign(Array(nav.route(position,point(model.layout.post),[])))
            if footsteps.is_empty(): footsteps.append(point(model.layout.post))
        elif mode() != "Following":
            reset_at_checkpoint()
        else:
            last_step = yard.pawn.position
    update_appearance()

func point(data: Dictionary) -> Vector3:
    return Vector3(data.x * 0.01, 0, data.z * 0.01)

func reset_at_checkpoint(walk = null, leader_space := "") -> void:
    footsteps.clear()
    last_step = yard.pawn.position
    match mode():
        "AtPost": position = point(model.layout.post)
        "Waiting":
            position = point(model.order.Waiting.at)
            if walk:
                position = walk.district(model.space,position)
                position.y = walk.height(model.space,position)
        "Following":
            if not walk:
                position = yard.pawn.position + Vector3(.85,0,-.75)
            elif model.space == leader_space:
                position = yard.pawn.position + Vector3.RIGHT*.58
            elif walk.rooms.has(model.space):
                position = walk.arrival(model.space)
            else:
                position = point(model.layout.post)
                for link in walk.links.values():
                    if link.a==model.space and link.b==leader_space:
                        position = Vector3(link.at.x,0,link.at.z-link.sign*(link.run+1.25))
    velocity = Vector3.ZERO
    update_appearance()

func update_appearance() -> void:
    var detail := {"AtPost": "Clinic volunteer", "Following": "Following", "Waiting": "Waiting"}
    figure.label.text = "%s\n%s" % [model.name, "Carrying clinic supplies" if model.carrying else detail[mode()]]
    parcel.visible = model.carrying
    if mode() != "Following":
        figure.pose_movement(0.0, true, model.carrying)

func _physics_process(delta: float) -> void:
    var returning := mode()=="AtPost" and not footsteps.is_empty()
    if paused or (mode() != "Following" and not returning):
        if figure != null:
            figure.pose_movement(0.0, true, model.carrying)
        return
    var player: Vector3 = yard.pawn.position
    var basin = yard.block.quay.freight if yard.block != null and yard.block.quay != null else null
    if player.y < 20 and basin != null and not basin.deck.visible and player.x > basin.WALKWAY_START - 0.65:
        player = last_step
    if not returning and last_step.distance_to(player) >= STEP and footsteps.size() < MAX_STEPS:
        footsteps.push_back(player)
        last_step = player
    while not footsteps.is_empty() and _flat_distance(footsteps[0]) < (.14 if returning else .35):
        footsteps.pop_front()
    if returning and footsteps.is_empty():
        velocity = Vector3.ZERO
        return
    var target := player if footsteps.is_empty() else footsteps[0]
    var direction := Vector3(target.x - position.x, 0, target.z - position.z)
    var keep_distance := footsteps.is_empty() and direction.length() < GAP
    var avoid_automaton: bool = player.y < 20 and yard.model.route == null and target.distance_to(yard._position("automaton")) < yard.model.hazard_cm * 0.01 + 0.25
    var motion := Vector3.ZERO
    if room and not keep_distance:
        # A player can close an ordinary door after leaving footsteps.
        # Retain the trail and wait until the sliding panel clears it.
        var door: Dictionary = room.passage_ahead(global_position,target)
        if not door.is_empty():
            if not door.moving: room.toggle(door)
            keep_distance = true
    if not keep_distance and not avoid_automaton:
        motion = direction.normalized() * (2.1 if returning else 5.3)
        if motion.length_squared() > 0.01:
            rotation.y = atan2(-motion.x, -motion.z)
    velocity.x = motion.x
    velocity.z = motion.z
    if not is_on_floor():
        velocity.y -= 16.0 * delta
    move_and_slide()
    var pace := Vector2(get_real_velocity().x, get_real_velocity().z).length()
    figure.pose_movement(pace, is_on_floor(), model.carrying)

func _flat_distance(target: Vector3) -> float:
    return Vector2(target.x - position.x, target.z - position.z).length()

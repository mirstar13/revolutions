extends CharacterBody3D
## Short-lived executor. No job selection or outcome authority lives here.
const Figure = preload("../district_figure.gd")
const Navigation = preload("navigation.gd")
const RETRIES := 2

var id: int
var row: Dictionary
var rig := Figure.new()
var actions := preload("actions.gd").new()
var target := Vector3.INF
var path := PackedVector3Array()
var cursor := 0
var status := "Planning"
var attempts := 0
var wait := 0.0
var stalled := 0.0
var previous := Vector3.ZERO
var obstruction := Vector3.INF
var door_actions := 0
var distance_walked := 0.0
var error := ""
var lod_time := 0.0
var advance_on_mount := 0.0

func mount(data: Dictionary, nav: Navigation, pawn: CharacterBody3D) -> void:
    id = int(data.id)
    name = "Resident%d" % id
    position = nav.point(data.position.at) + Vector3.UP * .03
    # Occupied thresholds have a second landing spot. Resolve it only on
    # materialisation, before the first physics step or visible pose.
    if flat(position - pawn.position).length() < .64:
        for side in [Vector3.LEFT, Vector3.RIGHT, Vector3.BACK, Vector3.FORWARD]:
            var alternate: Vector3 = position + side * .67
            var point := nav.cell(alternate)
            if nav.grid.is_in_boundsv(point) and not nav.grid.is_point_solid(point) and flat(alternate-pawn.position).length() >= .64:
                position = alternate
                break
    previous = position
    collision_layer = 8
    collision_mask = 1 | 8
    floor_snap_length = .36
    floor_constant_speed = true
    var capsule := CapsuleShape3D.new()
    capsule.height = 1.65
    capsule.radius = .275
    var shape := CollisionShape3D.new()
    shape.shape = capsule
    shape.position.y = .825
    add_child(shape)
    rig.dress(data.appearance)
    add_child(rig)
    actions.setup(rig)
    sync(data, nav)
    advance_on_mount = float(data.get("offstage_cm", 0)) * .01
    if advance_on_mount > 0: hide()

func sync(data: Dictionary, nav: Navigation) -> void:
    var changed: bool = row.get("place", "") != data.place or row.get("connection", "") != data.connection
    if row.get("carried_case") != data.carried_case:
        actions.carry(rig, data.carried_case)
    row = data
    if not changed: return
    path.clear()
    attempts = 0
    wait = 0
    stalled = 0
    error = ""
    obstruction = Vector3.INF
    if row.place == null:
        target = Vector3.INF
        status = "Idle"
    else:
        target = nav.point(row.target.at)
        status = "Planning"

func flat(v: Vector3) -> Vector3:
    return Vector3(v.x, 0, v.z)

func plan(nav: Navigation) -> void:
    path = nav.route(position, target, obstruction)
    cursor = 0
    if advance_on_mount > 0:
        # Consume off-screen distance once, before the rig is visible. Never
        # interpolate through a wall between district coordinates.
        while cursor < path.size() and advance_on_mount > 0:
            var step := flat(path[cursor]-position)
            var reach := minf(advance_on_mount, step.length())
            position += step.normalized() * reach
            advance_on_mount -= reach
            if reach < step.length(): break
            cursor += 1
        position.y = nav.height(position) + .03
        advance_on_mount = 0.0
        show()
    if path.is_empty():
        retry("No clear route")
    else:
        status = "Walking" if cursor < path.size() else "Arrived"
        previous = position
        stalled = 0

func retry(why: String) -> void:
    error = why
    if attempts >= RETRIES:
        status = "Blocked"
        return
    attempts += 1
    wait = .65 * attempts
    status = "Retry"

func use_door(room: Node3D, next: Vector3) -> bool:
    if not room: return false
    for d in room.doors:
        var relative: Vector3 = position - room.position - d.at
        if absf(relative.x) > 1.06 or absf(relative.z) > 1.25: continue
        if d.moving: return true
        if not d.open and relative.z * (next.z - d.at.z) <= .04:
            room.toggle(d)
            if d.moving:
                door_actions += 1
                actions.reach(room.position + d.at + Vector3(.61,.95,.1*signf(relative.z)))
            return true
    return false

func walk(room: Node3D, delta: float) -> Vector3:
    if status == "Retry":
        wait -= delta
        if wait <= 0: status = "Planning"
    if status == "Arrived" and position.distance_to(target) > .36:
        status = "Planning"
    if status != "Walking": return Vector3.ZERO
    if position.distance_to(target) < .14:
        status = "Arrived"
        error = ""
        return Vector3.ZERO
    while cursor < path.size()-1 and flat(path[cursor]-position).length() < .12:
        cursor += 1
    var next := path[cursor]
    var direction := flat(next - position).normalized()
    if flat(position-previous).length() > .17:
        previous = position
        stalled = 0
    else:
        stalled += delta
    if stalled > 1.1:
        obstruction = position + direction * .73
        retry("Passage obstructed")
        return Vector3.ZERO
    if use_door(room, next): return Vector3.ZERO
    return direction * (1.72 * float(row.mobility) / 100.0)

func execute(room: Node3D, delta: float) -> void:
    var desired := Vector3.ZERO if actions.sit > 0 and not row.performing else walk(room, delta)
    velocity.x = desired.x
    velocity.z = desired.z
    if not is_on_floor(): velocity.y -= delta * 16
    if is_on_floor() and desired.is_zero_approx():
        velocity = Vector3.ZERO
    else:
        move_and_slide()
    var speed := 0.0 if desired.is_zero_approx() else flat(get_real_velocity()).length()
    distance_walked += speed * delta
    if desired.length_squared() > .01:
        rotation.y = lerp_angle(rotation.y, atan2(-desired.x,-desired.z), minf(1, delta * 12))
    actions.update(self, delta, speed)
    lod_time -= delta
    if lod_time <= 0:
        var camera := get_viewport().get_camera_3d()
        if camera: rig.update_distance(global_position.distance_to(camera.global_position))
        lod_time = .24

func sample() -> Dictionary:
    var contact: Variant = "Moving"
    if status == "Blocked": contact = "Blocked"
    if status == "Arrived" and position.distance_to(target) < .4 and is_on_floor():
        contact = {"Cross":row.connection} if row.connection else "Arrived"
    return {"at":{"x":roundi(position.x * 100),"z":roundi(position.z * 100)}, "status":contact, "place":row.place}

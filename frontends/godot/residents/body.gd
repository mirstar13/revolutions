extends CharacterBody3D
## Short-lived executor. No job selection or outcome authority lives here.
const Figure = preload("../district_figure.gd")
const Navigation = preload("navigation.gd")
const RETRIES := 2

var id: int
var row: Dictionary
var frame := Transform3D.IDENTITY
var passage := {}
var direction_z := 0
var before := Vector3.INF
var after := Vector3.INF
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
var stroll := PackedVector3Array()
var talk_radius := 0.0
var resident_name := ""

func courtyard(route: Dictionary, nav: Navigation) -> void:
    if route.is_empty():
        stroll.clear()
        talk_radius = 0.0
    elif stroll.is_empty():
        resident_name = route.name
        talk_radius = route.talk_cm*.01
        stroll.append(nav.point(route.start))
        stroll.append(nav.point(route.end))

func mount(data: Dictionary, nav: Navigation, neighbours: PackedVector3Array) -> void:
    id = int(data.id)
    name = "Resident%d" % id
    set_meta("person_id",id)
    position = nav.point(data.position.at) + Vector3.UP * .03
    if data.target and not data.performing:
        position = nav.landing(position,nav.point(data.target.at),neighbours)
    previous = position
    collision_layer = 8
    collision_mask = 1 | 4 | 8 # World, movable props, other residents.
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
    frame = nav.frame
    var changed: bool = row.get("position",{}).get("space","") != data.position.space or row.get("place", "") != data.place or row.get("connection", "") != data.connection
    if row.get("carried_case") != data.carried_case:
        actions.carry(rig, data.carried_case)
    row = data
    if not changed: return
    path.clear()
    before = Vector3.INF
    after = Vector3.INF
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
        passage = nav.walk.links.get(row.connection, {}) if nav.walk else {}
        if not passage.is_empty():
            direction_z = passage.sign if row.position.space == passage.a else -passage.sign
        status = "Planning"

func flat(v: Vector3) -> Vector3:
    return Vector3(v.x, 0, v.z)

func plan(nav: Navigation, neighbours: PackedVector3Array) -> void:
    if obstruction.is_finite(): neighbours.append(obstruction)
    path = nav.route(position, target, neighbours)
    if not path.is_empty() and not passage.is_empty():
        # Keep walking clear of the doorway while the next strategic
        # interval is pending. The crossing itself uses two actual steps.
        path.append(target + Vector3.BACK*(direction_z*clearance()))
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

func use_door(room, next: Vector3) -> bool:
    if not room: return false
    var d: Dictionary = room.passage_ahead(global_position, next)
    if d.is_empty(): return false
    if not d.moving:
        room.toggle(d)
        if d.moving:
            door_actions += 1
            var center: Vector3 = d.panel.get_parent().to_global(d.at)
            actions.reach(center + Vector3(.61,.95,.1*signf(global_position.z-center.z)))
    return true

func clearance() -> float:
    return 1.63 if passage.run==0 else .48

func walk(room, delta: float) -> Vector3:
    if status == "Idle" and not stroll.is_empty():
        if flat(position-stroll[0]).length() < .04: stroll.reverse()
        return flat(stroll[0]-position).normalized()*.73
    if status == "Retry":
        wait -= delta
        if wait <= 0: status = "Planning"
    var threshold := .68 if row.connection else .14
    if status == "Arrived" and not after.is_finite() and position.distance_to(target) > maxf(.36,threshold):
        status = "Planning"
    if status != "Walking": return Vector3.ZERO
    # Aim for the portal itself. At an occupied threshold the second
    # person can use the same validated crossing from just alongside.
    var reached := position.distance_to(target) < .14 or (stalled>.22 and position.distance_to(target)<threshold)
    if not passage.is_empty():
        reached = after.is_finite() and ((position.z-target.z)*direction_z > clearance()-.07 or stalled>.35)
    if reached:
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
    var speed := 1.04 if after.is_finite() else 1.72
    return direction * (speed * float(row.mobility) / 100.0)

func execute(room, delta: float) -> void:
    var desired := Vector3.ZERO if actions.sit > 0 and not row.performing else walk(room, delta)
    velocity.x = desired.x
    velocity.z = desired.z
    if not is_on_floor(): velocity.y -= delta * 16
    if is_on_floor() and desired.is_zero_approx():
        velocity = Vector3.ZERO
    else:
        move_and_slide()
    if not passage.is_empty() and row.place != null and absf(position.x-target.x) <= passage.half-.25 and absf(position.z-target.z) < .75:
        var side := (position.z-target.z)*direction_z
        if side <= -.03:
            before = position
            after = Vector3.INF
        elif side >= .03 and before.is_finite() and not after.is_finite() and is_on_floor():
            after = position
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
    if status == "Arrived" and position.distance_to(target) < (.69 if row.connection else .4) and is_on_floor():
        contact = {"Cross":row.connection} if row.connection else "Arrived"
    var foot := position
    if not passage.is_empty() and before.is_finite() and (after.is_finite() or position.distance_to(before) < .9):
        # Report the last point on the source side with the actual sweep.
        # Only the authority advances the itinerary to the receiving floor.
        foot = before
        if after.is_finite():
            contact = {"Passage":{"before":cm(before),"after":cm(after)}}
    var at := frame.affine_inverse() * foot
    return {"at":{"x":roundi(at.x * 100),"z":roundi(at.z * 100)}, "status":contact, "place":row.place}

func cm(at: Vector3) -> Array:
    return [roundi(at.x*100),roundi(at.y*100),roundi(at.z*100)]

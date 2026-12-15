extends Node3D
## Rust selects crew duties from the strategic day and incident history.
## Each loaded person retains one collision body throughout the shift.

const Figure := preload("res://district_figure.gd")
const Interactions := preload("res://foundry/physical_interactions.gd")
var physical: Interactions
const Lamp := preload("res://assets/industrial/models/relay_worklight.glb")
const Monitor := preload("res://assets/industrial/models/terminal_monitor.glb")

var relay_partner := 0
var relay_goal := Vector3.ZERO
var workers: Dictionary
var entries: Array

func point(at: Dictionary) -> Vector3:
    return Vector3(at.x * 0.01, 0.02, at.z * 0.01)

func build(views: Array, facility: Node3D) -> void:
    for row: Dictionary in views:
        var spec: Dictionary = row.definition
        var home := point(spec.desk)
        var station := point(spec.station)
        facility.block(station + Vector3.UP * 0.42, Vector3(0.7, 0.84, 0.45), "#606c60")
        var device: Node3D = (Monitor if spec.has("requires_load") else Lamp).instantiate()
        facility.add_child(device)
        device.position = station + Vector3.UP * 0.87
        facility.label_at(spec.name.to_upper(), home + Vector3.UP * 1.94, 0.0045)
        workers[int(spec.helper)] = {"body": null, "parked": null, "figure": null, "at": home + Vector3.RIGHT * 0.65,
            "dwell": 0.0, "goal": "", "path": PackedVector3Array(), "stall": 0.0, "detour": PackedVector3Array()}
    entries = views

signal arrived(id: int, helper: int, waypoint: int, at: Vector3)

func _activate(spec: Dictionary, worker: Dictionary) -> void:
    if worker.parked != null:
        worker.body = worker.parked
        worker.parked = null
        add_child(worker.body)
        worker.body.position = worker.at
        worker.body.velocity = Vector3.ZERO
        return
    var body := CharacterBody3D.new()
    body.name = "Resident%d" % int(spec.helper)
    body.collision_layer = 0
    body.collision_mask = 5
    var shape := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.27
    capsule.height = 1.72
    shape.shape = capsule
    shape.position.y = 0.86
    body.add_child(shape)
    var figure := Figure.new()
    body.add_child(figure)
    add_child(body)
    body.position = worker.at
    var kit := physical.props.get(StringName("crew.%d.kit" % int(spec.helper))) as RigidBody3D
    if kit != null:
        body.add_collision_exception_with(kit)
    figure.set_appearance(int(spec.helper))
    figure.set_workwear(spec.has("requires_load"), true)
    figure.set_coat(Color("#8d826b") if spec.has("requires_load") else Color("#76867b"))
    worker.body = body
    worker.figure = figure

func _deactivate(worker: Dictionary) -> void:
    worker.at = worker.body.position
    worker.parked = worker.body
    remove_child(worker.body)
    worker.body = null

func _route(spec: Dictionary, at: Vector3, field: bool) -> PackedVector3Array:
    var stops := PackedVector3Array()
    for via: Dictionary in spec.get("route", []):
        stops.append(point(via))
    if not field:
        stops.reverse()
    stops.append(point(spec.station if field else spec.desk) + Vector3.RIGHT * 0.65)
    var nearest := 0
    for i in range(1, stops.size()):
        if at.distance_squared_to(stops[i]) < at.distance_squared_to(stops[nearest]):
            nearest = i
    return stops.slice(nearest)

func _detour(body: CharacterBody3D, goal: Vector3) -> PackedVector3Array:
    # Search a short local section when a moved crate blocks an authored lane.
    var grid := AStarGrid2D.new()
    var start := Vector2i(roundi(body.position.x * 2), roundi(body.position.z * 2))
    var end := Vector2i(roundi(goal.x * 2), roundi(goal.z * 2))
    var low := start.min(end) - Vector2i(3, 3)
    var high := start.max(end) + Vector2i(3, 3)
    grid.region = Rect2i(low, high - low + Vector2i.ONE)
    grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
    grid.update()
    var cylinder := CylinderShape3D.new()
    cylinder.height = 1.4
    cylinder.radius = 0.31
    var query := PhysicsShapeQueryParameters3D.new()
    query.shape = cylinder
    query.collision_mask = 5
    var space := get_world_3d().direct_space_state
    for x in range(low.x, high.x + 1):
        for z in range(low.y, high.y + 1):
            var cell := Vector2i(x, z)
            if cell == start:
                continue
            query.transform.origin = Vector3(x * 0.5, 0.88, z * 0.5)
            if not space.intersect_shape(query, 1).is_empty():
                grid.set_point_solid(cell)
    var result := PackedVector3Array()
    for cell in grid.get_id_path(start, end).slice(1):
        result.append(Vector3(cell.x * 0.5, 0.02, cell.y * 0.5))
    return result


func _physics_process(delta: float) -> void:
    if physical == null:
        return
    for row: Dictionary in entries:
        var spec: Dictionary = row.definition
        var worker: Dictionary = workers[int(spec.helper)]
        var field: bool = row.helper_duty in ["Inspect", "Assist", "Dispatched"]
        var duty := "field" if field else "desk"
        var dispatched: bool = row.helper_duty == "Dispatched"
        if relay_partner == int(spec.helper):
            duty = "echo partner"
        elif dispatched:
            duty = "route/%d" % int(row.next_waypoint)
        var actor_pos := physical.pawn.position
        var here: Vector3 = worker.at if worker.body == null else worker.body.position
        var radius := 20.0 if worker.body != null else 17.0
        if here.distance_to(actor_pos) > radius:
            if worker.body != null:
                _deactivate(worker)
            continue
        if worker.body == null:
            _activate(spec, worker)
        var body := worker.body as CharacterBody3D
        var figure := worker.figure as Figure
        var kit := physical.props.get(StringName("crew.%d.kit" % int(spec.helper))) as RigidBody3D
        if worker.goal != duty:
            worker.path = _route(spec, body.position, field) if not dispatched and relay_partner != int(spec.helper) else PackedVector3Array()
            worker.detour = PackedVector3Array()
            worker.goal = duty
            worker.stall = 0.0
        var destination := point(spec.station if field else spec.desk) + Vector3.RIGHT * 0.65
        if relay_partner == int(spec.helper):
            destination = relay_goal
        elif dispatched and row.next_waypoint < spec.route.size():
            destination = point(spec.route[int(row.next_waypoint)])
        if row.phase != "Assign":
            worker.dwell = 0.0
        var goal: Vector3 = worker.detour[0] if not worker.detour.is_empty() else (worker.path[0] if not worker.path.is_empty() else destination)
        var offset := goal - body.position
        offset.y = 0.0
        var moving := offset.length() > 0.11
        var pace := minf(1.45, offset.length() / maxf(delta, 0.001)) if moving else 0.0
        var direction := offset.normalized()
        body.velocity = Vector3(direction.x * pace, body.velocity.y - 16.0 * delta, direction.z * pace)
        body.move_and_slide()
        if not moving:
            if not worker.detour.is_empty():
                worker.detour.remove_at(0)
            elif not worker.path.is_empty():
                worker.path.remove_at(0)
            elif row.phase == "Assign" and row.helper_duty == "Dispatched":
                worker.dwell += delta
                if worker.dwell >= 0.65:
                    worker.dwell = 0.0
                    var waypoint := int(row.next_waypoint) if row.next_waypoint < spec.route.size() else -1
                    arrived.emit(int(spec.id), int(spec.helper), waypoint, body.position)
        elif Vector2(body.get_real_velocity().x, body.get_real_velocity().z).length() < 0.3:
            worker.stall += delta
            if worker.stall > 0.55:
                worker.detour = _detour(body, worker.path[0] if not worker.path.is_empty() else destination)
                worker.stall = 0.0
        else:
            worker.stall = 0.0
        if moving:
            body.rotation.y = lerp_angle(body.rotation.y, atan2(direction.x, direction.z), minf(delta * 6.0, 1.0))
        var carry: bool = (moving or row.helper_duty == "Assist") and relay_partner != int(spec.helper) and kit != null and kit != physical.held and kit != physical.stored and kit.global_position.distance_to(body.global_position) < 1.65
        figure.pose(Vector2(body.velocity.x, body.velocity.z).length(), true, carry)
        if carry:
            var grip := body.to_global(Vector3(0.28, 0.84, 0.26))
            var spring := (grip - kit.global_position) * 90.0 - kit.linear_velocity * 15.0
            kit.apply_central_force(kit.mass * (spring + Vector3.UP * 9.8).limit_length(45.0))

func contact(interactions: Node, key: String) -> Dictionary:
    for row: Dictionary in entries:
        var spec: Dictionary = row.definition
        var radius := float(spec.contact.radius_cm) * 0.01
        var desk: bool = interactions.near(point(spec.desk) + Vector3.UP * 1.15, radius)
        var station: bool = interactions.near(point(spec.station) + Vector3.UP * 1.35, radius)
        if not desk and not station:
            continue
        if spec.has("signal"):
            if not desk:
                continue
            if row.phase == null:
                return {"id": int(spec.id), "action":"BeginRelay" if key == "G" else "Begin", "hint":"E  Solo    G  Relay doubles", "briefing":spec.briefing}
            if row.phase == "Abandon" or maxi(int(row.score.player_hits), int(row.score.rival_hits)) >= int(spec.signal.shields):
                return {"id":int(spec.id), "action":"BeginRelay" if key == "G" else "Begin", "hint":"E  Solo rematch    G  Relay doubles", "briefing":spec.briefing}
            return {"id":int(spec.id), "action":"Abandon" if key == "H" else "", "hint":"H  Withdraw from round", "briefing":""}
        var action := ""
        var hint := ""
        match row.phase:
            null:
                if desk:
                    action = "Begin" if row.available else ""
                    hint = "E  Briefing · " + spec.name if row.available else "Reader waiting for tagged case"
            "Begin", "Resume":
                if desk:
                    action = "Assign" if key == "E" else "Interrupt"
                    hint = "E  Delegate   H  Suspend   ·  " + spec.task
                elif station:
                    action = "Assist"
                    hint = "E  " + spec.task
            "Assign":
                if desk:
                    action = "Interrupt" if key == "H" else ""
                    hint = "Helper en route · H  Suspend"
            "Interrupt":
                if desk:
                    action = "Resume" if key == "E" else "Abandon"
                    hint = "E  Resume   H  Close incident"
            _:
                if desk:
                    hint = "%s · %s · %s" % [row.helper_name, row.phase, row.helper_duty]
        if not hint.is_empty():
            return {"id": int(spec.id), "action": action, "hint": hint, "briefing": spec.briefing}
    for row: Dictionary in entries:
        var spec: Dictionary = row.definition
        var body := workers[int(spec.helper)].body as CharacterBody3D
        if body != null and interactions.near(body.global_position + Vector3.UP, 1.4):
            var line := "I'm at the shift desk today."
            match str(row.helper_duty):
                "Inspect": line = "Checking the field contact. The briefing is back at the desk."
                "Assist": line = "I'll take the kit. You can try the contact, or delegate from the desk."
                "Stand by": line = "I'm standing by. Check with the desk when you're ready."
            return {"id": int(spec.id), "action": "Talk", "hint": "E  Talk to " + row.helper_name,
                "briefing": row.helper_name + " · " + line}
    return {}


func restore_presence() -> void:
    for row: Dictionary in entries:
        var worker: Dictionary = workers[int(row.definition.helper)]
        var here := point(row.helper_at)
        if row.phase != "Assign" or row.next_waypoint == 0:
            here += Vector3.RIGHT * 0.65
        worker.at = here
        worker.goal = ""
        worker.dwell = 0.0
        if worker.body != null:
            worker.body.position = here
            worker.body.velocity = Vector3.ZERO


func _exit_tree() -> void:
    for worker: Dictionary in workers.values():
        if worker.parked != null:
            worker.parked.free()
            worker.parked = null

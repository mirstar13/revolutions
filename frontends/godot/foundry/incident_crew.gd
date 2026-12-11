extends Node3D
## Rust selects crew duties from the strategic day and incident history.
## Each loaded person retains one collision body throughout the shift.

const Figure := preload("res://district_figure.gd")
const Interactions := preload("res://foundry/physical_interactions.gd")
var physical: Interactions
const Lamp := preload("res://assets/industrial/models/relay_worklight.glb")
const Monitor := preload("res://assets/industrial/models/terminal_monitor.glb")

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
        body.position = home + Vector3.RIGHT * 0.65
        figure.set_appearance(int(spec.helper))
        figure.set_workwear(spec.has("requires_load"), true)
        figure.set_coat(Color("#8d826b") if spec.has("requires_load") else Color("#76867b"))
        workers[int(spec.helper)] = {"body":body, "figure":figure}
    entries = views

func _physics_process(delta: float) -> void:
    if physical == null:
        return
    for row: Dictionary in entries:
        var spec: Dictionary = row.definition
        var worker: Dictionary = workers[int(spec.helper)]
        var body := worker.body as CharacterBody3D
        var figure := worker.figure as Figure
        var kit := physical.props.get(StringName("crew.%d.kit" % int(spec.helper))) as RigidBody3D
        var assigned: bool = row.helper_duty in ["Inspect", "Assist"]
        var goal := point(spec.station if assigned else spec.desk) + Vector3.RIGHT * 0.65
        var offset := goal - body.position
        offset.y = 0.0
        var moving := offset.length() > 0.11
        var pace := minf(1.45, offset.length() / maxf(delta, 0.001)) if moving else 0.0
        var direction := offset.normalized()
        body.velocity = Vector3(direction.x * pace, body.velocity.y - 16.0 * delta, direction.z * pace)
        body.move_and_slide()
        if moving:
            body.rotation.y = lerp_angle(body.rotation.y, atan2(direction.x, direction.z), minf(delta * 6.0, 1.0))
        var carry: bool = (moving or row.helper_duty == "Assist") and kit != null and kit != physical.held and kit != physical.stored and kit.global_position.distance_to(body.global_position) < 1.65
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
        var action := ""
        var hint := ""
        match row.phase:
            null:
                if desk:
                    action = "Begin" if row.available else ""
                    hint = "E  Briefing · " + spec.name if row.available else "Reader waiting for tagged case"
            "Begin", "Resume":
                if desk:
                    action = "Delegate" if key == "E" else "Interrupt"
                    hint = "E  Delegate   H  Suspend   ·  " + spec.task
                elif station:
                    action = "Assist"
                    hint = "E  " + spec.task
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
        if interactions.near(body.global_position + Vector3.UP, 1.4):
            var line := "I'm at the shift desk today."
            match str(row.helper_duty):
                "Inspect": line = "Checking the field contact. The briefing is back at the desk."
                "Assist": line = "I'll take the kit. You can try the contact, or delegate from the desk."
                "Stand by": line = "I'm standing by. Check with the desk when you're ready."
            return {"id": int(spec.id), "action": "Talk", "hint": "E  Talk to " + row.helper_name,
                "briefing": row.helper_name + " · " + line}
    return {}

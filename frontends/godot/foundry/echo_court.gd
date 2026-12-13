extends Node3D
## Transient signal trial. The native journal accepts a bounded sequence of contacts.
const Feedback := preload("res://foundry/arcade_feedback.gd")

var row: Dictionary
var pawn: CharacterBody3D
var crew: Node3D
var local_id: int
var active := false
var pressure := 1.0
var aimed_camera: Camera3D
var original_fov := 75.0
var cooldown := 0.0
var charge := 0.0
var echo_at := Vector3.ZERO
var warning := MeshInstance3D.new()
var outbound := Feedback.new()
var inbound := Feedback.new()
var relay := Feedback.new()
var relay_time := 0.0
signal contact(encounter: int, round_id: int, beat: int, receiver: int, emitter: int)
var issued: Array[int] = []
var slot := 0
var cells := [3, 2]
var cycling := 0.0
const CAPACITY := [3, 2]
const EMITTER_NAMES := ["Halo", "Prism"]

func swap() -> void:
    if cycling <= 0.0 and issued.size() > 1:
        slot = 1 - slot
        _display_cell()

func _display_cell() -> void:
    outbound.set_pattern(StringName(EMITTER_NAMES[slot]))
    outbound.cell_status(cells[slot], CAPACITY[slot])

func cycle_cell() -> void:
    if cycling <= 0.0 and cells[slot] < CAPACITY[slot]:
        cycling = 1.15


func _ready() -> void:
    add_child(outbound)
    add_child(inbound)
    add_child(relay)
    var halo := TorusMesh.new()
    halo.inner_radius = 0.72
    halo.outer_radius = 0.84
    halo.rings = 32
    halo.ring_segments = 5
    warning.mesh = halo
    var material := StandardMaterial3D.new()
    material.albedo_color = Color("#d9ac71")
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    warning.material_override = material
    warning.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(warning)
    warning.hide()

func reduced(value: bool) -> void:
    outbound.set_reduced_effects(value)
    inbound.set_reduced_effects(value)
    relay.set_reduced_effects(value)

func rival() -> CharacterBody3D:
    return null if row.is_empty() else crew.workers[int(row.definition.helper)].body as CharacterBody3D

func sync(state: Dictionary) -> void:
    var was_active := active
    var old_round := 0 if row.is_empty() else int(row.score.round)
    row = {}
    local_id = int(state.actor)
    for entry: Dictionary in state.encounters:
        if entry.definition.has("signal"):
            row = entry
            break
    active = not row.is_empty() and row.phase != null and row.phase != "Abandon" and not complete()
    issued.clear()
    if not row.is_empty():
        for item: Dictionary in state.inventory.get("issued", []):
            if row.definition.signal.emitters.has(item.id):
                issued.append(int(item.id))
    crew.relay_partner = int(row.definition.signal.partner.person) if active and row.score.doubles else 0
    if crew.relay_partner:
        crew.relay_goal = crew.point(row.definition.station) + Vector3(-1.85, 0, 0.65)
    else:
        relay.unequip()
    if active and (not was_active or old_round != int(row.score.round)):
        cells = [3, 2]
        slot = 0 if issued.has(int(row.definition.signal.emitters[0])) else 1
        cycling = 0.0
        charge = 0.0
        relay_time = 0.0
        cooldown = 0.0
        outbound.equip(pawn)
        _display_cell()
    if not active:
        warning.hide()
        outbound.unequip()
        inbound.unequip()

func complete() -> bool:
    return maxi(int(row.score.player_hits), int(row.score.rival_hits)) >= int(row.definition.signal.shields)

func in_court() -> bool:
    return not row.is_empty() and pawn.position.distance_to(crew.point(row.definition.station)) <= float(row.definition.signal.radius_cm) * 0.01

func hint() -> String:
    if not active or not in_court():
        return ""
    return "Echo approaching · move off the ring" if warning.visible else "Click  Fire    RMB  Aim    Q  Emitter    R  Cycle cell"

func score_text() -> String:
    if row.is_empty() or row.phase == null or row.phase == "Abandon" or not in_court():
        return ""
    if complete():
        return "Round complete · %s receiver disabled" % (row.helper_name if int(row.score.player_hits) >= int(row.definition.signal.shields) else "Your")
    var equipment := "Cycling %.1f s" % cycling if cycling > 0 else "%s · %d/%d" % [EMITTER_NAMES[slot], cells[slot], CAPACITY[slot]]
    if row.score.doubles:
        equipment += " · Partner %d" % int(row.score.partner_hits)
    return "Echo court   %d–%d   ·   %s" % [int(row.score.player_hits), int(row.score.rival_hits), equipment]

func _clear(origin: Vector3, end: Vector3) -> bool:
    var ray := PhysicsRayQueryParameters3D.create(origin, end, 5, [pawn.get_rid()])
    return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func fire() -> bool:
    if not active or not in_court():
        return false
    var opponent := rival()
    if cooldown > 0.0 or cycling > 0.0 or cells[slot] <= 0 or opponent == null or not issued.has(int(row.definition.signal.emitters[slot])):
        return true
    cooldown = 0.38 if slot == 0 else 0.78
    cells[slot] -= 1
    _display_cell()
    var camera := get_viewport().get_camera_3d()
    var target := opponent.global_position + Vector3.UP * 1.18
    var aim := -camera.global_basis.z
    var depth := (target - camera.global_position).dot(aim)
    var nearest := camera.global_position + aim * clampf(depth, 0.25, 16.0)
    var origin: Vector3 = pawn.eyes.global_position
    var hit := depth > 0.0 and origin.distance_to(target) <= (12.0 if slot == 0 else 4.8) and target.distance_to(nearest) <= (0.62 if slot == 0 else 1.3) and _clear(camera.global_position, target) and _clear(origin, target)
    outbound.pulse(origin, target if hit else nearest, hit)
    if hit:
        _score(int(row.definition.helper))
    return true

func _score(receiver: int, from_partner := false) -> void:
    var ordinal := 1 + int(row.score.player_hits) + int(row.score.rival_hits)
    var emitter := int(row.definition.signal.rival_emitter) if receiver == local_id else int(row.definition.signal.emitters[slot])
    if from_partner:
        emitter = int(row.definition.signal.partner.emitter)
    contact.emit(int(row.definition.id), int(row.score.round), ordinal, receiver, emitter)
    if complete():
        if receiver == local_id:
            pawn.begin_fall()
        else:
            var worker: Dictionary = crew.workers[int(row.definition.helper)]
            if worker.body != null:
                worker.figure.start_fall(worker.body)


func _release_aim() -> void:
    if is_instance_valid(aimed_camera):
        aimed_camera.fov = original_fov
    aimed_camera = null

func _exit_tree() -> void:
    _release_aim()

func tick(delta: float) -> void:
    var camera := get_viewport().get_camera_3d()
    var aiming: bool = active and in_court() and pawn.movement_enabled and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
    if aimed_camera != camera or not aiming:
        _release_aim()
    if aiming and camera != null:
        if aimed_camera == null:
            aimed_camera = camera
            original_fov = camera.fov
        camera.fov = move_toward(camera.fov, original_fov * 0.78, delta * 110.0)
    if not active or not in_court() or rival() == null:
        warning.hide()
        charge = 0.0
        return
    var opponent := rival()
    if row.score.doubles:
        var teammate := crew.workers[crew.relay_partner].body as CharacterBody3D
        if teammate != null:
            relay.equip(teammate)
            relay_time += delta
            var start := teammate.global_position + Vector3.UP * 1.18
            var target := opponent.global_position + Vector3.UP * 1.18
            if relay_time >= 2.8 and start.distance_to(target) <= 7.0 and _clear(start, target):
                relay_time = 0.0
                relay.pulse(start, target, true)
                _score(int(row.definition.helper), true)
                if not active: return
    inbound.equip(opponent)
    outbound.mount_receiver(opponent)
    cooldown = maxf(0.0, cooldown - delta)
    if cycling > 0.0:
        cycling = maxf(0.0, cycling - delta)
        outbound.cycling_pose(cycling / 1.15)
        if cycling == 0.0:
            cells[slot] = CAPACITY[slot]
            _display_cell()
    charge += delta * pressure
    if charge >= 1.5 and not warning.visible:
        echo_at = pawn.global_position
        warning.global_position = echo_at + Vector3.UP * 0.07
        warning.show()
    if charge >= 2.45:
        charge = 0.0
        warning.hide()
        var origin := opponent.global_position + Vector3.UP * 1.18
        var end := echo_at + Vector3.UP * 0.65
        var hit := Vector2(pawn.position.x - echo_at.x, pawn.position.z - echo_at.z).length() < 0.82 and _clear(origin, end)
        inbound.pulse(origin, end, hit)
        if hit:
            _score(local_id)

extends Node3D
## Build and compose the service yard and its connected district.

const Pawn = preload("res://yard_pawn.gd")
const ClinicBlock = preload("res://clinic_block.gd")
const CompanionActor = preload("res://companion_actor.gd")
const IndustrialYard = preload("res://industrial_yard.gd")
const YardTerminal = preload("res://yard_terminal.gd")
const TerminalController = preload("res://terminal_controller.gd")
const CartridgeModel := preload("res://assets/industrial/models/relay_cartridge.glb")
const CarryPresentation = preload("res://carry_presentation.gd")
const Monitor := preload("res://assets/industrial/models/terminal_monitor.glb")
const SERVICE_FLOOR := Rect2(-10.4,-7.9,20.8,16.3)
const YARD_CONTROLS := "WASD Move  ·  Mouse Look  ·  V View  ·  E Use  ·  Click Pulse  ·  Tab Journal"
const WALK_CONTROLS := "WASD Move  ·  Mouse Look  ·  V View  ·  E Use  ·  Tab Journal"
const PulseEncounter = preload("res://pulse_encounter.gd")
const LocalInventory = preload("res://local_inventory.gd")
const DistrictAtmosphere = preload("res://district_atmosphere.gd")
const DistrictInteractions = preload("res://district_interactions.gd")

signal action_requested(action: String, at: Vector3)
signal courtyard_conversation(resident: int, at: Vector3, peer: Vector3)

var pawn: Pawn
var model: Dictionary
var district_model: Dictionary
var connected := false
var walk
var interior := false
var block: ClinicBlock
var player_look := {}
var mira := false
var companion_look := {}
var companion: CompanionActor
var inventory: LocalInventory
var targets: Dictionary
var gate: StaticBody3D
var industrial := IndustrialYard.new()
var atmosphere := DistrictAtmosphere.new()
var interactions := DistrictInteractions.new()
var encounter := PulseEncounter.new()
var relay: MeshInstance3D
var hud: Label
var base_hud_text := ""
var prompt: Label
var reticle: Label
var note: Label
var terminal_session := TerminalController.new()
var console_focused: bool:
    get:
        return not terminal_session.station.is_empty()
var focused_action: String:
    get:
        return terminal_session.station
var terminals: Dictionary = {}
var rack: StaticBody3D
var relay_placement := CarryPresentation.new()
var rack_label: Label3D
var paused := false
var pending_action := ""
var notice_text := ""
var shift_notice: Node3D
var notice_time := 0.0
var notice_is_dialogue := false

const LoadFixture = preload("res://foundry/load_fixture.gd")
const FixtureAudio = preload("res://foundry/contact_audio.gd")
var furniture: Dictionary[StringName, LoadFixture]
var fixture_audio: FixtureAudio
var furniture_model: Array

func sync_furniture(view: Array, scatter := false, restored := false, height := 0.0, walk = null) -> void:
    furniture_model = view
    var shown := {}
    for entry: Dictionary in view:
        var id := StringName(entry.id)
        shown[id] = true
        var fixture := furniture.get(id) as LoadFixture
        if fixture == null:
            fixture = LoadFixture.new()
            fixture.configure_fixture(entry)
            add_child(fixture)
            fixture.position = Vector3(entry.at.x * 0.01, height + fixture.bounds.y * 0.5, entry.at.z * 0.01)
            if walk and entry.has("space"):
                fixture.position = walk.district(entry.space, fixture.position)
                fixture.rotation.y = walk.rooms[entry.space].rotation.y
            fixture.collision_layer = 1
            if fixture_audio == null:
                fixture_audio = FixtureAudio.new()
                add_child(fixture_audio)
            fixture.impact.connect(fixture_audio.play_contact)
            if height == 0 and not entry.has("space"): _sign(fixture.definition.label, fixture.position + Vector3.UP * (fixture.bounds.y * 0.5 + 0.35)).reparent(fixture, true)
            furniture[id] = fixture
        if fixture.broken != entry.broken and scatter:
            fixture_audio.play_contact(fixture.position, fixture.definition.audio, 0.85)
        if restored:
            fixture.clear_fragments()
        fixture.set_broken(entry.broken, scatter)
    for id in furniture.keys():
        if not shown.has(id):
            furniture[id].clear_fragments()
            furniture[id].queue_free()
            furniture.erase(id)

func fixture_contact() -> Dictionary:
    for entry: Dictionary in furniture_model:
        var fixture := furniture[StringName(entry.id)]
        if not _near(fixture.position, entry.radius_cm * 0.01):
            continue
        var target := fixture.position + Vector3.UP * fixture.bounds.y * 0.5
        var ray := PhysicsRayQueryParameters3D.create(pawn.eyes.global_position, target, 1, [pawn.get_rid(), fixture.get_rid()])
        if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
            return entry
    return {}

func _position(key: String) -> Vector3:
    var point: Dictionary = model.layout[key]
    return Vector3(point.x * 0.01, 0.0, point.z * 0.01)

func _ready() -> void:
    targets = {
        "ConsoleShutdown": _position("console"),
        "OpenGate": _position("gate") + Vector3(0, 0, 0.48),
        "RestoreRelay": _position("relay"),
        "UseAid": _position("aid"),
    }
    add_child(industrial)
    var center := SERVICE_FLOOR.get_center()
    var floor_mesh := _box(self, Vector3(center.x, -0.25, center.y),
        Vector3(SERVICE_FLOOR.size.x, 0.5, SERVICE_FLOOR.size.y), "#3a4143", true)
    floor_mesh.material_override = industrial.concrete
    for x in [-10.2, 10.2]:
        var wall := _box(self, Vector3(x, 1.8, 0.25), Vector3(0.45, 3.6, 16.3), "#495052", true)
        wall.material_override = industrial.concrete
    var end_wall := _box(self, Vector3(0, 1.8, -7.8), Vector3(20.8, 3.6, 0.45), "#495052", true)
    end_wall.material_override = industrial.concrete
    if district_model.is_empty():
        _box(self, Vector3(0, 1.8, 8.25), Vector3(20.8, 3.6, 0.45), "#495052", true)
    else:
        for side in [-1, 1]:
            _box(self, Vector3(side * 6.4, 1.8, 8.25), Vector3(8.0, 3.6, 0.45), "#495052", true)
        block = ClinicBlock.new()
        add_child(block)
        block.build(self, district_model)
    var gate_pos := _position("gate")
    for side in [-1, 1]:
        var width := 10.2 - (1.3 + gate_pos.x * float(side))
        var bulkhead := _box(self, gate_pos + Vector3(side * (1.3 + width * 0.5), 1.8, 0), Vector3(width, 3.6, 0.45), "#596161", true)
        bulkhead.material_override = industrial.steel
        _box(self, gate_pos + Vector3(side * (1.3 + width * 0.5), 1.12, 0.239), Vector3(width, 0.14, 0.025), "#a7854e")
    gate = StaticBody3D.new()
    gate.position = gate_pos
    add_child(gate)
    _box(gate, Vector3(0, 1.6, 0), Vector3(2.6, 3.2, 0.32), "#626b64", true)
    for y in [0.42, 0.85, 1.28, 1.71, 2.14, 2.57, 3.0]:
        var shutter := _box(gate, Vector3(0, y, 0.17), Vector3(2.55, 0.36, 0.09), "#ffffff")
        shutter.material_override = industrial.steel
    industrial.build(self, gate_pos, targets.RestoreRelay)
    _station("SERVICE CONTROL", targets.ConsoleShutdown, "#429e95")
    _add_terminal("ConsoleShutdown", targets.ConsoleShutdown + Vector3(0, 1.16, 0.21), targets.ConsoleShutdown + Vector3(0, 1.45, 1.95))
    _station("FIRST AID", targets.UseAid, "#689b78")
    relay = _station("", targets.RestoreRelay, "#a9644e")
    _add_terminal("RestoreRelay", industrial.relay_status.position, targets.RestoreRelay + Vector3(0, 1.54, 2.48))
    rack = StaticBody3D.new()
    add_child(rack)
    _box(rack, Vector3(0, 0.38, 0), Vector3(1.0, 0.76, 0.72), "#536966", true)
    _box(rack, Vector3(0, 0.77, 0), Vector3(1.10, 0.1, 0.78), "#768480")
    rack_label = _sign("RELAY CARTRIDGE", Vector3.ZERO)
    rack_label.reparent(rack, false)
    rack_label.position.y = 1.39
    _sign("SERVICE GATE", gate_pos + Vector3(0, 3.43, 0.49))

    encounter.position = _position("automaton")
    add_child(encounter)
    encounter.build(self, model.hazard_cm * 0.01)

    # Low trim marks the two side lanes without blocking either route.
    for x in [-6.9, 6.9]:
        _box(self, Vector3(x, 0.015, 5.75), Vector3(0.16, 0.03, 3.4), "#699488")
    for z in [3.7, 4.5, 5.3, 6.1]:
        for x in [-1.08, 1.08]:
            _box(self, Vector3(x, 0.007, z), Vector3(0.10, 0.014, 0.40), "#b0a078")
    if not player_look.is_empty():
        atmosphere.baseline.ambient_energy = 0.76
        atmosphere.baseline.daylight = Color("ffe6be")
        atmosphere.baseline.background = Color("6c858c")
        atmosphere.sunlight.shadow_enabled = true
        atmosphere.sunlight.directional_shadow_max_distance = 23.0
    add_child(atmosphere)

    pawn = Pawn.new()
    if not player_look.is_empty():
        pawn.body_mesh.local_player = true
        pawn.full_body_first_person = pawn.body_mesh.dress(player_look, mira)
    pawn.position = _position("entrance")
    add_child(pawn)
    pawn.fit_camera()
    _build_hud()
    update_model(model)

func _box(parent: Node3D, at: Vector3, size: Vector3, color: String, solid: bool = false) -> MeshInstance3D:
    var instance := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = size
    instance.mesh = mesh
    instance.position = at
    var material := StandardMaterial3D.new()
    material.albedo_color = Color(color)
    material.roughness = 0.92
    instance.material_override = material
    parent.add_child(instance)
    if solid:
        _collision_box(parent, at, size)
    return instance

func _collision_box(parent: Node3D, at: Vector3, size: Vector3) -> void:
    var body := parent as StaticBody3D
    if body == null:
        body = StaticBody3D.new()
        body.position = at
        parent.add_child(body)
    var shape := BoxShape3D.new()
    shape.size = size
    var collision := CollisionShape3D.new()
    collision.shape = shape
    if body == parent:
        collision.position = at
    body.add_child(collision)

func _station(text: String, at: Vector3, color: String) -> MeshInstance3D:
    _box(self, at + Vector3.UP * 0.39, Vector3(0.8, 0.78, 0.6), "#4d5858", true)
    industrial.decorate_station(self, at)
    var lamp := _box(self, at + Vector3.UP * 0.96, Vector3(0.62, 0.34, 0.39), color)
    if not text.is_empty():
        _sign(text, at + Vector3.UP * 1.48)
    return lamp

func _sign(text: String, at: Vector3) -> Label3D:
    var label := Label3D.new()
    label.text = text
    label.position = at
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.outline_size = 8
    add_child(label)
    return label

func _add_terminal(action: String, screen_at: Vector3, camera_at: Vector3) -> void:
    if action == "ConsoleShutdown":
        var housing := Monitor.instantiate() as Node3D
        housing.position = screen_at + Vector3(0, -0.335, -0.12)
        housing.rotation.y = PI
        add_child(housing)
    var terminal := YardTerminal.new()
    terminal.position = camera_at
    terminal.screen = _sign("", screen_at)
    terminal.screen.font_size = 27
    terminal.screen.modulate = Color("#a3f4cb")
    if action == "ConsoleShutdown":
        terminal.screen.billboard = BaseMaterial3D.BILLBOARD_DISABLED
        terminal.screen.pixel_size = 0.003
        terminal.screen.outline_size = 4
    add_child(terminal)
    terminal.look_at(terminal.screen.global_position)
    terminals[action] = terminal

func _update_terminals() -> void:
    var console: YardTerminal = terminals.ConsoleShutdown
    var interlock := "AUTOMATON ONLINE" if model.route == null else "INTERLOCK RELEASED"
    if model.relay_restored:
        interlock += "\nRELAY IN SERVICE"
    console.configure(interlock, "Shut down", model.route == null)
    var relay_terminal: YardTerminal = terminals.RestoreRelay
    relay_terminal.screen.visible = console_focused and focused_action == "RestoreRelay"
    industrial.relay_status.visible = not relay_terminal.screen.visible
    var status_text: String = {
        "AtRack": "RELAY OFFLINE\nCollect the cartridge from the rack.",
        "CheckedOut": "RELAY OFFLINE\nCartridge checked out.",
        "Carried": "RELAY OFFLINE\nCartridge ready for installation.",
        "Installed": "RELAY IN SERVICE",
    }.get(model.get("cartridge"), "RELAY OFFLINE")
    relay_terminal.configure(status_text, "Install cartridge", model.get("cartridge") == "Carried")

func _build_hud() -> void:
    var canvas := CanvasLayer.new()
    canvas.layer = 1
    add_child(canvas)
    hud = Label.new()
    hud.position = Vector2(26, 22)
    hud.add_theme_font_size_override("font_size", 22)
    hud.add_theme_constant_override("outline_size", 6)
    canvas.add_child(hud)
    prompt = Label.new()
    prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    prompt.add_theme_font_size_override("font_size", 21)
    prompt.add_theme_constant_override("outline_size", 5)
    canvas.add_child(prompt)
    _position_prompt(false)
    reticle = Label.new()
    reticle.set_anchors_preset(Control.PRESET_CENTER)
    reticle.offset_left = -8
    reticle.offset_top = -12
    reticle.text = "+"
    reticle.add_theme_constant_override("outline_size", 4)
    canvas.add_child(reticle)
    note = Label.new()
    note.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
    note.offset_left = 26
    note.offset_top = -42
    note.add_theme_constant_override("outline_size", 5)
    note.text = YARD_CONTROLS
    canvas.add_child(note)

func _position_prompt(at_bottom: bool, bottom_offset := -54.0) -> void:
    prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM if at_bottom else Control.PRESET_CENTER, false)
    prompt.offset_left = -320
    prompt.offset_right = 320
    prompt.offset_top = bottom_offset if at_bottom else 34.0
    prompt.offset_bottom = prompt.offset_top

func update_model(snapshot: Dictionary) -> void:
    model = snapshot
    var offline: bool = model.route != null
    if console_focused and (model.own_health == 0 or (focused_action == "ConsoleShutdown" and offline) or (focused_action == "RestoreRelay" and model.relay_restored)):
        close_console()
    _update_terminals()
    rack.visible = model.layout.has("cartridge_rack")
    if rack.visible:
        rack.position = _position("cartridge_rack")
    for node in rack.get_children():
        if node is CollisionShape3D:
            node.set_deferred("disabled", not rack.visible)
    var cartridge: Variant = model.get("cartridge")
    rack_label.text = "CARTRIDGE RACK"
    match cartridge:
        "AtRack":
            rack_label.text = "RELAY CARTRIDGE"
            relay_placement.place("cartridge", CartridgeModel, rack, Vector3(0, 0.93, 0))
        "Carried":
            rack_label.text += "\nCHECKED OUT"
            relay_placement.place("cartridge", CartridgeModel, pawn.head, Vector3(0.37, -0.33, -0.54), 0.5)
        "Installed":
            rack_label.text += "\nINSTALLED"
            relay_placement.place("cartridge", CartridgeModel, self, targets.RestoreRelay + Vector3(0.12, 1.18, 0.0))
        _:
            if cartridge != null:
                rack_label.text += "\nCHECKED OUT"
            relay_placement.keep({})
    pawn.carrying_cartridge = cartridge == "Carried"
    encounter.set_online(not offline)
    gate.visible = not model.gate_open
    for node in gate.get_children():
        if node is CollisionShape3D:
            node.set_deferred("disabled", model.gate_open)
    relay.material_override.albedo_color = Color("#80c6a4") if model.relay_restored else Color("#a9644e")
    industrial.set_service(model.relay_restored)
    pawn.movement_enabled = not paused and not console_focused and model.own_health > 0
    var objective := "Stop the automaton or use the side console."
    if offline:
        objective = "Open the service gate." if not model.gate_open else "Reach and restore the relay."
    if model.gate_open and cartridge == "AtRack":
        objective = "Collect the relay cartridge from the rack."
    elif cartridge == "Carried":
        objective = "Install the cartridge at the relay controls."
    if model.relay_restored:
        objective = "Service restored · %s route" % model.route
    if block != null:
        block.update_model(district_model)
        objective = block.objective(model, companion.model if companion != null else {})
    var automaton_status := "Automaton offline" if offline else "Automaton integrity %d / %d" % [model.integrity, model.layout.integrity]
    base_hud_text = ("VELIN DISTRICT" if block != null else "VELIN SERVICE YARD") + "\nCondition %d / %d  ·  %s\n%s" % [model.own_health, model.max_health, automaton_status, objective]
    hud.text = base_hud_text

func set_paused(value: bool) -> void:
    close_console()
    paused = value
    pawn.pose_paused = value and connected
    if block != null:
        block.set_street_paused(value)
    pawn.movement_enabled = not paused and not console_focused and model.own_health > 0
    if companion != null:
        companion.paused = paused or not companion.mounted
    prompt.visible = not paused
    if paused:
        pending_action = ""

func reset_position(reset_peer := true) -> void:
    close_console()
    pawn.reset_at(_position("entrance"))
    if reset_peer and companion != null:
        companion.reset_at_checkpoint()
    encounter.reset(model.hazard_cm * 0.01)
    pending_action = ""

func close_console() -> void:
    terminal_session.close(self)
    pending_action = ""
    if not terminals.is_empty():
        _update_terminals()
    pawn.movement_enabled = not paused and model.own_health > 0

func _terminal_for(action: String) -> YardTerminal:
    if action == "RestoreRelay" and not rack.visible:
        return null
    if action == "CivicNotice" and block != null and block.plaza != null:
        return block.plaza.reader
    if terminals.has(action):
        return terminals[action]
    if block != null and block.quarter != null:
        return block.quarter.terminals.get(action) as YardTerminal
    return null

func _near(target: Vector3, radius: float) -> bool:
    return DistrictInteractions.near(pawn.global_position, target, radius)

func _visible_target(target: Vector3) -> bool:
    return DistrictInteractions.visible(pawn.head.global_position, target, pawn)

func on_service_floor() -> bool:
    return SERVICE_FLOOR.has_point(Vector2(pawn.position.x,pawn.position.z))

func _can_pulse() -> bool:
    var target := encounter.global_position
    var at := pawn.global_position
    var flat_direction := Vector3(target.x - at.x, 0, target.z - at.z)
    return model.route == null and encounter.cooldown <= 0.0 and _near(target, model.pulse_cm * 0.01) and (
        flat_direction.length_squared() < 0.04 or -pawn.basis.z.dot(flat_direction.normalized()) > 0.60
    ) and _visible_target(target)

func update_companion(view: Dictionary, look := {}) -> void:
    var refit := companion_look != look
    companion_look = look
    if companion != null and (refit or view.is_empty() or companion.model.layout != view.layout):
        remove_child(companion)
        companion.queue_free()
        companion = null
    if view.is_empty():
        pawn.carrying_parcel = false
        return
    if companion == null:
        companion = CompanionActor.new()
        companion.yard = self
        companion.model = view
        companion.paused = paused or not companion.mounted
        add_child(companion)
    else:
        companion.update_model(view)
    pawn.carrying_parcel = district_model.get("carrying", 0) > 0

func _near_companion() -> bool:
    if walk and companion:
        if not interior and walk.rooms.has(companion.model.space): return false
        if companion.mode()=="AtPost" and not companion.footsteps.is_empty(): return false
        if absf(pawn.position.y-companion.position.y)>1.3: return false
    return companion != null and companion.model.available_to_actor and _near(companion.position, companion.model.use_cm * 0.01) and _visible_target(companion.position)

func update_inventory(view: Dictionary) -> void:
    pawn.carrying_case = view.get("carried") != null
    if inventory != null and (view.is_empty() or not inventory.same_layout(view)):
        remove_child(inventory)
        inventory.queue_free()
        inventory = null
    if view.is_empty():
        return
    if inventory == null:
        inventory = LocalInventory.new()
        add_child(inventory)
        inventory.build(self, view)
    else:
        inventory.update_model(self, view)

func companion_at_intake(site := Vector3.INF) -> bool:
    if companion == null or not companion.model.carrying or not companion.model.available_to_actor:
        return false
    var limit: float = companion.model.intake_cm * 0.01
    var intake: Vector3 = block.intake if not site.is_finite() else site
    return companion.position.distance_to(intake) <= limit and _near(companion.position, limit) and _visible_target(companion.position)

func _interaction() -> String:
    return interactions.discover(self)

func flash_notice(message: String, dialogue := false) -> void:
    notice_text = message
    notice_time = 5.0 if dialogue else 3.0
    notice_is_dialogue = dialogue

func _physics_process(delta: float) -> void:
    if paused:
        return
    var profile := atmosphere.baseline
    var status_text := base_hud_text
    if block != null and block.quay != null:
        var basin = block.quay.freight
        if basin != null:
            basin.recover_fall(self)
        if block.quay.contains(pawn.position):
            profile = DistrictAtmosphere.COASTAL
            status_text = "EAST QUAY\nCondition %d / %d" % [model.own_health, model.max_health]
            if basin != null and basin.contains(pawn.position):
                status_text = "FREIGHT BASIN\nCondition %d / %d\n%s" % [model.own_health, model.max_health, basin.status()]
    if block != null and block.quarter != null and block.quarter.contains(pawn.position):
        profile = DistrictAtmosphere.COURTYARD
        status_text = "WORKERS' QUARTER\nCondition %d / %d\n%s" % [model.own_health, model.max_health, block.quarter.status()]
    atmosphere.follow(profile, delta)
    if interior:
        pending_action = ""
        return
    if hud.text != status_text:
        hud.text = status_text
    interactions.step(self, delta)
    if encounter.step(delta, pawn.global_position, pawn.is_on_floor(), model.route == null and model.own_health > 0):
        action_requested.emit("HazardContact", pawn.global_position)

func _request_pulse(can_pulse: bool) -> void:
    if can_pulse:
        encounter.begin_attempt()
        var integrity_before: int = model.integrity
        action_requested.emit("PulseAutomaton", pawn.global_position)
        if model.integrity < integrity_before and encounter.accepted_hit(model.route == null):
            flash_notice("Charge interrupted")
            notice_time = 0.70
    elif model.route == null and model.own_health > 0 and encounter.cooldown <= 0.0:
        flash_notice("Pulse missed · face the automaton and move closer")
        notice_time = 0.75

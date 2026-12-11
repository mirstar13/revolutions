extends Node3D
## Static collisions, encounter timing, prompts and native command dispatch.

const Pawn = preload("res://yard_pawn.gd")
const ClinicBlock = preload("res://clinic_block.gd")
const CompanionActor = preload("res://companion_actor.gd")
const IndustrialYard = preload("res://industrial_yard.gd")
const YardTerminal = preload("res://yard_terminal.gd")
const CartridgeModel := preload("res://assets/industrial/models/relay_cartridge.glb")
const PulseCycle = preload("res://pulse_cycle.gd")
const LocalInventory = preload("res://local_inventory.gd")

signal action_requested(action: String, at: Vector3)
signal courtyard_conversation(resident: int, at: Vector3, peer: Vector3)

var pawn: Pawn
var model: Dictionary
var district_model: Dictionary
var block: ClinicBlock
var companion: CompanionActor
var inventory: LocalInventory
var targets: Dictionary
var gate: StaticBody3D
var automaton: MeshInstance3D
var automaton_eye: MeshInstance3D
var industrial := IndustrialYard.new()
var pulse_flash := 0.0
var vanes: Array[MeshInstance3D] = []
var hazard_ring: MeshInstance3D
var discharge_ring: MeshInstance3D
var relay: MeshInstance3D
var hud: Label
var base_hud_text := ""
var prompt: Label
var reticle: Label
var note: Label
var pulse_cycle: PulseCycle
var console_focused := false
var focused_action := ""
var terminals: Dictionary = {}
var rack: StaticBody3D
var rack_cartridge: Node3D
var rack_label: Label3D
var held_cartridge: Node3D
var installed_cartridge: Node3D
var sound := AudioStreamPlayer3D.new()
const CHARGE := preload("res://assets/charge.wav")
const DISCHARGE := preload("res://assets/discharge.wav")
var pulse_cooldown := 0.0
var paused := false
var pending_action := ""
var notice_text := ""
var notice_time := 0.0
var notice_is_dialogue := false

func _position(key: String) -> Vector3:
    var point: Dictionary = model.layout[key]
    return Vector3(point.x * 0.01, 0.0, point.z * 0.01)

func _ready() -> void:
    targets = {
        "ConsoleShutdown": _position("console"),
        "OpenGate": _position("gate") + Vector3(0, 0, 0.48),
        "RestoreRelay": _position("relay"),
        "UseAid": _position("aid"),
        "PulseAutomaton": _position("automaton"),
    }
    add_child(industrial)
    var floor_mesh := _box(self, Vector3(0, -0.25, 0.25), Vector3(20.8, 0.5, 16.3), "#3a4143", true)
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
    sound.position = targets.PulseAutomaton + Vector3.UP
    sound.unit_size = 3.0
    sound.max_distance = 15.0
    add_child(sound)
    _station("FIRST AID", targets.UseAid, "#689b78")
    relay = _station("", targets.RestoreRelay, "#a9644e")
    _add_terminal("RestoreRelay", industrial.relay_status.position, targets.RestoreRelay + Vector3(0, 1.54, 2.48))
    rack = StaticBody3D.new()
    add_child(rack)
    _box(rack, Vector3(0, 0.38, 0), Vector3(1.0, 0.76, 0.72), "#536966", true)
    _box(rack, Vector3(0, 0.77, 0), Vector3(1.10, 0.1, 0.78), "#768480")
    rack_cartridge = _cartridge(rack, Vector3(0, 0.93, 0))
    rack_label = _sign("RELAY CARTRIDGE", Vector3.ZERO)
    rack_label.reparent(rack, false)
    rack_label.position.y = 1.39
    installed_cartridge = _cartridge(self, targets.RestoreRelay + Vector3(0.12, 1.18, 0.0))
    _sign("SERVICE GATE", gate_pos + Vector3(0, 3.43, 0.49))

    automaton = _box(self, _position("automaton") + Vector3(0, 0.95, 0), Vector3(0.82, 0.78, 0.64), "#a78360")
    _box(automaton, Vector3(0, 0.45, 0), Vector3(0.48, 0.23, 0.46), "#495659")
    _box(automaton, Vector3(0, 0.17, 0.34), Vector3(0.69, 0.27, 0.12), "#343f44")
    automaton_eye = _box(automaton, Vector3(0, 0.17, 0.412), Vector3(0.44, 0.095, 0.036), "#ffba76")
    automaton_eye.material_override.emission_enabled = true
    for side in [-1, 1]:
        _box(automaton, Vector3(side * 0.28, -0.41, 0), Vector3(0.17, 0.44, 0.26), "#596565")
    for side in [-1, 1]:
        var vane := _box(automaton, Vector3(side * 0.53, 0.22, 0), Vector3(0.52, 0.11, 0.48), "#9aac9e")
        vanes.append(vane)
    _box(automaton, Vector3(0, -0.61, 0), Vector3(1.05, 0.21, 0.95), "#494e4a")
    pulse_cycle = PulseCycle.new(model.hazard_cm * 0.01)
    hazard_ring = _pulse_ring(0.94, Color(1.0, 0.65, 0.31, 0.83))
    hazard_ring.scale = Vector3(pulse_cycle.reach, 0.10, pulse_cycle.reach)
    discharge_ring = _pulse_ring(0.90, Color(1.0, 0.43, 0.20, 0.93))

    # Low trim marks the two side lanes without blocking either route.
    for x in [-6.9, 6.9]:
        _box(self, Vector3(x, 0.015, 5.75), Vector3(0.16, 0.03, 3.4), "#699488")
    for z in [3.7, 4.5, 5.3, 6.1]:
        for x in [-1.08, 1.08]:
            _box(self, Vector3(x, 0.007, z), Vector3(0.10, 0.014, 0.40), "#b0a078")
    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-58, -35, 0)
    light.light_energy = 0.94
    light.light_color = Color("#d5e0dc")
    add_child(light)
    var atmosphere := WorldEnvironment.new()
    atmosphere.environment = Environment.new()
    atmosphere.environment.background_mode = Environment.BG_COLOR
    atmosphere.environment.background_color = Color("#566765")
    atmosphere.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    atmosphere.environment.ambient_light_color = Color("#b2c3bd")
    atmosphere.environment.ambient_light_energy = 0.53
    add_child(atmosphere)

    pawn = Pawn.new()
    pawn.position = _position("entrance")
    add_child(pawn)
    held_cartridge = _cartridge(pawn.head, Vector3(0.37, -0.33, -0.54), 0.5)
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

func _cartridge(parent: Node3D, at: Vector3, display_scale: float = 1.0) -> Node3D:
    var model := CartridgeModel.instantiate() as Node3D
    model.position = at
    model.scale = Vector3.ONE * display_scale
    parent.add_child(model)
    return model

func _add_terminal(action: String, screen_at: Vector3, camera_at: Vector3) -> void:
    var terminal := YardTerminal.new()
    terminal.position = camera_at
    terminal.screen = _sign("", screen_at)
    terminal.screen.font_size = 27
    terminal.screen.modulate = Color("#a3f4cb")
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

func _pulse_ring(inner_radius: float, color: Color) -> MeshInstance3D:
    var ring := MeshInstance3D.new()
    var mesh := TorusMesh.new()
    mesh.inner_radius = inner_radius
    mesh.outer_radius = 1.0
    mesh.rings = 32
    mesh.ring_segments = 6
    ring.mesh = mesh
    ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    ring.position = targets.PulseAutomaton + Vector3.UP * 0.028
    var material := StandardMaterial3D.new()
    material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.albedo_color = color
    ring.material_override = material
    add_child(ring)
    ring.hide()
    return ring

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
    note.text = "WASD Move  ·  Mouse Look  ·  V View  ·  E Use  ·  Click Pulse  ·  Tab Journal"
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
    rack_cartridge.visible = cartridge == "AtRack"
    rack_label.text = "CARTRIDGE RACK"
    if cartridge == "AtRack":
        rack_label.text = "RELAY CARTRIDGE"
    elif cartridge == "Installed":
        rack_label.text += "\nINSTALLED"
    elif cartridge != null:
        rack_label.text += "\nCHECKED OUT"
    held_cartridge.visible = cartridge == "Carried"
    installed_cartridge.visible = cartridge == "Installed"
    pawn.carrying_cartridge = cartridge == "Carried"
    automaton.visible = not offline
    gate.visible = not model.gate_open
    for node in gate.get_children():
        if node is CollisionShape3D:
            node.set_deferred("disabled", model.gate_open)
    relay.material_override.albedo_color = Color("#80c6a4") if model.relay_restored else Color("#a9644e")
    industrial.set_service(model.relay_restored)
    if offline:
        hazard_ring.hide()
        discharge_ring.hide()
        sound.stop()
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
    if block != null:
        block.set_street_paused(value)
    pawn.movement_enabled = not paused and not console_focused and model.own_health > 0
    if companion != null:
        companion.paused = paused
    prompt.visible = not paused
    if paused:
        pending_action = ""

func _exit_tree() -> void:
    sound.stop()
    sound.stream = null

func reset_position() -> void:
    close_console()
    pawn.reset_at(_position("entrance"))
    if companion != null:
        companion.reset_at_checkpoint()
    pulse_cycle = PulseCycle.new(model.hazard_cm * 0.01)
    hazard_ring.hide()
    discharge_ring.hide()
    sound.stop()
    pulse_cooldown = 0.0
    pulse_flash = 0.0
    pending_action = ""

func close_console() -> void:
    if console_focused:
        var terminal := _terminal_for(focused_action)
        pawn.set_third_person(pawn.third_person)
        reticle.show()
        note.show()
        _position_prompt(false)
        if terminal != null:
            terminal.refresh()
    console_focused = false
    pending_action = ""
    focused_action = ""
    if not terminals.is_empty():
        _update_terminals()
    pawn.movement_enabled = not paused and model.own_health > 0

func _terminal_for(action: String) -> YardTerminal:
    if action == "RestoreRelay" and not rack.visible:
        return null
    if terminals.has(action):
        return terminals[action]
    if block != null and block.quarter != null:
        return block.quarter.terminals.get(action) as YardTerminal
    return null

func _near(target: Vector3, radius: float) -> bool:
    var p := pawn.global_position
    return Vector2(p.x, p.z).distance_to(Vector2(target.x, target.z)) <= radius

func _visible_target(target: Vector3) -> bool:
    var query := PhysicsRayQueryParameters3D.create(pawn.head.global_position, target + Vector3.UP * 1.05, 1, [pawn.get_rid()])
    return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _can_pulse() -> bool:
    var target: Vector3 = targets.PulseAutomaton
    var flat_direction := Vector3(target.x - pawn.position.x, 0, target.z - pawn.position.z)
    return model.route == null and pulse_cooldown <= 0.0 and _near(target, model.pulse_cm * 0.01) and (
        flat_direction.length_squared() < 0.04 or -pawn.basis.z.dot(flat_direction.normalized()) > 0.60
    ) and _visible_target(target)

func update_companion(view: Dictionary) -> void:
    if companion != null and (view.is_empty() or companion.model.layout != view.layout):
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
        companion.paused = paused
        add_child(companion)
    else:
        companion.update_model(view)
    pawn.carrying_parcel = district_model.get("carrying", 0) > 0

func _near_companion() -> bool:
    return companion != null and companion.model.available_to_actor and _near(companion.position, companion.model.use_cm * 0.01) and _visible_target(companion.position)

func update_inventory(view: Dictionary) -> void:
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

func companion_at_intake() -> bool:
    if companion == null or not companion.model.carrying or not companion.model.available_to_actor:
        return false
    var limit: float = companion.model.intake_cm * 0.01
    var intake: Vector3 = block.intake
    return companion.position.distance_to(intake) <= limit and _near(companion.position, limit) and _visible_target(companion.position)

func _interaction() -> String:
    if model.own_health == 0:
        return "ReturnToEntrance"
    if inventory != null and not inventory.interaction(self).is_empty():
        return "Inventory"
    if block != null:
        if block.plaza != null and block.plaza.action(self) != null:
            return "Civic"
        var district_contact := block.contact(self)
        if not district_contact.is_empty():
            return district_contact
    if _near_companion() and companion.mode() == "AtPost":
        return "Invite"
    if rack.visible and model.gate_open and _near(rack.position, model.use_cm * 0.01) and _visible_target(rack.position):
        if model.get("cartridge") == "AtRack":
            return "TakeCartridge"
        if model.get("cartridge") == "Carried":
            return "ReturnCartridge"
    for action in ["ConsoleShutdown", "UseAid", "OpenGate", "RestoreRelay"]:
        if action == "ConsoleShutdown" and model.route != null:
            continue
        if action == "UseAid" and model.own_health == model.max_health:
            continue
        if action == "OpenGate" and model.gate_open:
            continue
        if action == "RestoreRelay" and (not model.gate_open or model.relay_restored):
            continue
        var range_target := _position("gate") if action == "OpenGate" else Vector3(targets[action])
        if _near(range_target, model.use_cm * 0.01) and _visible_target(targets[action]):
            return action
    return ""

func flash_notice(message: String, dialogue := false) -> void:
    notice_text = message
    notice_time = 5.0 if dialogue else 3.0
    notice_is_dialogue = dialogue

func _physics_process(delta: float) -> void:
    if paused:
        return
    var status_text := base_hud_text
    if block != null and block.quay != null and block.quay.freight != null:
        var basin = block.quay.freight
        basin.recover_fall(self)
        if basin.contains(pawn.position):
            status_text = "FREIGHT BASIN\nCondition %d / %d\n%s" % [model.own_health, model.max_health, basin.status()]
    if block != null and block.quarter != null and block.quarter.contains(pawn.position):
        status_text = "WORKERS' QUARTER\nCondition %d / %d\n%s" % [model.own_health, model.max_health, block.quarter.status()]
    if hud.text != status_text:
        hud.text = status_text
    var action := _interaction()
    var can_pulse: bool = _can_pulse() and model.own_health > 0
    var hint: String = {
        "ReturnToEntrance": "E  Return to entrance",
        "SetFreightReleaseA": "E  Set walkway release A",
        "SetFreightReleaseB": "E  Set walkway release B",
        "OpenFreight": "E  Reopen freight access",
        "TakeSpare": "E  Collect spare cartridge",
        "ReturnSpare": "E  Return spare cartridge",
        "InstallSpare": "E  Install the spare",
        "SetSignalA": "E  Prepare standby signal A",
        "SetSignalB": "E  Prepare standby signal B",
        "StartStandby": "E  Start standby service",
        "Invite": "E  Invite Neri to come along",
        "DeliverTogether": "E  Deliver the parcel together",
        "ClaimShift": "E  Take paid shift",
        "PackBatch": "E  Pack clinic supplies",
        "CompleteShift": "E  Turn in batch and collect pay",
        "ReadQuarterNotice": "E  Read your assembly notice",
        "WorkshopLamps": "E  Inspect workshop lamps proposal",
        "MeetingShelves": "E  Inspect meeting shelves proposal",
        "LendingOffice": "E  Open lending office",
        "LendingDeputy": "E  Open delegation terminal",
        "AskClinic": "E  Ask about the shortage",
        "TakeParcel": "E  Collect clinic supplies",
        "DeliverParcel": "E  Hand supplies to the clinic",
        "ConsoleShutdown": "E  Inspect side console",
        "OpenGate": "E  Open gate" if model.route != null else "Gate locked · stop the automaton",
        "TakeCartridge": "E  Collect relay cartridge",
        "ReturnCartridge": "E  Return relay cartridge",
        "RestoreRelay": "E  Inspect relay controls" if rack.visible else "E  Restore relay",
        "UseAid": "E  Use first aid",
    }.get(action, "Click  Pulse automaton" if can_pulse else "")
    if action == "Inventory":
        hint = inventory.interaction(self).get("hint", "")
    if action.is_empty() and not console_focused and model.route == null and _near(targets.PulseAutomaton, pulse_cycle.reach + 1.5):
        match pulse_cycle.phase:
            PulseCycle.Phase.WARNING:
                hint = "Charging · jump over the wave or step outside the ring"
                if can_pulse:
                    hint += "\nClick  Interrupt charge"
            PulseCycle.Phase.RECOVERY:
                if can_pulse:
                    hint = "Cooling · Click  Pulse automaton"
    var can_cancel: bool = model.own_health > 0 and block != null and block.workshop != null and block.workshop.can_cancel(self)
    if can_cancel:
        hint = hint + "  ·  G  Cancel shift" if not hint.is_empty() else "G  Cancel shift"
    var near_partner: bool = model.own_health > 0 and _near_companion()
    var neighbor = block.courtyard_contact(self) if model.own_health > 0 and block != null and not console_focused else null
    var party_controls: bool = near_partner and companion.mode() != "AtPost"
    var can_handoff: bool = party_controls and (companion.model.carrying or district_model.carrying > 0)
    if party_controls:
        var inputs := "C  Follow" if companion.mode() == "Waiting" else "C  Wait"
        inputs += "  ·  H  Take parcel" if companion.model.carrying else ("  ·  H  Hand over parcel" if can_handoff else "")
        if not companion.model.carrying:
            inputs += "  ·  R  Part ways"
        hint = inputs if hint.is_empty() else hint + "\n" + inputs
    if near_partner and neighbor == null:
        hint += "  ·  F  Talk to Neri"
    var at_plaza: bool = model.own_health > 0 and block != null and block.plaza != null
    if at_plaza:
        var civic_prompt: String = block.plaza.hint(self)
        if not civic_prompt.is_empty():
            hint = civic_prompt
    if model.own_health > 0 and block != null and block.quay != null and hint.is_empty():
        hint = block.quay.hint(self)
    if neighbor != null:
        if not hint.is_empty():
            hint += "\n"
        hint += "F  Talk to " + neighbor.resident_name
    notice_time = maxf(0.0, notice_time - delta)
    prompt.text = notice_text if notice_time > 0.0 else hint
    if not console_focused:
        var show_dialogue := notice_time > 0.0 and notice_is_dialogue
        if show_dialogue != (prompt.anchor_top == 1.0):
            _position_prompt(show_dialogue, -94.0)
    var terminal := _terminal_for(action)
    if console_focused and (action != focused_action or terminal == null):
        close_console()
    if console_focused:
        if pending_action == "terminal_page":
            terminal.navigate()
        prompt.text = terminal.hint()
        if pending_action == "confirm" and terminal.can_confirm():
            var confirmed := focused_action
            close_console()
            action_requested.emit(confirmed, pawn.global_position)
    elif pending_action == "interact" and terminal != null:
        focused_action = action
        console_focused = true
        pawn.velocity = Vector3.ZERO
        pawn.movement_enabled = false
        pawn.body_mesh.hide()
        reticle.hide()
        note.hide()
        terminal.focus()
        _position_prompt(true)
        prompt.text = terminal.hint()
        _update_terminals()
    elif pending_action == "talk":
        if neighbor != null:
            courtyard_conversation.emit(int(neighbor.get_meta("person_id")), pawn.global_position, neighbor.global_position)
        elif near_partner:
            action_requested.emit("TalkToCompanion", pawn.global_position)
    elif pending_action == "interact" and action != "":
        action_requested.emit(action, pawn.global_position)
    elif pending_action == "cancel_work" and can_cancel:
        action_requested.emit("CancelShift", pawn.global_position)
    elif pending_action == "return_stewardship" and at_plaza and block.plaza.model.can_return and block.plaza.at_terminal(self):
        action_requested.emit("ReturnStewardship", pawn.global_position)
    elif pending_action == "companion_order" and party_controls:
        action_requested.emit("Follow" if companion.mode() == "Waiting" else "Wait", pawn.global_position)
    elif pending_action == "companion_handoff" and can_handoff:
        action_requested.emit("TakeParcelBack" if companion.model.carrying else "HandParcel", pawn.global_position)
    elif pending_action == "companion_dismiss" and party_controls and not companion.model.carrying:
        action_requested.emit("Dismiss", pawn.global_position)
    elif pending_action == "pulse" and can_pulse:
        pulse_cooldown = 0.65
        var integrity_before: int = model.integrity
        action_requested.emit("PulseAutomaton", pawn.global_position)
        if model.integrity < integrity_before:
            pulse_flash = 0.20
            if model.route == null and pulse_cycle.interrupt():
                sound.stop()
                flash_notice("Charge interrupted")
                notice_time = 0.70
    elif pending_action == "pulse" and model.route == null and model.own_health > 0 and pulse_cooldown <= 0.0:
        flash_notice("Pulse missed · face the automaton and move closer")
        notice_time = 0.75
    pending_action = ""
    pulse_cooldown = maxf(0.0, pulse_cooldown - delta)
    _step_encounter(delta)

func _step_encounter(delta: float) -> void:
    if model.route != null or model.own_health == 0:
        hazard_ring.hide()
        discharge_ring.hide()
        return
    var before := pulse_cycle.phase
    var center: Vector3 = targets.PulseAutomaton
    var offset := pawn.position - center
    var distance := Vector2(roundf(offset.x * 100.0), roundf(offset.z * 100.0)).length() * 0.01
    var took_hit := pulse_cycle.advance(delta, distance, pawn.is_on_floor())
    var phase := pulse_cycle.phase
    var progress := pulse_cycle.progress()
    if phase != before:
        if phase == PulseCycle.Phase.WARNING:
            _play_encounter_sound(CHARGE)
        elif phase == PulseCycle.Phase.DISCHARGE:
            _play_encounter_sound(DISCHARGE)
    hazard_ring.visible = phase == PulseCycle.Phase.WARNING
    discharge_ring.visible = phase == PulseCycle.Phase.DISCHARGE
    if discharge_ring.visible:
        var radius := maxf(progress * pulse_cycle.reach, 0.03)
        discharge_ring.scale = Vector3(radius, 0.12, radius)
    var charge := progress if hazard_ring.visible else 0.0
    var cooling := phase in [PulseCycle.Phase.RECOVERY, PulseCycle.Phase.INTERRUPTED]
    automaton.rotation.y += delta * (0.25 if cooling else 0.65 + charge * 4.0)
    for index in vanes.size():
        vanes[index].rotation.z = (-1.0 if index == 0 else 1.0) * (0.15 + charge)
    var eye_color := Color("#ffc087").lerp(Color("#ff684b"), charge)
    if cooling:
        eye_color = Color("#6d99a0")
    if pulse_flash > 0.0:
        eye_color = Color("#e6feff")
        pulse_flash = maxf(0.0, pulse_flash - delta)
    automaton_eye.material_override.albedo_color = eye_color
    automaton_eye.material_override.emission = eye_color * 0.8
    automaton.scale.y = 1.0 + charge * 0.32 - (0.23 * (1.0 - progress) if cooling else 0.0)
    if took_hit:
        action_requested.emit("HazardContact", pawn.global_position)

func _play_encounter_sound(stream: AudioStream) -> void:
    if AudioServer.get_driver_name() != "Dummy":
        sound.stream = stream
        sound.play()

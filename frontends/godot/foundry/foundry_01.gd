extends Node3D
## Standalone action sandbox. All developer operations are scoped to this scene.

const Facility = preload("res://foundry/facility.gd")
const Pawn = preload("res://yard_pawn.gd")
const DeveloperPanel = preload("res://foundry/developer_panel.gd")
const Interactions = preload("res://foundry/physical_interactions.gd")
const Prop = preload("res://foundry/physical_prop.gd")
const Door = preload("res://foundry/physical_door.gd")
const ASSETS := {
    "supply_crate": preload("res://assets/industrial/models/supply_crate.glb"),
    "repair_tool_case": preload("res://assets/industrial/models/repair_tool_case.glb"),
    "courtyard_bench": preload("res://assets/industrial/models/courtyard_bench.glb"),
    "office_door": preload("res://assets/foundry/office_door.glb"),
}
const LoadFixture = preload("res://foundry/load_fixture.gd")
var fixtures: Dictionary[StringName, LoadFixture]

const CATALOG := preload("res://foundry/props.json")
const SPAWN_TYPES := [&"crate", &"case", &"bench"]

const Crew := preload("res://foundry/incident_crew.gd")
var crew: Crew
var arena: Node3D
var facility: Facility
var interactions: Interactions
var pawn: Pawn
var bridge: Object
var state: Dictionary
var status := Label.new()
var prompt := Label.new()
var controls := Label.new()
var reticle := Label.new()
var panel := DeveloperPanel.new()
var terminal_open := false
var movement_ticks := 0
var step_in_progress := false
var condition := 0
var station_practice := false
var sprint_meters := 0.0
var fall_speed := 0.0
var sensitivity_index := 0
var distance_index := 0
var bright := true
var canvas_vest := true
var utility_belt := true
var guide_visible := true
var spawn_type := 0
var last_target: CollisionObject3D
var pending := &""
var notice := ""
var notice_left := 0.0

func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    if not ClassDB.class_exists(&"FoundryBridge"):
        push_error("FoundryBridge unavailable. Build and prepare the native extension.")
        return
    bridge = ClassDB.instantiate(&"FoundryBridge")
    RenderingServer.directional_shadow_atlas_set_size(1024, true)
    _interface()
    reset_scenario()

func _interface() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    var overlay := Control.new()
    layer.add_child(overlay)
    overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
    status.position = Vector2(18, 14)
    status.add_theme_font_size_override("font_size", 22)
    overlay.add_child(status)
    for label in [status, prompt, controls, reticle]:
        label.add_theme_color_override("font_outline_color", Color("#161c18"))
        label.add_theme_constant_override("outline_size", 5)
        label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    for label in [reticle, prompt]:
        overlay.add_child(label)
        label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
        label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        label.offset_left = -300
        label.offset_right = 300
    reticle.text = "+"
    reticle.offset_top = -11
    prompt.offset_top = 30
    overlay.add_child(controls)
    controls.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
    controls.offset_left = 18
    controls.offset_top = -57
    controls.text = "WASD  Move    Shift  Sprint    Space  Jump    Ctrl  Crouch    V  View    E  Use\nClick  Grip or release    Q/R  Rotate    Wheel  Reach    F1  Developer"
    overlay.add_child(panel)
    panel.anchor_left = 1.0
    panel.anchor_right = 1.0
    panel.anchor_bottom = 1.0
    panel.offset_left = -358
    panel.offset_right = -12
    panel.offset_top = 12
    panel.offset_bottom = -12
    panel.pause_button = panel.button("Pause physics", toggle_pause)
    panel.step_button = panel.button("Step one physics tick", step_once)
    panel.button("Reset scenario", reset_scenario)
    panel.choice("Spawn type", ["Shipping crate", "Tool case", "Maintenance bench"], _select_spawn)
    panel.button("Spawn in front of Ren", _spawn_prop)
    panel.choice("Movement test preset", ["Follow character", "Restricted clearance test"], set_condition)
    panel.button("Advance one recovery day", _advance_recovery)
    panel.choice("Activity consequences", ["Record exertion and recovery", "Practice without recording"], _select_practice)
    var garment := panel.choice("Work jacket", ["Plain workwear", "Canvas overvest"], set_garment)
    garment.select(1)
    var accessory := panel.choice("Accessory", ["No utility belt", "Utility belt"], set_accessory)
    accessory.select(1)
    panel.button("Test physical fall and recovery", func(): pawn.begin_fall())
    panel.choice("Look sensitivity", ["Normal", "Fine", "Fast"], _set_look_sensitivity)
    panel.choice("Chase distance", ["Standard", "Close", "Wide"], _set_camera_distance)
    panel.button("Toggle work lights", toggle_lights)
    panel.button("Toggle control guide", _toggle_guide)
    panel.button("Checkpoint session", _checkpoint)
    panel.restore_button = panel.button("Restore session checkpoint", _restore)
    panel.button("Verify Rust replay", _replay)
    panel.hide()

func reset_scenario() -> void:
    if step_in_progress:
        return
    if not _receive(bridge.reset_session()):
        push_error("Could not start Foundry 01. " + panel.status.text)
        return
    get_tree().paused = false
    terminal_open = false
    last_target = null
    pending = &""
    notice_left = 0.0
    if is_instance_valid(arena):
        remove_child(arena)
        arena.queue_free()
    arena = Node3D.new()
    arena.process_mode = Node.PROCESS_MODE_PAUSABLE
    add_child(arena)
    facility = Facility.new()
    arena.add_child(facility)
    facility.build()
    facility.add_tagged_pads(state.inventory)
    crew = Crew.new()
    arena.add_child(crew)
    crew.build(state.encounters, facility)
    facility.batch_static_geometry()
    pawn = Pawn.new()
    pawn.full_body_first_person = true
    pawn.step_height = 0.30
    pawn.acceleration = 24.0
    pawn.deceleration = 34.0
    pawn.foot_contacts_enabled = true
    pawn.collision_layer = 2
    pawn.collision_mask = 5
    arena.add_child(pawn)
    _set_look_sensitivity(sensitivity_index)
    _set_camera_distance(distance_index)
    pawn.reset_at(Facility.SPAWN)
    pawn.body_mesh.set_workwear(canvas_vest, utility_belt)
    interactions = Interactions.new()
    arena.add_child(interactions)
    if not interactions.build(pawn, CATALOG.get_data(), ASSETS, Facility.LOCKER_SLOT):
        push_error("Invalid Foundry physical prop catalog")
        return
    crew.physical = interactions
    interactions.sync_tagged(state.inventory)
    fixtures.clear()
    for data: Dictionary in state.furniture:
        var fixture := LoadFixture.new()
        var spec: Dictionary = interactions.definitions[&"bench"].duplicate()
        spec.name = "Slat load test"
        spec.capabilities = ["fixture"]
        fixture.configure_fixture(StringName(data.id), spec, ASSETS.courtyard_bench)
        arena.add_child(fixture)
        fixture.position = Vector3(data.at.x * 0.01, fixture.bounds.y * 0.5, data.at.z * 0.01)
        fixtures[fixture.instance_id] = fixture
        fixture.overloaded.connect(_impact_fixture, CONNECT_DEFERRED)
        facility.label_at("SLAT LOAD TEST", fixture.position + Vector3.UP * 0.83, 0.005)
    _sync_furniture(false)
    pawn.foot_contact.connect(_step_sound)
    sprint_meters = 0.0
    fall_speed = 0.0
    movement_ticks = 0
    set_condition(condition)
    facility.lights_on(bright)
    panel.status.text = "Session reset"
    _input_mode()

func _receive(encoded: String) -> bool:
    var value: Variant = JSON.parse_string(encoded)
    if value is not Dictionary or not value.get("ok", false):
        panel.status.text = str(value.get("error", "Invalid Foundry response")) if value is Dictionary else "Invalid Foundry response"
        return false
    state = value.value
    if is_instance_valid(crew):
        crew.entries = state.encounters
    if is_instance_valid(pawn):
        set_condition(condition)
    return true

func _physics_process(delta: float) -> void:
    if is_instance_valid(pawn) and not get_tree().paused:
        movement_ticks += 1
        if pawn.position.y < -3.0:
            pawn.reset_at(Facility.SPAWN)
        if pawn.movement_enabled:
            _observe_activity(delta)
            if pawn.fall_time > 0:
                pending = &""
                last_target = null
                return
            last_target = interactions.target()
            if pending == &"use":
                _use_contact(last_target)
            elif pending == &"incident_alternate":
                _try_encounter("H")
            elif pending == &"grip":
                _grip(last_target)
        pending = &""

func _process(delta: float) -> void:
    if not is_instance_valid(pawn):
        return
    var view := "Third person" if pawn.third_person else "First person"
    status.text = "FOUNDRY 01  /  ACTION SANDBOX\n%s  ·  %s" % [view, _condition_label()]
    if terminal_open:
        prompt.text = "↑/↓  Page    Esc  Back"
    elif panel.visible:
        prompt.text = ""
        panel.pause_button.text = "Resume physics" if get_tree().paused else "Pause physics"
        panel.step_button.disabled = not get_tree().paused or step_in_progress
        panel.restore_button.disabled = not state.checkpoint
        var fps := Engine.get_frames_per_second()
        panel.metrics.text = "%d FPS  ·  %.1f ms per frame\n%d draw calls  ·  %d active bodies\nPhysics tick %d  ·  %d props" % [
            fps, 1000.0 / maxf(float(fps), 1.0),
            Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
            Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS), movement_ticks, interactions.props.size(),
        ]
        panel.selection.text = "%s  ·  actor %d\nSpeed %.2f m/s\n%d commands  ·  %d events" % [
            state.name, state.actor, pawn.get_real_velocity().length(), state.commands, state.events,
        ]
        panel.selection.text += "\nEnergy %d  ·  stress %d  ·  strain %d" % [100 - state.condition.fatigue, state.condition.stress, state.condition.strain]
        panel.selection.text += "\n%s  ·  %d bones" % ["Physical fall" if pawn.fall_time > 0 else str(pawn.body_mesh.motion), pawn.body_mesh.skeleton.get_bone_count()]
        for row: Dictionary in state.encounters:
            panel.selection.text += "\n%s · %s" % [row.helper_name, row.helper_duty]
        var selected := interactions.held if interactions.held != null else last_target as Prop
        if selected != null:
            panel.selection.text += "\n%s  ·  %.1f kg  ·  %d%%\n%s" % [selected.definition.name, selected.mass, selected.definition.condition, selected.instance_id]
    else:
        notice_left = maxf(0.0, notice_left - delta)
        prompt.text = notice if notice_left > 0 else _contact_hint()

func set_condition(value: int) -> void:
    condition = clampi(value, 0, 1)
    pawn.movement_factor = minf(0.64 if condition else 1.0, float(state.mobility) / 100.0)
    pawn.step_height = 0.0 if state.condition.impairment else 0.30
    pawn.condition_allows_sprint = not state.condition.impairment and state.condition.fatigue < 90
    pawn.condition_allows_jump = not state.condition.impairment

func _condition_label() -> String:
    var actual := "Winded" if state.winded else "Ready"
    if state.condition.impairment:
        actual = "Restricted  ·  visit first aid"
    elif state.condition.strain > 0:
        actual += "  ·  recovering"
    return actual + "  ·  Restricted test" if condition else actual

func _select_practice(index: int) -> void:
    station_practice = index == 1
    sprint_meters = 0.0
    fall_speed = 0.0

func _observe_activity(delta: float) -> void:
    if station_practice:
        return
    if not pawn.is_on_floor():
        fall_speed = maxf(fall_speed, -pawn.velocity.y)
        return
    if fall_speed >= 7.2:
        _report_activity("landing", roundi(fall_speed * 100.0))
    fall_speed = 0.0
    if pawn.crouched or not pawn.condition_allows_sprint or not Input.is_action_pressed(&"yard_run") or pawn.carried_load_kg > 4.0:
        return
    var travel := pawn.get_real_velocity()
    sprint_meters += minf(Vector2(travel.x, travel.z).length() * delta, 0.25)
    if sprint_meters >= 12.0:
        _report_activity("sprint", roundi(sprint_meters * 100.0))
        sprint_meters = 0.0

func _report_activity(kind: String, sample: int) -> void:
    if not _receive(bridge.report_activity(kind, sample, roundi(pawn.position.x * 100), roundi(pawn.position.z * 100))):
        _show_notice(panel.status.text)

func _advance_recovery() -> void:
    if _receive(bridge.advance_recovery_day()):
        panel.status.text = "Strategic day advanced"

func _activity_station() -> String:
    var aid: Dictionary = state.stations.condition.aid
    if interactions.near(Vector3(aid.x * 0.01, 0.75, aid.z * 0.01), state.stations.contact.radius_cm * 0.01):
        return "aid"
    for key: String in ["work", "rest"]:
        var station: Dictionary = state.stations[key]
        var at := Vector3(station.x * 0.01, 0.75, station.z * 0.01)
        if interactions.near(at, state.stations.contact.radius_cm * 0.01):
            return key
    return ""

func _use_activity(station: String) -> void:
    if station_practice:
        _show_notice("Practice complete  ·  condition retained")
        return
    if station == "aid":
        _report_activity("aid", 0)
        return
    if _receive(bridge.use_activity_station(station == "rest", roundi(pawn.position.x * 100), roundi(pawn.position.z * 100))):
        _show_notice("Rested" if station == "rest" else "Drill complete  ·  rest at courtyard bench")
    else:
        _show_notice(panel.status.text)

func _set_look_sensitivity(index: int) -> void:
    sensitivity_index = index
    pawn.sensitivity = [0.0026, 0.0015, 0.004][index]

func _set_camera_distance(index: int) -> void:
    distance_index = index
    pawn.chase_arm.spring_length = [3.2, 2.2, 4.2][index]

func set_garment(index: int) -> void:
    canvas_vest = index == 1
    pawn.body_mesh.set_workwear(canvas_vest, utility_belt)

func set_accessory(index: int) -> void:
    utility_belt = index == 1
    pawn.body_mesh.set_workwear(canvas_vest, utility_belt)

func toggle_lights() -> void:
    bright = not bright
    facility.lights_on(bright)

func _toggle_guide() -> void:
    guide_visible = not guide_visible
    controls.visible = guide_visible and not terminal_open

func _select_spawn(index: int) -> void:
    spawn_type = index

func _spawn_prop() -> void:
    panel.status.text = "Prop spawned" if interactions.spawn(SPAWN_TYPES[spawn_type], ASSETS) else "Spawn needs clear floor space and a free prop slot"

func _checkpoint() -> void:
    if _receive(bridge.checkpoint_session()):
        panel.status.text = "Session checkpoint saved"

func _restore() -> void:
    if _receive(bridge.restore_session()):
        _sync_furniture(false)
        sprint_meters = 0.0
        fall_speed = 0.0
        interactions.sync_tagged(state.inventory)
        panel.status.text = "Restored condition, custody and command journal"

func _replay() -> void:
    if _receive(bridge.verify_replay()):
        panel.status.text = "Replay matched  ·  " + str(state.digest).left(12)

func _step_sound(surface: StringName, strength: float) -> void:
    interactions.audio.play_contact(pawn.global_position, surface, strength, 0.83)

func _tagged_contact() -> Dictionary:
    var carried: Variant = state.inventory.carried
    if interactions.held != null and carried == null:
        return {}
    if carried != null and interactions.tagged.global_position.distance_to(pawn.position) > Interactions.REACH:
        return {}
    for contact: Dictionary in state.inventory.containers:
        var at := Vector3(contact.at.x * 0.01, 0.38, contact.at.z * 0.01)
        if (contact.can_store if carried != null else not contact.items.is_empty()) and interactions.near(at, contact.use_cm * 0.01):
            return contact
    return {}

func _contact_hint() -> String:
    if pawn.fall_time > 0:
        return "Regaining footing"
    var station := _tagged_contact()
    if not station.is_empty():
        return "E  Store tagged case" if state.inventory.carried != null else "E  Take tagged case"
    var storage := interactions.storage_hint()
    if not storage.is_empty():
        return storage
    var activity := _activity_station()
    if activity == "aid":
        return "E  Use first aid"
    if activity == "work":
        return "E  Complete step drill"
    if activity == "rest":
        return "E  Rest at bench"
    var incident := crew.contact(interactions, "E")
    if not incident.is_empty():
        return incident.hint
    if _at_terminal():
        return "E  Read control terminal"
    if last_target is LoadFixture:
        return "E  Replace seat slats" if last_target.broken else "E  Run bench load test"
    if last_target is Door:
        return "E  Swing office door"
    if interactions.held != null:
        if interactions.held == interactions.tagged:
            return "Return to the tagged case" if interactions.tagged.global_position.distance_to(pawn.position) > Interactions.REACH else "Carry to a marked storage pad"
        return "Click  Release  ·  Q/R  Rotate"
    if last_target is Prop and last_target != interactions.tagged:
        return "Click  Grip " + last_target.definition.name
    return ""

func _use_contact(object: CollisionObject3D) -> void:
    var station := _tagged_contact()
    if not station.is_empty():
        var carried: Variant = state.inventory.carried
        var item: int = carried.id if carried != null else station.items[0].id
        if _receive(bridge.transfer_tagged(carried != null, item, int(station.id), roundi(pawn.position.x * 100), roundi(pawn.position.z * 100))):
            interactions.sync_tagged(state.inventory)
        else:
            _show_notice(panel.status.text)
    elif interactions.use_storage():
        _show_notice("Item retrieved" if interactions.stored == null else "Item stored")
    elif not _activity_station().is_empty():
        _use_activity(_activity_station())
    elif _try_encounter("E"):
        pass
    elif _at_terminal():
        _open_terminal()
    elif object is LoadFixture:
        _change_fixture(object, "rebuild" if object.broken else "test")
    elif object is Door:
        object.use()

func _sync_furniture(scatter: bool) -> void:
    for data: Dictionary in state.furniture:
        var fixture := fixtures.get(StringName(data.id)) as LoadFixture
        if fixture != null:
            if not scatter:
                fixture.clear_fragments()
            fixture.set_broken(data.broken, scatter)

func _impact_fixture(fixture: LoadFixture, speed: int) -> void:
    if is_instance_valid(fixture) and fixtures.get(fixture.instance_id) == fixture and interactions.near(fixture.position + Vector3.UP * 0.48, 2.4):
        _change_fixture(fixture, "impact", speed)

func _change_fixture(fixture: LoadFixture, mode: String, speed := 0) -> void:
    if _receive(bridge.change_furniture(fixture.instance_id, mode, speed, roundi(pawn.position.x * 100), roundi(pawn.position.z * 100))):
        _sync_furniture(true)
        interactions.audio.play_contact(fixture.position, &"wood", 0.95)
        _show_notice("Seat slats failed" if fixture.broken else "Seat slats replaced")
    else:
        _show_notice(panel.status.text)

func _try_encounter(key: String) -> bool:
    var contact := crew.contact(interactions, key)
    if contact.is_empty():
        return false
    if key == "H" and contact.action not in ["Interrupt", "Abandon"]:
        return false
    if contact.action == "Talk":
        _show_notice(contact.briefing)
        notice_left = 4.0
        return true
    if not str(contact.action).is_empty():
        if _receive(bridge.use_encounter(contact.id, contact.action, roundi(pawn.position.x * 100), roundi(pawn.position.z * 100))):
            interactions.audio.play_contact(pawn.global_position, &"metal", 0.28, 1.08)
            _show_notice(contact.briefing if contact.action == "Begin" else contact.action + " · incident updated")
            notice_left = 4.0
        else:
            _show_notice(panel.status.text)
    return true

func _grip(object: CollisionObject3D) -> void:
    if interactions.held == interactions.tagged and interactions.tagged != null:
        _show_notice("Store the tagged case at a marked pad")
    elif not interactions.release() and not interactions.grab(object) and object is Prop:
        _show_notice("Use the marked pad" if object == interactions.tagged else "Prop cannot be gripped")

func _show_notice(text: String) -> void:
    notice = text
    notice_left = 1.3

func set_panel(open: bool) -> void:
    if terminal_open:
        _close_terminal()
    panel.visible = open
    _input_mode()

func _input_mode() -> void:
    pending = &""
    pawn.movement_enabled = not panel.visible and not terminal_open and not get_tree().paused
    reticle.visible = pawn.movement_enabled
    controls.visible = guide_visible and not terminal_open
    prompt.offset_top = 316 if terminal_open else 30
    if DisplayServer.get_name() != "headless":
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if pawn.movement_enabled else Input.MOUSE_MODE_VISIBLE

func toggle_pause() -> void:
    if not step_in_progress:
        get_tree().paused = not get_tree().paused
        _input_mode()

func step_once() -> void:
    if not get_tree().paused or step_in_progress:
        return
    step_in_progress = true
    await get_tree().physics_frame
    get_tree().paused = false
    await get_tree().physics_frame
    get_tree().paused = true
    step_in_progress = false
    _input_mode()

func _at_terminal() -> bool:
    return pawn.position.distance_to(Facility.TERMINAL_CONTACT) <= 1.2

func _open_terminal() -> void:
    facility.terminal.focus()
    pawn.body_mesh.hide()
    terminal_open = true
    _input_mode()

func _exit_tree() -> void:
    if is_instance_valid(bridge):
        RenderingServer.directional_shadow_atlas_set_size(
            int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 4096)),
            bool(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/16_bits", true)),
        )

func _close_terminal() -> void:
    pawn.set_third_person(pawn.third_person)
    facility.terminal.refresh()
    terminal_open = false
    _input_mode()

func _unhandled_input(event: InputEvent) -> void:
    if not is_instance_valid(pawn):
        return
    if event is InputEventMouseMotion and pawn.movement_enabled:
        pawn.look_motion(event.relative)
    if event is InputEventMouseButton and event.pressed and pawn.movement_enabled:
        match event.button_index:
            MOUSE_BUTTON_LEFT: pending = &"grip"
            MOUSE_BUTTON_WHEEL_UP: interactions.adjust_reach(0.13)
            MOUSE_BUTTON_WHEEL_DOWN: interactions.adjust_reach(-0.13)
    if event is not InputEventKey or not event.pressed or event.echo:
        return
    if event.physical_keycode == KEY_F1:
        set_panel(not panel.visible)
    elif event.physical_keycode == KEY_ESCAPE and panel.visible:
        set_panel(false)
    elif terminal_open:
        match event.physical_keycode:
            KEY_ESCAPE: _close_terminal()
            KEY_UP: facility.terminal.navigate(-1)
            KEY_DOWN: facility.terminal.navigate(1)
    elif not panel.visible and not get_tree().paused:
        match event.physical_keycode:
            KEY_V: pawn.set_third_person(not pawn.third_person)
            KEY_ESCAPE: set_panel(true)
            KEY_H: pending = &"incident_alternate"
            KEY_E: pending = &"use"
            KEY_Q: interactions.rotate_load(-1.0)
            KEY_R: interactions.rotate_load(1.0)

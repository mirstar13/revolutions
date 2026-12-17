extends SceneTree

const PulseCycle = preload("res://pulse_cycle.gd")

var failed := false

func check(condition: bool, message: String) -> void:
    if not condition:
        failed = true
        push_error(message)

func _initialize() -> void:
    call_deferred("_run")

func frames(count: int) -> void:
    for frame in range(count):
        await physics_frame

func walk(action: StringName, count: int) -> void:
    Input.action_press(action)
    await frames(count)
    Input.action_release(action)
    await frames(2)

func key(code: Key) -> void:
    var event := InputEventKey.new()
    event.physical_keycode = code
    event.pressed = true
    Input.parse_input_event(event)
    await frames(3)

func pulse() -> void:
    var event := InputEventMouseButton.new()
    event.button_index = MOUSE_BUTTON_LEFT
    event.pressed = true
    Input.parse_input_event(event)
    await frames(3)

func capture(label: String) -> void:
    var prefix := OS.get_environment("REVOLUTION_YARD_CAPTURE_PREFIX")
    if prefix.is_empty():
        return
    await RenderingServer.frame_post_draw
    check(root.get_texture().get_image().save_png(prefix + "-" + label + ".png") == OK, "Save rendered yard capture")

func collect_cartridge(scene: Node3D) -> void:
    await walk(&"yard_left", 56)
    await key(KEY_E)
    check(scene.state.yard.cartridge == "Carried" and scene.yard.relay_placement.items["cartridge"].get_parent() == scene.yard.pawn.head, "Pickup moves the cartridge from rack to pawn")
    await walk(&"yard_right", 56)

func wait_for_phase(cycle: PulseCycle, phase: int) -> void:
    for frame in range(360):
        if cycle.phase == phase:
            return
        await physics_frame
    check(false, "Pulse cycle did not reach phase %d" % phase)

func _run() -> void:
    var fixture := load("res://main.tscn") as PackedScene
    if fixture == null:
        quit(1)
        return
    var scene = fixture.instantiate()
    scene.district_enabled = false
    root.add_child(scene)
    await frames(8)
    if scene.yard == null:
        quit(1)
        return
    check(scene.yard.pawn.eyes.is_current(), "First person is the initial camera")
    var start := Vector3(scene.yard.pawn.position)
    await key(KEY_V)
    await capture("online")
    check(scene.yard.pawn.chase.is_current() and scene.yard.pawn.body_mesh.visible, "V switches to third person")
    check(scene.yard.pawn.body_mesh.animator.has_animation("Walk") and scene.yard.pawn.body_mesh.animator.has_animation("CarryIdle"), "The shared rig supplies locomotion and carry poses")
    await walk(&"yard_left", 90)
    await walk(&"yard_forward", 28)
    check(scene.yard.pawn.position.x < start.x - 6.0 and scene.yard.pawn.is_on_floor(), "Third-person movement uses grounded collision")
    await key(KEY_E)
    check(scene.yard.console_focused and scene.state.yard.route == null, "Focus leaves the interlock live")
    check(not scene.yard.reticle.visible and not scene.yard.pawn.body_mesh.visible, "Terminal focus clears its view")
    await key(KEY_DOWN)
    await key(KEY_ENTER)
    check(scene.yard.console_focused and scene.state.yard.route == null, "Confirming the read-only page changes nothing")
    await key(KEY_ESCAPE)
    check(scene.yard.pawn.movement_enabled and scene.yard.reticle.visible and scene.yard.pawn.body_mesh.visible and not scene.journal.visible, "Cancel returns control and restores the third-person view")
    await key(KEY_E)
    await key(KEY_ENTER)
    check(scene.state.yard.route == "Console" and scene.state.yard.integrity == 3, "Side console clears the encounter without pulses")
    check(scene.state.yard.own_health == 3, "Console route avoids hazard damage")

    await walk(&"yard_right", 90)
    await walk(&"yard_forward", 115)
    check(scene.yard.pawn.position.z > -2.0 and scene.yard.pawn.position.z < -1.5, "Closed gate physically blocks the pawn")
    await key(KEY_E)
    check(scene.state.yard.gate_open, "Nearby E opens authorized gate")
    await walk(&"yard_forward", 40)
    check(scene.yard.pawn.position.z < -4.6, "Pawn crosses the opened gate")
    check(scene.yard.industrial.relay_status.text == "RELAY OFFLINE", "The way into the relay bay shows the offline state")
    var unpowered_color: Color = scene.yard.industrial.relay_lights[0].light_color
    check(scene.yard.industrial.ambience.target_db == -80, "Offline relay coil stays quiet")
    await capture("bay-offline")
    await key(KEY_E)
    await key(KEY_ENTER)
    check(scene.yard.console_focused and not scene.state.yard.relay_restored, "Empty relay terminal shows instructions")
    await key(KEY_ESCAPE)
    var cartridge: Node3D = scene.yard.relay_placement.items["cartridge"]
    await collect_cartridge(scene)
    var carry_path := ProjectSettings.globalize_path("user://yard-cartridge-%d.db" % OS.get_process_id())
    var carried: Dictionary = JSON.parse_string(scene.bridge.save_campaign(carry_path))
    check(carried.ok and scene._receive(scene.bridge.load_campaign(carry_path)), "Cartridge can be saved and loaded in transit")
    check(scene.state.yard.cartridge == "Carried" and scene.yard.relay_placement.items["cartridge"].get_parent() == scene.yard.pawn.head, "Reload keeps the unique cartridge with the player")
    DirAccess.remove_absolute(carry_path)
    await key(KEY_E)
    check(not scene.state.yard.relay_restored and scene.yard.console_focused, "Relay waits for an explicit confirmation")
    await capture("relay-terminal")
    await key(KEY_ENTER)
    check(scene.state.yard.relay_restored and scene.yard.relay_placement.items["cartridge"] == cartridge and cartridge.get_parent() == scene.yard, "Physical console route installs the cartridge once")
    check(scene.yard.industrial.relay_status.text == "RELAY IN SERVICE" and scene.yard.industrial.relay_lights[0].light_color != unpowered_color, "The relay bay takes its presentation from saved service state")
    check(scene.yard.industrial.ambience.target_db == -20, "Restoration powers the relay coil")
    await capture("bay-operating")

    if not OS.get_environment("REVOLUTION_YARD_CAPTURE_PREFIX").is_empty():
        scene.yard.reset_position()
        await frames(3)
        await capture("restored")

    var export_path := OS.get_environment("REVOLUTION_YARD_SMOKE_SAVE")
    var remove_save := export_path.is_empty()
    if remove_save:
        export_path = ProjectSettings.globalize_path("user://yard-smoke-%d.db" % OS.get_process_id())
    var saved: Dictionary = JSON.parse_string(scene.bridge.save_campaign(export_path))
    check(saved.ok, "Godot saves encounter progress to SQLite")
    scene.queue_free()
    await process_frame

    scene = fixture.instantiate()
    scene.district_enabled = false
    root.add_child(scene)
    await frames(8)
    check(scene.yard.pawn.eyes.is_current(), "New session starts in first person")
    await pulse()
    check(scene.state.yard.integrity == 3 and scene.yard.notice_text.contains("missed"), "An out-of-range pulse leaves the encounter available")
    await walk(&"yard_forward", 39)
    check(scene.yard.pawn.position.z < 4.1, "First-person movement moves the grounded pawn")
    var cycle: PulseCycle = scene.yard.encounter.cycle
    await wait_for_phase(cycle, PulseCycle.Phase.WARNING)
    check(scene.yard.encounter.warning.visible, "Warning shows the full wave reach")
    await capture("charging")
    while cycle.phase == PulseCycle.Phase.WARNING and cycle.progress() < 0.80:
        await physics_frame
    Input.action_press(&"yard_jump")
    await frames(3)
    Input.action_release(&"yard_jump")
    await wait_for_phase(cycle, PulseCycle.Phase.DISCHARGE)
    check(scene.yard.encounter.wave.visible and not scene.yard.encounter.warning.visible, "Discharge displays the expanding wave")
    await wait_for_phase(cycle, PulseCycle.Phase.RECOVERY)
    check(scene.state.yard.own_health == 3, "Jumping over the wave avoids injury")

    await wait_for_phase(cycle, PulseCycle.Phase.WARNING)
    await wait_for_phase(cycle, PulseCycle.Phase.DISCHARGE)
    await wait_for_phase(cycle, PulseCycle.Phase.RECOVERY)
    check(scene.state.yard.own_health == 2, "A grounded crossing records exactly one injury in Rust")

    await wait_for_phase(cycle, PulseCycle.Phase.WARNING)
    await pulse()
    check(cycle.phase == PulseCycle.Phase.INTERRUPTED and not scene.yard.encounter.warning.visible, "An accepted pulse cancels the warning phase")
    check(scene.state.yard.integrity == 2 and scene.yard.encounter.flash > 0.0, "Interrupt still counts as a validated hit")
    await frames(41)
    check(scene.state.yard.own_health == 2, "An interrupted charge does not fire")
    for remaining in [1, 0]:
        await pulse()
        check(scene.state.yard.integrity == remaining, "Click sends one in-range pulse to Rust")
        await frames(41)
    check(scene.state.yard.route == "Pulse" and not scene.yard.encounter.source.visible, "Action route stops and hides the automaton")
    await walk(&"yard_forward", 85)
    await key(KEY_E)
    await walk(&"yard_forward", 40)
    await collect_cartridge(scene)
    await key(KEY_E)
    await key(KEY_ENTER)
    check(scene.state.yard.relay_restored, "Action route restores the same relay")
    var loaded: Dictionary = JSON.parse_string(scene.bridge.load_campaign(export_path))
    check(loaded.ok and loaded.value.yard.route == "Console" and loaded.value.yard.relay_restored, "Godot reloads the committed route")
    scene._receive(JSON.stringify(loaded))
    check(scene.yard.industrial.relay_status.text == "RELAY IN SERVICE", "Reload restores the relay sign")
    scene.queue_free()
    await process_frame
    if remove_save:
        DirAccess.remove_absolute(export_path)
    if failed:
        quit(1)
        return
    print("M1 passed: first/third person, collision, both encounter routes, injury, and SQLite")
    quit(0)

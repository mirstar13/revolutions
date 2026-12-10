extends SceneTree

var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func check(condition: bool, message: String) -> void:
    if not condition:
        failures += 1
        push_error(message)

func frames(count: int) -> void:
    for frame in range(count):
        await physics_frame

func use_station() -> void:
    var event := InputEventKey.new()
    event.physical_keycode = KEY_E
    event.pressed = true
    Input.parse_input_event(event)
    await frames(3)

func move_axis(pawn: CharacterBody3D, axis: int, target: float) -> void:
    var controls := [[&"yard_left", &"yard_right"], [&"yard_forward", &"yard_back"]]
    var direction := signf(target - pawn.position[axis])
    var action: StringName = controls[0 if axis == 0 else 1][0 if direction < 0 else 1]
    Input.action_press(action)
    for frame in range(850):
        if (target - pawn.position[axis]) * direction <= 0.095:
            break
        await physics_frame
    Input.action_release(action)
    await frames(3)
    check(absf(target - pawn.position[axis]) < 0.21, "Walked to %0.2f on axis %d (at %0.2f)" % [target, axis, pawn.position[axis]])

func go_to_quay(pawn: CharacterBody3D) -> void:
    await move_axis(pawn, 2, 10.1)
    await move_axis(pawn, 0, 5.25)
    await move_axis(pawn, 2, 47.5)
    await move_axis(pawn, 0, 22.9)

func jump_to(pawn: CharacterBody3D, x: float) -> void:
    check(pawn.is_on_floor(), "Jump starts on the gantry")
    Input.action_press(&"yard_jump")
    await move_axis(pawn, 0, x)
    Input.action_release(&"yard_jump")
    await frames(25)
    check(pawn.is_on_floor() and absf(pawn.position.x - x) < 0.21, "Landed on gantry at %.1f (at %s)" % [x, pawn.position])

func _run() -> void:
    var packed := load("res://main.tscn") as PackedScene
    if packed == null:
        quit(1)
        return
    var path := OS.get_environment("REVOLUTION_QUAY_SMOKE_SAVE")
    var remove_save := path.is_empty()
    if remove_save:
        path = ProjectSettings.globalize_path("user://quay-smoke-%d.db" % OS.get_process_id())
    var scene = packed.instantiate()
    root.add_child(scene)
    await frames(8)
    if scene.yard == null or scene.yard.block.quay == null:
        quit(1)
        return
    var pawn: CharacterBody3D = scene.yard.pawn
    check(scene.state.waterfront.mode == "Offline", "The quay begins with a broken pump")
    await go_to_quay(pawn)
    check(pawn.position.x > 20, "Walked through the civic plaza to East Quay")
    await move_axis(pawn, 2, 44.9)
    await use_station()
    check(scene.state.waterfront.carrying_spare, "Physical depot assigns the unique spare")
    var saved: Dictionary = JSON.parse_string(scene.bridge.save_campaign(path))
    check(saved.ok and scene._receive(scene.bridge.load_campaign(path)), "Reloads the spare in transit")
    check(scene.state.waterfront.carrying_spare, "Cartridge custody persists")
    await move_axis(pawn, 2, 47.5)
    await move_axis(pawn, 0, 37.3)
    await use_station()
    check(scene.state.waterfront.mode == "Full", "Installed the spare at the real pump")
    scene._receive(scene.bridge.advance_days(1))
    check(scene.state.waterfront.last_served == 3 and scene.yard.block.quay.market_sign.text.contains("3 / 3"), "Market receives and displays full service")
    var basin = scene.yard.block.quay.freight
    check(not basin.deck.visible, "The sealed freight basin has real gaps")
    await move_axis(pawn, 2, 47.1)
    await move_axis(pawn, 0, 46.15)
    check(scene.yard.hud.text.contains("marked gantry gaps"), "The HUD shows the local route at the basin")
    Input.action_press(&"yard_right")
    await frames(21)
    Input.action_release(&"yard_right")
    await frames(65)
    check(pawn.position.distance_to(basin.ENTRY) < 0.2, "A missed jump returns to the basin entrance")
    check(scene.state.waterfront.freight.route == null, "Falling leaves freight access sealed")
    await move_axis(pawn, 0, 46.16)
    await jump_to(pawn, 48.51)
    await move_axis(pawn, 0, 48.85)
    await jump_to(pawn, 51.4)
    await move_axis(pawn, 0, 51.75)
    await jump_to(pawn, 54.3)
    await move_axis(pawn, 0, 54.6)
    await jump_to(pawn, 56.75)
    await move_axis(pawn, 0, 58.2)
    await use_station()
    check(scene.state.waterfront.freight.route == "Gantry" and basin.deck.visible, "Gantry route records access and fills the gaps")
    check(scene.yard.block.quay.market_sign.text.contains("Freight access open"), "The market board shows the reopened link")
    saved = JSON.parse_string(scene.bridge.save_campaign(path))
    check(saved.ok and scene._receive(scene.bridge.load_campaign(path)), "Completed route can be reloaded and replayed")
    check(scene.state.waterfront.freight.route == "Gantry" and basin.deck.visible, "Route and deck survive reload")
    var old_quay := OS.get_environment("REVOLUTION_FREIGHT_LEGACY_SAVE")
    if not old_quay.is_empty():
        check(scene._receive(scene.bridge.load_campaign(old_quay)), "Pre-basin waterfront save still opens")
        check(scene.yard.block.quay != null and scene.yard.block.quay.freight == null, "Previous quay keeps its original boundary")
    var legacy := OS.get_environment("REVOLUTION_QUAY_LEGACY_SAVE")
    if not legacy.is_empty():
        check(scene._receive(scene.bridge.load_campaign(legacy)), "Earlier civic plaza save still opens")
        check(not scene.state.has("waterfront") and scene.yard.block.quay == null, "Earlier map restores the plaza boundary")
    scene.queue_free()
    await process_frame

    scene = packed.instantiate()
    root.add_child(scene)
    await frames(8)
    pawn = scene.yard.pawn
    await go_to_quay(pawn)
    await move_axis(pawn, 0, 24.4)
    await move_axis(pawn, 2, 52.15)
    await use_station()
    check(scene.state.waterfront.signal_a, "Sets the first standby signal")
    await move_axis(pawn, 0, 35.6)
    await use_station()
    check(scene.state.waterfront.signal_b, "Sets the second standby signal")
    await move_axis(pawn, 2, 47.5)
    await move_axis(pawn, 0, 37.3)
    await use_station()
    scene._receive(scene.bridge.advance_days(1))
    check(scene.state.waterfront.mode == "Standby" and scene.state.waterfront.last_served == 2, "Standby route produces visibly limited service")
    var welfare: int = scene.state.waterfront.welfare
    await move_axis(pawn, 0, 39.3)
    await move_axis(pawn, 2, 44.65)
    await use_station()
    check(scene.state.waterfront.freight.release_a, "Sets the west release")
    await move_axis(pawn, 2, 47.1)
    await move_axis(pawn, 0, 44.2)
    await move_axis(pawn, 2, 48.65)
    await use_station()
    check(scene.state.waterfront.freight.release_b and scene.yard.block.quay.freight.deck.visible, "Both releases lower the maintenance walkway")
    await move_axis(pawn, 2, 47.1)
    await move_axis(pawn, 0, 58.2)
    await use_station()
    check(scene.state.waterfront.freight.route == "Walkway", "Walked the lowered deck and reopened access")
    scene._receive(scene.bridge.advance_days(1))
    check(scene.state.waterfront.welfare == welfare + 1 and scene.state.waterfront.last_served == 2, "Freight access improves market welfare without creating water")
    scene.queue_free()
    await process_frame

    scene = packed.instantiate()
    root.add_child(scene)
    await frames(8)
    scene._receive(scene.bridge.advance_days(6))
    check(scene.state.waterfront.mode == "CrewStandby" and scene.state.waterfront.last_served == 2, "Crew starts standby independently")
    scene._receive(scene.bridge.advance_days(10))
    check(scene.state.waterfront.freight.route == "Crew" and scene.yard.block.quay.freight.deck.visible, "Crew opens the basin independently")
    scene.queue_free()
    await process_frame
    if remove_save:
        DirAccess.remove_absolute(path)
    if failures > 0:
        quit(1)
        return
    print("East Quay passed: pump and freight routes, fall recovery, crew, welfare, and SQLite")
    quit(0)

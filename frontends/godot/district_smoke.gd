extends SceneTree

var failures := 0

func _initialize() -> void:
    call_deferred("_start_v7")

func _start_v7() -> void:
    root.get_node("CampaignSession").historical_v7 = true
    _run()

func check(condition: bool, message: String) -> void:
    if not condition:
        failures += 1
        push_error(message)

func frames(count: int) -> void:
    for frame in range(count):
        await physics_frame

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

func move_axis(pawn: CharacterBody3D, axis: int, target: float) -> void:
    var controls := [[&"yard_left", &"yard_right"], [&"yard_forward", &"yard_back"]]
    var difference := target - pawn.position[axis]
    var direction := signf(difference)
    var action: StringName = controls[0 if axis == 0 else 1][0 if direction < 0 else 1]
    Input.action_press(action)
    for frame in range(600):
        if (target - pawn.position[axis]) * direction <= 0.095:
            break
        await physics_frame
    Input.action_release(action)
    await frames(3)
    check(absf(target - pawn.position[axis]) < 0.21, "Walked to %0.2f on axis %d (at %0.2f)" % [target, axis, pawn.position[axis]])

func player_route(scene: Node3D, route: String) -> void:
    var pawn: CharacterBody3D = scene.yard.pawn
    check(not scene.state.district.service_ready, "Clinic starts short of supplies")
    check(scene.yard.block.status_sign.text.begins_with("LIMITED"), "Street sign reflects the shortage")
    await move_axis(pawn, 2, 23.2)
    for text in [scene.yard.hud.text, scene.terminal.text]:
        check(text.contains("red cross") and not text.contains("Leave the yard"), "Clinic guidance still applies at intake")
    await key(KEY_E)
    check(scene.state.district.briefed, "Clinic intake briefs a character who walked out of the yard")
    await move_axis(pawn, 2, 5.2)
    if route == "Console":
        await move_axis(pawn, 0, -6.9)
        await move_axis(pawn, 2, 4.65)
        await key(KEY_E)
        await key(KEY_ENTER)
        await move_axis(pawn, 0, 0.0)
    else:
        await move_axis(pawn, 2, 3.8)
        for hit in range(3):
            await pulse()
            await frames(41)
    check(scene.state.yard.route == route, "Completed the %s encounter route" % route)
    await move_axis(pawn, 2, -1.5)
    await key(KEY_E)
    check(scene.state.yard.gate_open, "Used the gate station")
    await move_axis(pawn, 2, -4.5)
    await move_axis(pawn, 0, -4.5)
    await key(KEY_E)
    await move_axis(pawn, 0, 0.0)
    await key(KEY_E)
    await key(KEY_ENTER)
    check(scene.yard.block.crate_model.visible, "Relay exposes the actual workshop stock")
    await move_axis(pawn, 0, 3.8)
    await key(KEY_E)
    check(scene.state.district.carrying == 8 and not scene.yard.block.crate_model.visible, "Collection moves stock into the carried parcel")

    await move_axis(pawn, 0, 0.0)
    await move_axis(pawn, 2, 23.2)
    await key(KEY_E)
    check(scene.state.district.relief == "HandDelivery", "Parcel delivery is credited to the player")
    check(scene.state.district.clinic_stock == 8 and scene.state.district.carrying == 0, "Intake consumes the carried parcel into clinic stock")
    check(scene.yard.block.status_sign.text.begins_with("INTAKE OPEN"), "The street sign reflects resumed clinic operations")

func _run() -> void:
    var fixture := load("res://main.tscn") as PackedScene
    if fixture == null:
        quit(1)
        return
    var path := OS.get_environment("REVOLUTION_DISTRICT_SMOKE_SAVE")
    var remove_save := path.is_empty()
    if remove_save:
        path = ProjectSettings.globalize_path("user://district-smoke-%d.db" % OS.get_process_id())
    for route in ["Console", "Pulse"]:
        var scene = fixture.instantiate()
        root.add_child(scene)
        await frames(8)
        if scene.yard == null or scene.yard.block == null:
            quit(1)
            return
        await player_route(scene, route)
        if route == "Pulse":
            var save: Dictionary = JSON.parse_string(scene.bridge.save_campaign(path))
            check(save.ok, "Godot saves the delivered district to SQLite")
        scene.queue_free()
        root.get_node("CampaignSession").end_campaign()
        await process_frame
    var scene = fixture.instantiate()
    root.add_child(scene)
    await frames(8)
    Input.action_press(&"yard_run")
    await move_axis(scene.yard.pawn, 2, 22.0)
    Input.action_release(&"yard_run")
    var tired := int(scene.local_condition.fatigue)
    check(tired >= 12 and scene.yard.pawn.movement_factor < 1.0, "Velin movement submits bounded sprint work")
    var view_before: Dictionary = scene.local_condition.duplicate()
    await key(KEY_V)
    check(view_before == scene.local_condition, "Camera change preserves Velin condition")
    await frames(490)
    check(int(scene.local_condition.fatigue) < tired and scene.state.tick == 0, "Local rest recovers during the same strategic day")
    var block = scene.yard.block
    check(scene.state.people.size() == 102 and block.street_residents.size() == 16, "Persistent population and rendered street subset have separate counts")
    var starting_ids: Array = block.street_residents.keys()
    var walker = block.street_residents[starting_ids[0]]
    var before_walk: Vector3 = walker.position
    await frames(15)
    check(walker.position.distance_to(before_walk) > 0.02, "A represented resident walks its assigned path")
    scene._receive(scene.bridge.snapshot())
    check(is_same(block.street_residents[starting_ids[0]], walker), "Refreshing a snapshot preserves the represented identity")
    # Exercise the live scheduler without waiting four real-time minutes.
    for day in range(4):
        scene.district_elapsed = scene.DISTRICT_DAY_SECONDS
        await process_frame
        await process_frame
    check(scene.state.tick == 4 and scene.state.district.relief == "Courier", "Live district time delivered supplies without player actions")
    check(scene.yard.block.status_sign.text.begins_with("INTAKE OPEN"), "Courier relief changes the same clinic sign")
    check(block.street_residents.keys() != starting_ids and block.street_residents.size() <= 16, "Daily routines rotate the observed subset within its budget")
    var loaded = scene._receive(scene.bridge.load_campaign(path))
    check(loaded and scene.state.district.relief == "HandDelivery" and scene.state.yard.route == "Pulse", "Reload restores the hand-delivered campaign and its route")
    check(scene.state.people.size() == 102 and block.street_residents.size() == 16, "Expanded SQLite save restores the street population")
    var legacy := OS.get_environment("REVOLUTION_DISTRICT_LEGACY_SAVE")
    if not legacy.is_empty():
        check(scene._receive(scene.bridge.load_campaign(legacy)), "Godot opens the earlier clinic district campaign")
        check(scene.state.people.size() == 12 and block.street_residents.is_empty(), "Earlier campaign keeps its roster and removes stale actors")
        check(scene.state.district.relief == "HandDelivery", "Earlier campaign keeps its delivery outcome")
    scene.queue_free()
    await process_frame
    if remove_save:
        DirAccess.remove_absolute(path)
    if failures > 0:
        quit(1)
        return
    print("M2 passed: resident routines, street, both delivery routes, courier, clinic state, and SQLite")
    quit(0)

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

func move_axis(pawn: CharacterBody3D, axis: int, target: float) -> void:
    var controls := [[&"yard_left", &"yard_right"], [&"yard_forward", &"yard_back"]]
    var direction := signf(target - pawn.position[axis])
    var action: StringName = controls[0 if axis == 0 else 1][0 if direction < 0 else 1]
    Input.action_press(action)
    for frame in range(600):
        if (target - pawn.position[axis]) * direction <= 0.095:
            break
        await physics_frame
    Input.action_release(action)
    await frames(3)
    check(absf(target - pawn.position[axis]) < 0.21, "Reached the companion route checkpoint")

func _run() -> void:
    var fixture := load("res://main.tscn") as PackedScene
    if fixture == null:
        quit(1)
        return
    var path := OS.get_environment("REVOLUTION_COMPANION_SMOKE_SAVE")
    var remove_save := path.is_empty()
    if remove_save:
        path = ProjectSettings.globalize_path("user://companion-smoke-%d.db" % OS.get_process_id())
    var scene = fixture.instantiate()
    root.add_child(scene)
    await frames(8)
    if scene.yard == null or scene.yard.companion == null:
        quit(1)
        return
    var pawn: CharacterBody3D = scene.yard.pawn
    var neri: CharacterBody3D = scene.yard.companion
    var post: Vector3 = neri.position
    check(not scene.yard.block.street_residents.has(7), "The volunteer has exactly one physical representation")
    await move_axis(pawn, 2, 20.9)
    await move_axis(pawn, 0, -5.9)
    await key(KEY_F)
    check(scene.yard.notice_text.contains("limited service"), "Neri reads the public shortage sign")
    await key(KEY_E)
    check(scene.state.companion.order == "Following", "E invites the volunteer at her post")

    await move_axis(pawn, 0, -2.75)
    await move_axis(pawn, 2, 24.9)
    await frames(30)
    await key(KEY_X)
    check(scene.state.space == "clinic.intake" and neri.position.y > 39 and not neri.paused, "Neri crossed into reception")
    var entry := neri.position
    await move_axis(pawn, 2, 25.95)
    await frames(25)
    check(neri.position.distance_to(entry) > .5, "Neri physically follows indoors")
    check(JSON.parse_string(scene.bridge.save_campaign(path)).ok, "Save with Neri inside")
    # Leave a gap in the footstep trail so that a sliding door can close
    # between Mira and Neri. Both must still traverse it under collision.
    await move_axis(pawn, 0, 1.52)
    await move_axis(pawn, 2, 24.15)
    await move_axis(pawn, 0, 2.4)
    var door: Dictionary = scene.spaces.room.doors[0]
    await key(KEY_E)
    await frames(30)
    check(door.open and not door.moving, "Open the treatment room")
    neri.paused = true
    await move_axis(pawn, 2, 21.85)
    await key(KEY_E)
    await frames(30)
    check(not door.open and neri.position.z > door.at.z, "Separated by the shut door")
    neri.paused = false
    for frame in 100:
        if door.open and not door.moving and absf(neri.position.z-door.at.z)<.2: break
        await physics_frame
    check(absf(neri.position.z-door.at.z)<.2, "Neri walks through the opening")
    await key(KEY_E)
    check(door.open and not door.moving, "Cannot close a panel on the companion")
    await frames(30)
    check(door.open and neri.position.z < door.at.z, "Neri reopens the ordinary door and follows")
    check(scene._receive(scene.bridge.load_campaign(path), false, true), "Reload the party inside")
    check(neri.position.y > 39 and neri.position.distance_to(pawn.position) < 1.4, "No detached companion on reload")
    await key(KEY_X)
    check(scene.state.space == "clinic.street" and neri.position.y < 1, "The same follower returned")
    await move_axis(pawn, 2, 23.45)
    await move_axis(pawn, 0, 0.0)
    await key(KEY_E)
    check(scene.state.district.briefed, "Mira learns of the clinic shortage")
    await move_axis(pawn, 2, 16.4)
    await frames(35)
    check(neri.position.distance_to(post) > 4.0, "Follower physically moves with Mira")
    await key(KEY_C)
    check(scene.state.companion.order is Dictionary, "C records a persistent waiting point")
    var waiting := neri.position
    await move_axis(pawn, 2, 13.0)
    check(neri.position.distance_to(waiting) < 0.04, "Neri holds the waiting point")
    await move_axis(pawn, 2, 16.4)
    await key(KEY_C)
    check(scene.state.companion.order == "Following", "C resumes following when nearby")

    await move_axis(pawn, 2, 5.2)
    await move_axis(pawn, 0, -6.9)
    await move_axis(pawn, 2, 4.65)
    await key(KEY_E)
    await key(KEY_ENTER)
    check(scene.state.yard.route == "Console", "The party takes the quiet service yard route")
    await move_axis(pawn, 0, 0.0)
    await move_axis(pawn, 2, -1.5)
    await key(KEY_E)
    await move_axis(pawn, 2, -4.5)
    await move_axis(pawn, 0, -4.5)
    await key(KEY_E)
    await move_axis(pawn, 0, 0.0)
    await key(KEY_E)
    await key(KEY_ENTER)
    await move_axis(pawn, 0, 3.8)
    await key(KEY_E)
    check(scene.state.district.carrying == 8 and pawn.carrying_parcel, "Collecting the crate prevents sprinting")
    await frames(120)
    check(neri.position.z < -2.8, "Neri follows through the open service gate")
    await key(KEY_H)
    check(scene.state.companion.carrying and not pawn.carrying_parcel, "H delegates the parcel and frees Mira to sprint")
    check(scene.yard.companion.parcel.visible, "The carried parcel is visible on the companion")
    await key(KEY_F)
    check(scene.yard.notice_text.contains("got the parcel"), "Neri reports her current custody")
    var carried: Dictionary = JSON.parse_string(scene.bridge.save_campaign(path))
    check(carried.ok, "Companion and cargo save through SQLite")
    scene.queue_free()
    await process_frame

    scene = fixture.instantiate()
    root.add_child(scene)
    await frames(8)
    check(scene._receive(scene.bridge.load_campaign(path)), "SQLite restores the companion campaign")
    scene.yard.reset_position()
    pawn = scene.yard.pawn
    check(scene.state.companion.carrying and scene.state.companion.order == "Following", "Delegation and following survive reload")
    await move_axis(pawn, 2, 23.55)
    await frames(60)
    check(scene.yard.companion_at_intake(), "The companion is physically within intake range")
    await key(KEY_E)
    check(scene.state.district.relief == "HandDelivery" and scene.state.district.clinic_stock == 8 and not scene.state.companion.carrying, "Delivering together credits the clinic exactly once")
    await key(KEY_F)
    check(scene.yard.notice_text.contains("open") and scene.yard.notice_text.contains("together"), "Neri reports restored service and remembers the shared delivery")
    await key(KEY_R)
    check(scene.state.companion.order == "AtPost", "R parts ways after delivering the supplies")
    var complete: Dictionary = JSON.parse_string(scene.bridge.save_campaign(path))
    check(complete.ok, "The completed route can be replayed")
    check(scene._receive(scene.bridge.load_campaign(path)), "The completed companion campaign reloads")
    await move_axis(pawn, 2, 20.9)
    await move_axis(pawn, 0, -5.9)
    await key(KEY_F)
    check(scene.yard.notice_text.contains("together"), "Shared delivery dialogue survives reload")
    var legacy := OS.get_environment("REVOLUTION_COMPANION_LEGACY_SAVE")
    if not legacy.is_empty():
        check(scene._receive(scene.bridge.load_campaign(legacy)), "Earlier workshop save opens in Godot")
        check(not scene.state.has("companion") and scene.yard.companion == null, "Earlier save retains its original roster rules")
    scene.queue_free()
    await process_frame
    if remove_save:
        DirAccess.remove_absolute(path)
    if failures > 0:
        quit(1)
        return
    print("M2 companion passed: following, waiting, parcel handoff, shared delivery, and SQLite")
    quit(0)

extends SceneTree
## Foundry acceptance uses physics tolerances and exact native state comparisons.

const Stage := preload("res://foundry/foundry_01.tscn")
const Foundry = preload("res://foundry/foundry_01.gd")
var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func check(condition: bool, message: String) -> void:
    if not condition:
        failures += 1
        push_error(message)

func frames(count: int) -> void:
    for frame in count:
        await physics_frame

func key(code: Key) -> void:
    var event := InputEventKey.new()
    event.physical_keycode = code
    event.pressed = true
    Input.parse_input_event(event)
    await frames(3)
    var release := InputEventKey.new()
    release.physical_keycode = code
    Input.parse_input_event(release)

func click() -> void:
    var event := InputEventMouseButton.new()
    event.button_index = MOUSE_BUTTON_LEFT
    event.pressed = true
    Input.parse_input_event(event)
    await frames(3)
    var release := InputEventMouseButton.new()
    release.button_index = MOUSE_BUTTON_LEFT
    Input.parse_input_event(release)

func walk(action: StringName, duration: int) -> void:
    Input.action_press(action)
    await frames(duration)
    Input.action_release(action)
    await frames(6)

func carry_along(pawn: CharacterBody3D, axis: int, target: float) -> void:
    var before := pawn.position[axis]
    var polarity := signf(target - before)
    var action := (&"yard_right" if polarity > 0 else &"yard_left") if axis == 0 else (&"yard_back" if polarity > 0 else &"yard_forward")
    Input.action_press(action)
    for frame in 340:
        if (target - pawn.position[axis]) * polarity <= 0.18:
            break
        await physics_frame
    Input.action_release(action)
    await frames(8)
    check(absf(pawn.position[axis] - target) < 0.35, "The tagged route reaches %d = %.2f" % [axis, target])

func pose_at(scene: Foundry, at: Vector3, pitch := 0.0, yaw := 0.0) -> void:
    scene.pawn.reset_at(at)
    scene.pawn.rotation.y = yaw
    scene.pawn.head.rotation.x = pitch
    await frames(8)

func capture(name: String) -> void:
    var prefix := OS.get_environment("REVOLUTION_FOUNDRY_CAPTURE_PREFIX")
    if prefix.is_empty() or DisplayServer.get_name() == "headless":
        return
    await RenderingServer.frame_post_draw
    check(root.get_texture().get_image().save_png(prefix + "-" + name + ".png") == OK, "Save Foundry checkpoint " + name)

func sample_frames() -> void:
    if not OS.has_environment("REVOLUTION_FOUNDRY_BENCHMARK") or DisplayServer.get_name() == "headless":
        return
    for frame in 40:
        await RenderingServer.frame_post_draw
    var started := Time.get_ticks_usec()
    for frame in 120:
        await RenderingServer.frame_post_draw
    print("Foundry courtyard at %s: %.2f ms per frame over 120 draws, %d draw calls in the last frame" % [
        DisplayServer.window_get_size(), (Time.get_ticks_usec() - started) / 120_000.0,
        Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
    ])

func _run() -> void:
    var scene := Stage.instantiate() as Foundry
    root.add_child(scene)
    await frames(10)
    if scene.pawn == null or scene.interactions == null or scene.interactions.tagged == null:
        check(false, "Foundry initializes its independent native world")
        quit(1)
        return
    var baseline: String = scene.state.digest
    var campaign: Object = ClassDB.instantiate(&"SimBridge")
    var other: Dictionary = JSON.parse_string(campaign.initialize(1))
    check(other.ok and not campaign.has_method("reset_session") and not campaign.has_method("transfer_tagged"), "Campaign bridge exposes no developer commands")
    check(scene.state.actor == 101 and scene.state.name == "Ren Vale", "Foundry binds its own actor")
    check(scene.state.inventory.containers[0].items[0].owner == 101, "The tagged case has an authoritative owner")
    check(not scene.bridge.has_method("load_campaign") and not scene.bridge.has_method("save_campaign"), "Foundry bridge has no campaign file interface")

    await sample_frames()
    await capture("courtyard-first-person")
    scene.pawn.head.rotation.x = -1.29
    await frames(4)
    await capture("first-person-body")
    scene.pawn.head.rotation.x = 0
    await key(KEY_F1)
    check(scene.panel.visible, "F1 opens local controls")
    scene.toggle_pause()
    var tick := scene.movement_ticks
    await frames(5)
    check(scene.movement_ticks == tick, "Paused physics does not tick")
    await scene.step_once()
    check(scene.movement_ticks == tick + 1 and paused, "Single step advances exactly one physics tick")
    scene._spawn_prop()
    check(scene.interactions.props.has(&"spawn/1"), "Developer spawns a unique ordinary prop")
    await capture("developer-panel")
    scene.reset_scenario()
    await frames(8)
    check(scene.state.digest == baseline and not scene.interactions.props.has(&"spawn/1") and not paused, "Scenario reset removes spawned bodies and restores exact native state")
    scene.set_panel(false)

    await pose_at(scene, Vector3(-7.0, 0.03, 12.4))
    Input.action_press(&"yard_run")
    await walk(&"yard_right", 140)
    Input.action_release(&"yard_run")
    check(scene.state.condition.fatigue > 0 and scene.state.commands <= 3, "Measured sprint batches condition by travelled distance")
    scene._advance_recovery()
    check(scene.state.condition.fatigue == 0, "One strategic day eases moderate exertion")
    await pose_at(scene, Vector3(-7.2, 4.2, 11.0))
    await frames(80)
    check(scene.state.condition.strain > 0, "A hard physical landing is recorded")
    scene.reset_scenario()
    await frames(8)

    var remote: Dictionary = JSON.parse_string(scene.bridge.use_activity_station(false, 0, 0))
    check(not remote.ok and not campaign.has_method("use_activity_station"), "Activity contacts reject remote use and stay outside campaign tooling")
    await pose_at(scene, Vector3(-5.3, 0.03, -7.05))
    scene._select_practice(1)
    await key(KEY_E)
    check(scene.state.digest == baseline and not scene.state.winded, "Practice drill preserves condition and journal")
    scene._select_practice(0)
    await key(KEY_E)
    var winded_digest: String = scene.state.digest
    check(scene.state.winded and winded_digest != baseline and scene.pawn.movement_factor < 0.7, "Step drill records exertion and limits the shared pawn")
    await key(KEY_V)
    await key(KEY_E)
    check(scene.state.digest == winded_digest and scene.pawn.movement_factor < 0.7, "Winded condition survives camera switch and repeated drills")
    scene._checkpoint()
    await pose_at(scene, Vector3(-8.2, 0.03, 4.65))
    await key(KEY_E)
    check(not scene.state.winded and is_equal_approx(scene.pawn.movement_factor, 1.0), "Rest bench restores movement")
    var rested_replay: Dictionary = JSON.parse_string(scene.bridge.verify_replay())
    check(rested_replay.ok and rested_replay.value.digest == scene.state.digest, "Rested state replays exactly")
    scene._restore()
    check(scene.state.digest == winded_digest and scene.pawn.movement_factor < 0.7, "Checkpoint restores exertion and pawn capability")
    await capture("winded-checkpoint")
    scene.reset_scenario()
    await frames(8)
    check(scene.state.digest == baseline and not scene.state.winded, "Explicit reset clears exertion")
    var pawn := scene.pawn
    var skeleton := pawn.body_mesh.skeleton
    check(pawn.eyes.is_current() and pawn.body_mesh.visible and not pawn.eyes.get_cull_mask_value(2), "First person renders the shared body and culls the head")
    scene.set_garment(0)
    scene.set_accessory(0)
    check(not pawn.body_mesh.vest.visible and not pawn.body_mesh.belt.visible, "Clothing and accessory meshes can switch independently")
    scene.set_garment(1)
    scene.set_accessory(1)
    await key(KEY_V)
    check(pawn.chase.is_current() and pawn.body_mesh.skeleton == skeleton and scene.state.digest == baseline, "Third person keeps the same skeleton and native state")
    await capture("courtyard-third-person")
    await pose_at(scene, Vector3(-2, 0.02, 12.5))
    await walk(&"yard_forward", 36)
    var normal_travel := 12.5 - pawn.position.z
    check(normal_travel > 2.2, "Third-person input drives grounded movement")
    scene.set_condition(1)
    await key(KEY_V)
    await pose_at(scene, Vector3(-2, 0.02, 12.5))
    await walk(&"yard_forward", 36)
    var restricted_travel := 12.5 - pawn.position.z
    check(restricted_travel > 0.8 and restricted_travel < normal_travel * 0.76, "The same pawn honors the restricted condition in first person")
    scene.set_condition(0)
    await key(KEY_V)
    await pose_at(scene, Vector3(16.28, 0.02, 9.0), 0.0, PI * 0.5)
    check(pawn.chase.global_position.x < 16.82 and pawn.chase.global_position.distance_to(pawn.eyes.global_position) < 1.15, "The chase camera retracts in front of the perimeter wall")
    await key(KEY_V)
    await pose_at(scene, Vector3(15.8, 0.02, 9.0))
    await walk(&"yard_right", 38)
    check(pawn.position.x > 16.25 and pawn.position.x < 16.79, "Facility wall stops the shared capsule")
    await pose_at(scene, Vector3(-5.3, 0.02, -6.80))
    await walk(&"yard_forward", 20)
    check(pawn.position.y >= 0.22 and pawn.position.y <= 0.30, "Low industrial step is traversable using clearance tests")
    await pose_at(scene, Vector3(-2.2, 0.02, -3.50), -0.02, 0.65)
    await capture("fabrication-hall")
    await pose_at(scene, Vector3(6.65, 0.02, -6.68), 0.0)
    await walk(&"yard_forward", 47)
    check(pawn.position.y > 0.50 and pawn.position.y < 0.63, "The ramp leads onto the control platform")
    await key(KEY_E)
    check(scene.terminal_open and scene.facility.terminal.is_current() and not pawn.body_mesh.visible, "The control screen opens with no avatar occlusion")
    await key(KEY_DOWN)
    await capture("control-terminal")
    await key(KEY_ESCAPE)
    check(pawn.eyes.is_current() and pawn.body_mesh.visible, "Leaving the monitor restores full-body first person")

    await pose_at(scene, scene.facility.SPAWN, -0.54)
    var crate = scene.interactions.props[&"courtyard.crate"]
    var first_location := Vector3(crate.position)
    var crate_id: int = crate.get_instance_id()
    await click()
    check(scene.interactions.held == crate and pawn.carried_load_kg == crate.mass, "Click grips the ordinary crate using the camera ray")
    if scene.interactions.held != crate:
        quit(1)
        return
    await walk(&"yard_right", 25)
    await key(KEY_R)
    await key(KEY_R)
    await frames(23)
    check(crate.position.distance_to(first_location) > 0.85 and absf(crate.rotation.y) > 0.18, "Bounded forces move and rotate the held crate")
    await key(KEY_V)
    await capture("crate-grip")
    check(scene.interactions.held.get_instance_id() == crate_id and scene.state.digest == baseline, "Camera switching preserves the held body's identity and native state")
    await click()
    await frames(70)
    check(scene.interactions.held == null and crate.get_instance_id() == crate_id and crate.position.y < 0.60 and crate.linear_velocity.length() < 0.5, "Released crate settles and retains its identity")
    check(scene.state.digest == baseline, "Free manipulation never writes campaign custody")
    var crate_at := Vector3(crate.position)
    await pose_at(scene, Vector3(crate_at.x - 0.27, 0.02, crate_at.z + 2.32), -0.39)
    await click()
    check(scene.interactions.held == crate, "Third-person aim can independently grip the same prop")
    await click()

    pawn.set_third_person(false)
    await pose_at(scene, Vector3(-12.5, 0.02, -2.35))
    var tool = scene.interactions.props[&"workshop.case"]
    var aim := Vector3(tool.global_position) - pawn.eyes.global_position
    pawn.head.rotation.x = atan2(aim.y, -aim.z)
    await frames(2)
    await click()
    check(scene.interactions.held == tool, "Small tool case is grippable")
    await pose_at(scene, Vector3(-13.7, 0.02, -5.49), -0.28)
    await key(KEY_E)
    check(scene.interactions.stored == tool and tool.freeze and scene.interactions.held == null, "Storage parks the same body in a locker slot")
    await key(KEY_E)
    check(scene.interactions.held == tool and not tool.freeze and scene.interactions.stored == null, "Retrieve releases the same stored body")
    await click()

    await pose_at(scene, Vector3(12.05, 0.02, 2.61))
    var door = scene.interactions.doors[&"offices.door"]
    await key(KEY_E)
    await frames(57)
    check(door.rotation.y > 1.25, "Contextual office door swings open")
    await walk(&"yard_forward", 32)
    check(pawn.position.z < 0.9, "The open door admits the pawn")
    await capture("office")

    var rejection: Dictionary = JSON.parse_string(scene.bridge.transfer_tagged(false, 101, 101, 0, 0))
    var inspected: Dictionary = JSON.parse_string(scene.bridge.inspect_session())
    check(not rejection.ok and inspected.value.digest == baseline, "Native custody rejects remote interactions atomically")
    await pose_at(scene, Vector3(-12.0, 0.02, -3.08), -0.20)
    var tagged_id := scene.interactions.tagged.get_instance_id()
    await key(KEY_E)
    check(scene.state.inventory.carried != null and scene.interactions.held == scene.interactions.tagged, "Dispatch pad authorizes tagged custody")
    await click()
    check(scene.state.inventory.carried != null and scene.interactions.held == scene.interactions.tagged, "Tagged case cannot be released to an unregistered floor")
    scene._checkpoint()
    var carried_digest: String = scene.state.digest
    await carry_along(pawn, 2, 4.35)
    await carry_along(pawn, 0, 0.0)
    await carry_along(pawn, 2, -2.80)
    await carry_along(pawn, 0, 5.15)
    await carry_along(pawn, 2, -3.55)
    await key(KEY_E)
    check(scene.state.inventory.carried == null and scene.interactions.tagged.freeze and scene.state.inventory.containers[1].items.size() == 1, "Receipt pad commits exclusive tagged storage")
    check(scene.state.inventory.containers[1].items[0].owner == 101, "Moving between pads preserves item ownership")
    check(scene.interactions.tagged.get_instance_id() == tagged_id, "The tagged case uses one Godot body")
    var replay: Dictionary = JSON.parse_string(scene.bridge.verify_replay())
    check(replay.ok and replay.value.digest == scene.state.digest, "Accepted Rust inputs replay exactly")
    await capture("tagged-receipt")
    scene._restore()
    check(scene.state.digest == carried_digest and scene.state.inventory.carried.id == 101, "Native checkpoint restores tagged custody and command sequence exactly")
    scene.reset_scenario()
    await frames(4)
    check(scene.state.digest == baseline and not scene.state.checkpoint and scene.state.inventory.containers[0].items.size() == 1, "Reset clears the Foundry checkpoint and returns the tagged item")
    await pose_at(scene, Vector3(1.85, 0.02, -9.22), -0.66)
    var bench := scene.fixtures[&"hall.load_bench"]
    var bench_identity := bench.get_instance_id()
    check(scene.interactions.target() == bench, "The slat test bench is physically reachable")
    await key(KEY_E)
    check(bench.broken and bench.fragments.size() == 2, "Overloading the actual bench detaches two authored slats")
    var damaged: String = scene.state.digest
    scene._checkpoint()
    await capture("failed-seat")
    await pose_at(scene, Vector3(1.85, 0.02, -9.22), -0.60)
    await key(KEY_E)
    check(not bench.broken and bench.fragments.is_empty(), "Contextual reconstruction clears the debris")
    var test_load := scene.interactions.props[&"courtyard.crate"]
    test_load.position = bench.position + Vector3.UP * 1.65
    test_load.sleeping = false
    test_load.linear_velocity = Vector3.DOWN * 4.2
    await frames(40)
    check(bench.broken and bench.fragments.size() == 2, "A falling shipping crate can break the same slats through a physical contact")
    scene._restore()
    check(bench.broken and bench.get_instance_id() == bench_identity and bench.fragments.is_empty() and scene.state.digest == damaged, "Restoring reconstructs damage on the same fixture without transient fragments")
    check(JSON.parse_string(scene.bridge.verify_replay()).ok, "Damaged fixture replays exactly")
    await pose_at(scene, Vector3(-4.2, 0.02, 8.3))
    var worker: CharacterBody3D = scene.crew.workers[102].body
    var identity := worker.get_instance_id()
    await key(KEY_E)
    check(scene.state.encounters[0].phase == "Begin", "The desk starts a private, co-operative incident")
    var start := worker.position
    var crew_kit := scene.interactions.props[&"crew.102.kit"]
    var kit_start := crew_kit.position
    await frames(24)
    check(worker.position.distance_to(start) > 0.12, "Crew walks toward the field contact when assigned")
    check(crew_kit.position.distance_to(kit_start) > 0.1 and crew_kit.position.y > 0.35, "Crew handles a real movable case from the shared prop catalog")
    await key(KEY_H)
    check(scene.state.encounters[0].phase == "Interrupt", "Dispatcher can suspend the work")
    scene._checkpoint()
    await key(KEY_H)
    check(scene.state.encounters[0].phase == "Abandon", "A suspended incident can be abandoned")
    scene._restore()
    await key(KEY_E)
    await pose_at(scene, Vector3(-7.4, 0.02, 9.7))
    await key(KEY_E)
    check(scene.state.encounters[0].phase == "Assist" and scene.state.condition.fatigue > 0, "Manual resolution records exertion and history")
    check(worker.get_instance_id() == identity, "Resident persists through suspension, restoration and resolution")
    await capture("lamp-crew")
    await pose_at(scene, Vector3(-12.0, 0.02, -3.08))
    await key(KEY_E)
    check(scene.state.encounters[1].available, "Carrying the case opens the receiving incident")
    await pose_at(scene, Vector3(3.4, 0.02, -2.35))
    await key(KEY_E)
    await key(KEY_E)
    check(scene.state.encounters[1].phase == "Assign", "Delegation queues work for the persistent helper")
    var wrong_worker: Dictionary = JSON.parse_string(scene.bridge.crew_arrival(2, 102, -1, 330, -680))
    var remote_worker: Dictionary = JSON.parse_string(scene.bridge.crew_arrival(2, 103, -1, 340, -350))
    check(not wrong_worker.ok and not remote_worker.ok, "Completion requires the assigned identity and station contact")
    for frame in 2200:
        if scene.state.encounters[1].phase == "Delegate":
            break
        await physics_frame
    check(scene.state.encounters[1].phase == "Delegate", "Receiving crew resolves the second configuration by delegation")
    var before_unload: String = scene.state.digest
    var worker_id: int = scene.crew.workers[103].body.get_instance_id()
    await pose_at(scene, Vector3(-16.1, 0.02, 15.9))
    check(scene.crew.workers[103].body == null and scene.state.digest == before_unload, "Far helper leaves active physics with strategic identity preserved")
    await pose_at(scene, Vector3(3.8, 0.02, 4.9))
    check(scene.crew.workers[103].body.get_instance_id() == worker_id and scene.state.encounters[1].helper_room == "court", "Returning to the dock restores the same participant in its recorded room")
    var incident_replay: Dictionary = JSON.parse_string(scene.bridge.verify_replay())
    check(incident_replay.ok and incident_replay.value.digest == scene.state.digest, "Both configurations share exact strategic replay")
    check(JSON.parse_string(campaign.snapshot()) == other, "Foundry operations leave an independent Velin session equal")
    scene.queue_free()
    await process_frame
    if failures == 0:
        print("Foundry 01 passed: isolation, reset, stepping, views, condition, traversal, objects, storage, door and exact native replay")
    quit(1 if failures else 0)

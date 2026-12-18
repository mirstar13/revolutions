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
    check(absf(target - pawn.position[axis]) < 0.21, "Reached the workshop station")

func desk(pawn: CharacterBody3D) -> void:
    await move_axis(pawn, 2, 10.1)
    await move_axis(pawn, 0, 6.6)

func _run() -> void:
    var fixture := load("res://main.tscn") as PackedScene
    if fixture == null:
        quit(1)
        return
    var path := OS.get_environment("REVOLUTION_WORKSHOP_SMOKE_SAVE")
    var remove_save := path.is_empty()
    if remove_save:
        path = ProjectSettings.globalize_path("user://workshop-smoke-%d.db" % OS.get_process_id())
    var scene = fixture.instantiate()
    root.add_child(scene)
    await frames(8)
    if scene.yard == null or scene.yard.block.workshop == null:
        quit(1)
        return
    var pawn: CharacterBody3D = scene.yard.pawn
    var original_balance: int = scene.state.own_balance
    var original_stock: int = scene.state.institutions[1].stock
    var original_payroll: int = scene.state.workshop.payroll

    await desk(pawn)
    check(scene.yard.prompt.text.contains("Take paid shift"), "Desk offers a paid shift")
    await key(KEY_E)
    check(scene.state.workshop.status == "PackBatch", "Desk starts the shift")
    await key(KEY_G)
    check(scene.state.workshop.status == "Available", "G at the desk cancels and reopens the shift")
    await key(KEY_E)
    await move_axis(pawn, 0, 8.9)
    await move_axis(pawn, 2, 17.45)
    await key(KEY_E)
    check(scene.state.workshop.status == "ReturnToDesk", "Bench packs the batch in Rust")
    check(scene.state.own_balance == original_balance, "Packed batch is still unpaid")
    var packed: Dictionary = JSON.parse_string(scene.bridge.save_campaign(path))
    check(packed.ok, "Godot saves the packed shift")
    scene.queue_free()
    await process_frame

    scene = fixture.instantiate()
    root.add_child(scene)
    await frames(8)
    check(scene._receive(scene.bridge.load_campaign(path)), "Godot reloads the shift")
    check(scene.state.workshop.status == "ReturnToDesk", "The packed batch is ready after reload")
    pawn = scene.yard.pawn
    await desk(pawn)
    await key(KEY_E)
    check(scene.state.workshop.status == "ClosedToday", "Finishing closes that day's shift")
    check(scene.state.own_balance == original_balance + 6, "The worker gets exactly one wage")
    check(scene.state.workshop.payroll == original_payroll - 6, "Wage comes from finite payroll")
    check(scene.state.institutions[1].stock == original_stock + 3, "The finished batch enters workshop stock")
    check(scene.yard.prompt.text.contains("Paid 6 credits"), "The HUD confirms payment")
    await key(KEY_E)
    check(scene.state.own_balance == original_balance + 6, "Repeated use cannot pay again")
    var complete: Dictionary = JSON.parse_string(scene.bridge.save_campaign(path))
    check(complete.ok, "Completed shift is available for CLI replay")
    var legacy := OS.get_environment("REVOLUTION_WORKSHOP_LEGACY_SAVE")
    if not legacy.is_empty():
        check(scene._receive(scene.bridge.load_campaign(legacy)), "Earlier district save opens in Godot")
        check(not scene.state.has("workshop") and scene.yard.block.workshop == null, "Earlier save keeps its original rules and UI")
    scene.queue_free()
    await process_frame
    if remove_save:
        DirAccess.remove_absolute(path)
    if failures > 0:
        quit(1)
        return
    print("M2 workshop passed: physical shift, cancellation, payroll, stock, and SQLite")
    quit(0)

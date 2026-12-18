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
    for frame in range(700):
        if (target - pawn.position[axis]) * direction <= 0.095:
            break
        await physics_frame
    Input.action_release(action)
    await frames(3)
    check(absf(target - pawn.position[axis]) < 0.21, "Walked to %0.2f on axis %d (at %0.2f)" % [target, axis, pawn.position[axis]])

func go_to_hall(pawn: CharacterBody3D) -> void:
    await move_axis(pawn, 2, 10.1)
    await move_axis(pawn, 0, 5.25)
    await move_axis(pawn, 2, 36.65)
    await move_axis(pawn, 0, 6.9)

func _run() -> void:
    var scene = (load("res://main.tscn") as PackedScene).instantiate()
    root.add_child(scene)
    await frames(8)
    if scene.yard == null or scene.yard.block.plaza == null:
        quit(1)
        return
    var path := OS.get_environment("REVOLUTION_CIVIC_SMOKE_SAVE")
    var remove_save := path.is_empty()
    if remove_save:
        path = ProjectSettings.globalize_path("user://civic-smoke-%d.db" % OS.get_process_id())
    var pawn: CharacterBody3D = scene.yard.pawn
    var plaza = scene.yard.block.plaza
    check(plaza.steward != null and plaza.steward.figure.appearance == scene.state.appearances["33"], "The public steward appears at Civic Hall")
    var original_support: int = scene.state.civic.support_basis_points
    var original_controller: String = scene.state.civic.controller_name

    await move_axis(pawn, 2, 10.1)
    await move_axis(pawn, 0, 6.6)
    await key(KEY_E)
    await move_axis(pawn, 0, 8.9)
    await move_axis(pawn, 2, 17.45)
    await key(KEY_E)
    await move_axis(pawn, 2, 10.1)
    await move_axis(pawn, 0, 6.6)
    await key(KEY_E)
    check(scene.state.workshop.status == "ClosedToday", "Physical workshop shift qualifies as civic service")
    await go_to_hall(pawn)
    check(scene.yard.block.plaza != null and pawn.position.z > 34.2, "Physically crossed from the clinic street to the plaza")
    await key(KEY_E)
    check(scene.state.people[0].memberships.has(3.0), "Civic Circle desk registers the membership")
    await move_axis(pawn, 0, 5.2)
    await move_axis(pawn, 2, 46.5)
    await move_axis(pawn, 0, 0.0)
    var capture := OS.get_environment("VELIN_PLAZA_CAPTURE")
    if not capture.is_empty() and DisplayServer.get_name() != "headless":
        pawn.rotation.y = PI
        await frames(5)
        await RenderingServer.frame_post_draw
        check(root.get_texture().get_image().save_png(capture)==OK,"Civic Hall screenshot")
        pawn.rotation.y = 0
    await move_axis(pawn, 2, 47.96)
    await key(KEY_E)
    check(plaza.steward == null, "Mira has one representation while in office")
    check(scene.state.civic.steward == 1, "The civic terminal appoints Mira after qualifying")
    await key(KEY_E)
    check(scene.state.civic.status == "InTransit", "The terminal releases a real reserve shipment")
    check(scene.state.civic.treasury_stock == 8 and scene.state.district.clinic_stock == 0, "Stock is reserved before its arrival")
    var saved: Dictionary = JSON.parse_string(scene.bridge.save_campaign(path))
    check(saved.ok, "Godot saves stewardship and the pending shipment")
    check(scene._receive(scene.bridge.load_campaign(path)), "Godot reloads the same civic authority")
    scene._receive(scene.bridge.advance_days(1))
    check(scene.state.district.relief == "CivicReserve" and scene.state.district.service_ready, "Reserve courier opens the clinic on arrival")
    await key(KEY_T)
    check(plaza.steward != null or scene.yard.block.street_residents.has(33), "Vera returns to public view")
    check(scene.state.civic.steward == 33, "Returns the office to the convenor at the hall")
    scene._receive(scene.bridge.advance_days(9))
    check(scene.state.civic.controller_name != original_controller and scene.state.civic.support_basis_points == original_support, "Territorial control changes independently from support")
    check(scene.yard.block.plaza.control_sign.text.contains(scene.state.civic.controller_name), "Plaza sign reflects the actual controller")
    var earlier_view: Dictionary = scene.state.duplicate(true)
    earlier_view.civic.erase("controller")
    check(scene._receive(JSON.stringify({"ok": true, "value": earlier_view})), "Civic refresh accepts the previous DLL's view")
    check(scene.yard.block.plaza.control_sign.text.contains(original_controller) == false and scene.yard.block.plaza.control_sign.text.contains(earlier_view.civic.controller_name), "Earlier view displays the current controller's name")
    saved = JSON.parse_string(scene.bridge.save_campaign(path))
    check(saved.ok, "Final civic campaign is available for CLI replay")
    var legacy := OS.get_environment("REVOLUTION_CIVIC_LEGACY_SAVE")
    if not legacy.is_empty():
        check(scene._receive(scene.bridge.load_campaign(legacy)), "Earlier companion campaign remains playable")
        check(not scene.state.has("civic") and scene.yard.block.plaza == null, "Earlier campaign keeps its original map and institutions")
    scene.queue_free()
    await process_frame
    if remove_save:
        DirAccess.remove_absolute(path)
    if failures > 0:
        quit(1)
        return
    print("M2 civic passed: plaza access, registry, stewardship, reserve, control, and SQLite")
    quit(0)

extends "res://workshop_smoke.gd"

func capture(label: String) -> void:
    var prefix := OS.get_environment("VELIN_CAPTURE")
    if prefix.is_empty():
        return
    await RenderingServer.frame_post_draw
    check(root.get_texture().get_image().save_png(prefix + label + ".png") == OK, "Save screenshot")

func _run() -> void:
    var fixture := preload("res://main.tscn")
    var scene = fixture.instantiate()
    root.add_child(scene)
    await frames(8)
    var path := ProjectSettings.globalize_path("user://living-%s.db" % OS.get_process_id())
    var bridge = scene.bridge
    check(not bridge.has_method("reset_session") and not bridge.has_method("start_salt_house") and not bridge.has_method("restore_session"), "No sandbox controls")
    check(scene.state.campaign.version == 7 and scene.state.space == "clinic.street", "Current campaign")
    var pawn: CharacterBody3D = scene.yard.pawn
    var looks: Dictionary = scene.state.appearances
    await move_axis(pawn,2,10.8)
    await move_axis(pawn,0,4.2)
    await capture("street")
    await move_axis(pawn,2,10.1)
    var before: Dictionary = scene.state
    await key(KEY_X)
    check(scene.spaces.room != null and scene.state.space == "workshop.office", "Crossed upstairs")
    check(scene.state.actor == before.actor and scene.state.tick == before.tick and scene.state.inventory == before.inventory and scene.state.people == before.people, "Same actor, condition, possessions and day")
    check(pawn.body_mesh.appearance == looks["1"], "Mira enters the office")
    await capture("office")
    await move_axis(pawn,2,12.55)
    await key(KEY_E)
    check(scene.state.workshop.status == "PackBatch", "Reserved through the ordinary shift command")
    await capture("reserved")
    var saved: Dictionary = JSON.parse_string(bridge.save_campaign(path))
    check(saved.ok, "Indoor save")
    scene.queue_free()
    await process_frame
    scene = fixture.instantiate()
    root.add_child(scene)
    await frames(6)
    check(scene.bridge == bridge and scene.state == saved.value and scene.spaces.room != null, "Scene replacement keeps native campaign")
    check(scene.yard.pawn.body_mesh.appearance == looks["1"], "Refit after main scene replacement")
    await key(KEY_X)
    check(scene.spaces.room == null and scene.state.workshop.status == "PackBatch", "Street sees reservation")
    check(scene._receive(bridge.load_campaign(path),false,true), "Indoor reload")
    check(scene.state == saved.value and scene.spaces.room != null and absf(scene.yard.pawn.position.z-14.1)<0.1, "Indoor presence restored")
    await key(KEY_X)
    check(scene.bridge == bridge and scene.state.space == "clinic.street" and scene.state.workshop.status == "PackBatch", "Same session after return")
    check(scene.state.appearances == looks and scene.yard.pawn.body_mesh.appearance == looks["1"] and scene.yard.companion.figure.figure.appearance == looks["7"], "Wardrobe after indoor load and street return")
    await move_axis(scene.yard.pawn,0,6.6)
    scene.yard.pawn.look_motion(Vector2(PI/scene.yard.pawn.sensitivity,0))
    await frames(4)
    await capture("return")
    scene.queue_free()
    await process_frame
    DirAccess.remove_absolute(path)
    var export_path := OS.get_environment("VELIN_MILLENNIUM_SAVE")
    if not export_path.is_empty():
        var fresh = ClassDB.instantiate("SimBridge")
        check(JSON.parse_string(fresh.initialize_district_v7(42)).ok, "Godot campaign bootstrap")
        check(JSON.parse_string(fresh.advance_days(1000)).ok, "Godot millennium")
        check(JSON.parse_string(fresh.save_campaign(export_path)).ok, "Export for exact CLI comparison")
    if failures == 0:
        print("Living Velin passed")
    quit(1 if failures else 0)

extends "res://quarter_smoke.gd"

func _run() -> void:
    var scene = preload("res://main.tscn").instantiate()
    root.add_child(scene)
    await frames(8)
    var yard = scene.yard
    var fixture = yard.furniture[&"velin.yard.west_barrier"]
    var body_id: int = fixture.get_instance_id()
    check(fixture.detachable.size() == 2, "Both detachable rail meshes belong to one physical fixture")
    yard.pawn.reset_at(Vector3(-8.5, 0.02, 5.32))
    await frames(4)
    check(yard._interaction() == "ServiceFixture", "The Velin coupling is reachable from the west lane")
    var before: Dictionary = scene.state.duplicate(true)
    var denied: Dictionary = JSON.parse_string(scene.bridge.service_fixture(fixture.instance_id, false, 0, 0))
    check(not denied.ok and JSON.parse_string(scene.bridge.snapshot()).value == before, "Remote fixture operations reject atomically")
    await key(KEY_E)
    check(fixture.broken and fixture.fragments.size() == 2, "The steel coupling sheds its rails")
    var path := ProjectSettings.globalize_path("user://fixture-smoke-%d.db" % OS.get_process_id())
    check(JSON.parse_string(scene.bridge.save_campaign(path)).ok, "Damaged barrier saves to SQLite")
    await move_axis(yard.pawn, 2, 7.45)
    check(yard.pawn.position.z > 7.2, "Movement can cross the opening between the posts")
    await key(KEY_E)
    check(not fixture.broken and fixture.fragments.is_empty(), "Replacing the rails restores the collider")
    check(scene._receive(scene.bridge.load_campaign(path), false, true), "SQLite restores the earlier damage")
    check(fixture.get_instance_id() == body_id and fixture.broken and fixture.fragments.is_empty(), "Reload retains the fixture identity and omits old debris")
    var original: Dictionary = JSON.parse_string(scene.bridge.initialize(1))
    yard.sync_furniture(original.value.get("furniture", []))
    check(yard.furniture.is_empty(), "Layouts without service fixtures remove their collision bodies")
    scene.queue_free()
    await process_frame
    DirAccess.remove_absolute(path)
    if failures == 0:
        print("Fixture integration passed: material damage, collision opening, stable identity, SQLite and legacy removal")
    quit(1 if failures else 0)

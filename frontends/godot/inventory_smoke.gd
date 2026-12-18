extends "res://quarter_smoke.gd"
const PhysicalProp = preload("res://foundry/physical_prop.gd")

func _run() -> void:
    var scene = (load("res://main.tscn") as PackedScene).instantiate()
    root.add_child(scene)
    await frames(8)
    if scene.yard == null or scene.yard.inventory == null:
        quit(1)
        return
    var inventory = scene.yard.inventory
    var pawn: CharacterBody3D = scene.yard.pawn
    var path := OS.get_environment("REVOLUTION_INVENTORY_SMOKE_SAVE")
    var remove_save := path.is_empty()
    if remove_save:
        path = ProjectSettings.globalize_path("user://inventory-smoke-%d.db" % OS.get_process_id())

    await move_axis(pawn, 2, 10.1)
    await _to_quarter(pawn, -26.8)
    await move_axis(pawn, 2, 49.80)
    check(scene.yard._interaction() == "Inventory", "Lending cabinet is reachable")
    pawn.rotation.y = PI
    await _capture("lending")
    await key(KEY_E)
    if scene.state.inventory.carried == null or int(scene.state.inventory.carried.id) != 1:
        check(false, "Borrowed the first tool case · %s" % scene.status.text)
        quit(1)
        return
    var first_case: Node3D = inventory.placement.items[1]
    check(first_case is PhysicalProp and first_case.instance_id == &"item/1" and first_case.collision_layer == 0, "Held Velin tool uses the shared physical definition and stable identity")
    check(first_case.get_parent() == pawn.head and scene.state.inventory.containers[0].items.size() == 1, "The borrowed case moves into hand")
    check(scene.state.inventory.carried.get("organization_owner") == 3, "Loan keeps communal title")
    await _capture("carried")
    pawn.rotation.y = 0

    await move_axis(pawn, 2, 47.85)
    await move_axis(pawn, 0, -22.1)
    await move_axis(pawn, 2, 42.12)
    await move_axis(pawn, 0, -21.60)
    check(scene.yard._interaction() == "Inventory", "Mira can reach her own locker")
    await key(KEY_E)
    var stored: Array = scene.state.inventory.containers[1].items
    check(scene.state.inventory.carried == null and stored.size() == 1 and int(stored[0].id) == 1, "Tool case stored in the home locker")
    check(stored[0].get("organization_owner") == 3, "Private storage does not transfer title")
    check(first_case.collision_layer == 4 and first_case.freeze, "Stored tool has its physical collider back")
    check(first_case.get_parent() == inventory.cabinets[2], "The same rendered case is in the locker")
    pawn.rotation.y = -PI / 2.0
    pawn.head.rotation.x = -0.42
    await _capture("stored")
    pawn.rotation.y = 0
    pawn.head.rotation.x = 0
    var saved: Dictionary = JSON.parse_string(scene.bridge.save_campaign(path))
    check(saved.ok and scene._receive(scene.bridge.load_campaign(path)), "Stored tool custody survives reload")
    await key(KEY_E)
    check(scene.state.inventory.carried != null and int(scene.state.inventory.carried.id) == 1, "The original tool is still available in the locker")
    saved = JSON.parse_string(scene.bridge.save_campaign(path))
    check(saved.ok and scene._receive(scene.bridge.load_campaign(path)), "Hand-carried tool custody survives reload")
    check(scene.state.inventory.carried.get("organization_owner") == 3, "Loan owner survives reload")
    check(first_case.get_parent() == pawn.head, "Reload keeps the carried tool in hand")

    await move_axis(pawn, 0, -22.1)
    await move_axis(pawn, 2, 47.85)
    await move_axis(pawn, 0, -26.8)
    await move_axis(pawn, 2, 49.80)
    await key(KEY_E)
    check(scene.state.inventory.carried == null and scene.state.inventory.containers[0].items.size() == 2, "Returned both original tools to the communal cabinet")
    await move_axis(pawn, 2, 47.85)
    await move_axis(pawn, 0, -29.5)
    check(inventory.interaction(scene.yard).get("hint", "").contains("18 credits"), "The counter offers actual stock at its posted price")
    await _capture("repair-counter")
    check(scene.state.inventory.containers.back().items[0].get("owner") == 2, "Merchant owns the offered case")
    var before_buy: int = scene.state.own_balance
    await key(KEY_E)
    check(scene.state.inventory.carried != null and int(scene.state.inventory.carried.id) == 3, "The purchased case moves into hand")
    check(scene.state.own_balance == before_buy - 18 and scene.state.inventory.containers.back().items.is_empty(), "Payment and stock transfer happen together")
    saved = JSON.parse_string(scene.bridge.save_campaign(path))
    check(saved.ok and scene._receive(scene.bridge.load_campaign(path)), "The purchase saves for replay")
    check(scene.state.inventory.carried != null and int(scene.state.inventory.carried.id) == 3 and scene.state.own_balance == before_buy - 18, "Reload keeps the paid-for tool and balance")
    check(scene.state.inventory.carried.get("owner") == scene.state.actor, "Paid case belongs to Mira after reload")
    var legacy := OS.get_environment("REVOLUTION_INVENTORY_LEGACY_SAVE")
    if not legacy.is_empty():
        check(scene._receive(scene.bridge.load_campaign(legacy)), "Earlier quarter campaign loads")
        check(scene.yard.inventory == null and scene.yard.block.quarter != null, "Earlier quarter keeps its original fixtures")
    scene.queue_free()
    await process_frame
    if remove_save:
        DirAccess.remove_absolute(path)
    if failures > 0:
        quit(1)
        return
    print("Inventory passed: shared cabinet, private locker, carried model, return, and SQLite")
    quit(0)

extends "res://quarter_smoke.gd"

func _confirm_registry() -> void:
    await key(KEY_E)
    await key(KEY_ENTER)

func _run() -> void:
    var scene = (load("res://main.tscn") as PackedScene).instantiate()
    root.add_child(scene)
    await frames(8)
    if scene.yard == null or not scene.state.has("cooperative"):
        quit(1)
        return
    var pawn: CharacterBody3D = scene.yard.pawn
    var quarter = scene.yard.block.quarter
    var path := OS.get_environment("REVOLUTION_COOPERATIVE_SMOKE_SAVE")
    var remove_save := path.is_empty()
    if remove_save:
        path = ProjectSettings.globalize_path("user://cooperative-smoke-%d.db" % OS.get_process_id())
    check(scene.state.cooperative.phase == "Proposed" and scene.state.cooperative.action == null, "The charter requires work before registering")
    await _workshop_shift(pawn)
    await _to_quarter(pawn, -24.8)
    check(scene.yard._interaction() == "CooperativeRegistry", "Walked to the registry")
    await key(KEY_E)
    await key(KEY_DOWN)
    await key(KEY_DOWN)
    await key(KEY_ENTER)
    check(scene.yard.console_focused and scene.state.cooperative.phase == "Proposed", "The charter page is read-only")
    check(quarter.terminals.CooperativeRegistry.screen.text.begins_with("CHARTER"), "The registry hosts a distinct charter page")
    await key(KEY_DOWN)
    await key(KEY_ENTER)
    check(scene.state.cooperative.phase == "Active" and scene.state.cooperative.members == 1, "The founder registers a new organization")
    check(scene.active_person().memberships.has(scene.state.cooperative.organization), "Founding adds Mira to the cooperative")
    var saved: Dictionary = JSON.parse_string(scene.bridge.save_campaign(path))
    check(saved.ok and scene._receive(scene.bridge.load_campaign(path)), "The founded organization survives SQLite reload")
    check(scene._receive(scene.bridge.advance_days(1)) and scene.state.cooperative.members == 2, "An eligible NPC joins")
    await _confirm_registry()
    check(scene.state.cooperative.phase == "Active" and scene.state.cooperative.members == 1 and not scene.active_person().memberships.has(scene.state.cooperative.organization), "The co-op survives the founder's departure")

    check(scene._receive(scene.bridge.load_campaign(path)), "The registered one-member campaign can be reloaded")
    await _confirm_registry()
    check(scene.state.cooperative.phase == "Dissolved" and scene.state.cooperative.members == 0, "The last member closes the co-op")
    check(scene.state.organizations.any(func(org: Dictionary) -> bool: return org.id == scene.state.cooperative.organization), "The closed organization retains its identity")
    check(scene._receive(scene.bridge.advance_days(9)) and scene.state.cooperative.action == null, "Closed membership cannot reopen on a later day")
    await key(KEY_E)
    await _capture("cooperative-closed")
    await key(KEY_ESCAPE)
    saved = JSON.parse_string(scene.bridge.save_campaign(path))
    check(saved.ok and scene._receive(scene.bridge.load_campaign(path)), "The archived history survives SQLite reload")
    check(scene.state.cooperative.phase == "Dissolved", "Reload keeps the register closed")

    var legacy := OS.get_environment("REVOLUTION_COOPERATIVE_LEGACY_SAVE")
    if not legacy.is_empty():
        var old_screen: Label3D = quarter.terminals.CooperativeRegistry.screen
        check(scene._receive(scene.bridge.load_campaign(legacy)), "The pre-cooperative quarter still opens")
        check(quarter.cooperative_root == null and not old_screen.is_inside_tree() and quarter.lending_root != null, "Earlier campaigns keep lending and unload the cooperative desk")
    scene.queue_free()
    await process_frame
    if remove_save:
        DirAccess.remove_absolute(path)
    if failures > 0:
        quit(1)
        return
    print("Cooperative passed: registration, NPC enrollment, founder exit, dissolution, and SQLite")
    quit(0)

extends "res://quarter_smoke.gd"

func _run() -> void:
    var scene = (load("res://main.tscn") as PackedScene).instantiate()
    root.add_child(scene)
    await frames(8)
    if scene.yard == null or scene.yard.block.quarter == null or not scene.state.has("lending_office"):
        quit(1)
        return
    var pawn: CharacterBody3D = scene.yard.pawn
    var quarter = scene.yard.block.quarter
    var path := OS.get_environment("REVOLUTION_LENDING_SMOKE_SAVE")
    var remove_save := path.is_empty()
    if remove_save:
        path = ProjectSettings.globalize_path("user://lending-smoke-%d.db" % OS.get_process_id())

    check(scene.state.lending_office.office_action == null, "The charter requires a recorded contribution")
    check(scene._receive(scene.bridge.advance_days(1)), "A day of work qualifies NPC residents")
    await _workshop_shift(pawn)
    check(scene.state.lending_office.office_action == "Volunteer", "The workshop contribution qualifies Mira")
    await _to_quarter(pawn, -19.2)
    check(scene.yard._interaction() == "LendingOffice", "Walked to the lending office")
    await key(KEY_E)
    check(scene.yard.prompt.anchor_top == 1.0, "Terminal controls leave the center readout clear")
    await _capture("volunteer")
    await key(KEY_ENTER)
    check(scene.state.lending_office.holder_name == "Mira Venn", "The office terminal accepts a qualified volunteer")
    var term_end: int = scene.state.lending_office.ends

    await move_axis(pawn, 0, -32.1)
    check(scene.yard._interaction() == "LendingDeputy", "Walked to the delegation desk")
    await key(KEY_E)
    await key(KEY_ENTER)
    check(scene.state.lending_office.deputy_name == "Ivo Renn", "The holder delegates to a qualified resident")
    await move_axis(pawn, 0, -19.2)
    await key(KEY_E)
    await key(KEY_ENTER)
    check(scene.state.lending_office.public_lending, "The office terminal opens visitor lending")
    await key(KEY_E)
    await key(KEY_DOWN)
    await _capture("public-lending")
    await key(KEY_ESCAPE)
    check(scene.yard.prompt.anchor_top == 0.5, "Leaving the terminal restores the nearby interaction prompt")
    var saved: Dictionary = JSON.parse_string(scene.bridge.save_campaign(path))
    check(saved.ok and scene._receive(scene.bridge.load_campaign(path)), "Lending rights survive SQLite reload")
    check(scene.state.lending_office.deputy_name == "Ivo Renn" and scene.state.lending_office.public_lending, "The save restores the deputy and visitor access")
    check(scene.terminal.text.contains("Asked them to help run lending"), "The journal remembers who Mira appointed")

    check(scene._receive(scene.bridge.advance_days(1)), "Ivo returns to his courtyard on his rest day")
    await move_axis(pawn, 0, -32.3)
    await move_axis(pawn, 2, 47.1)
    await key(KEY_F)
    check(scene.yard.notice_text.begins_with("Ivo Renn:") and scene.yard.notice_text.contains("asked me to help"), "Talk recalls the appointment after reload")
    check(scene.yard.prompt.anchor_top == 1.0, "Dialogue stays clear of the resident's nameplate")
    await _capture("shared-memory")

    check(scene._receive(scene.bridge.advance_days(term_end - int(scene.state.tick))), "The lending term reaches its expiry day")
    check(scene.state.lending_office.holder_name == null and scene.state.lending_office.deputy_name == null and not scene.state.lending_office.public_lending, "Term expiry closes public access and clears delegated authority")
    check(scene._receive(scene.bridge.advance_days(1)), "The NPC appointment phase resumes after the vacancy day")
    check(scene.state.lending_office.holder_name == "Oren Hale", "A qualified NPC fills the vacancy")
    saved = JSON.parse_string(scene.bridge.save_campaign(path))
    check(saved.ok, "The final charter history saves for replay")

    var legacy := OS.get_environment("REVOLUTION_LENDING_LEGACY_SAVE")
    if not legacy.is_empty():
        var old_screen: Label3D = quarter.terminals.LendingOffice.screen
        check(scene._receive(scene.bridge.load_campaign(legacy)), "The previous quarter campaign loads")
        check(quarter.lending_root == null and not old_screen.is_inside_tree() and scene.yard.inventory != null, "Earlier inventory survives without lending desks or labels")
    scene.queue_free()
    await process_frame
    if remove_save:
        DirAccess.remove_absolute(path)
    if failures > 0:
        quit(1)
        return
    print("Lending office passed: qualifying shift, appointed term, deputy, visitor access, expiry, and SQLite")
    quit(0)

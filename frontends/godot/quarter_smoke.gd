extends "res://civic_smoke.gd"

func _to_quarter(pawn: CharacterBody3D, x: float) -> void:
    await move_axis(pawn, 0, 5.25)
    await move_axis(pawn, 2, 47.85)
    await move_axis(pawn, 0, x)

func _workshop_shift(pawn: CharacterBody3D) -> void:
    await move_axis(pawn, 2, 10.1)
    await move_axis(pawn, 0, 6.6)
    await key(KEY_E)
    await move_axis(pawn, 0, 8.9)
    await move_axis(pawn, 2, 17.45)
    await key(KEY_E)
    await move_axis(pawn, 2, 10.1)
    await move_axis(pawn, 0, 6.6)
    await key(KEY_E)

func _capture(suffix: String) -> void:
    var prefix := OS.get_environment("REVOLUTION_QUARTER_CAPTURE_PREFIX")
    if prefix.is_empty() or DisplayServer.get_name() == "headless":
        return
    await RenderingServer.frame_post_draw
    var result := root.get_texture().get_image().save_png("%s-%s.png" % [prefix, suffix])
    check(result == OK, "Saved a rendered quarter checkpoint")

func _run() -> void:
    var scene = (load("res://main.tscn") as PackedScene).instantiate()
    root.add_child(scene)
    await frames(8)
    if scene.yard == null or scene.yard.block.quarter == null:
        quit(1)
        return
    var pawn: CharacterBody3D = scene.yard.pawn
    var quarter = scene.yard.block.quarter
    var environment: Environment = scene.yard.atmosphere.environment
    check(not environment.fog_enabled, "The entrance uses the baseline weather")
    check(is_equal_approx(quarter.assembly_hum.target_db, -80.0), "The unfunded assembly has no lamp hum")
    var ivo_look: Dictionary = scene.state.appearances["4"]
    var prior_reserve: int = scene.state.civic.treasury_stock
    var path := OS.get_environment("REVOLUTION_QUARTER_SMOKE_SAVE")
    var remove_save := path.is_empty()
    if remove_save:
        path = ProjectSettings.globalize_path("user://quarter-smoke-%d.db" % OS.get_process_id())

    await move_axis(pawn, 2, 10.1)
    await _to_quarter(pawn, -22.10)
    await frames(45)
    check(environment.fog_enabled and is_equal_approx(environment.fog_density, 0.004), "The courtyard blends into its authored atmosphere")
    await key(KEY_V)
    check(pawn.third_person, "Quarter remains traversable in third person")
    await move_axis(pawn, 2, 42.05)
    await key(KEY_E)
    check(scene.yard.notice_text.contains("Complete a paid workshop shift"), "Read Mira's notice from inside her home")
    check(quarter.contains(pawn.position) and quarter.home_signs[0].text == "YOUR HOME", "Residence address follows the active actor")
    await _capture("home")

    await move_axis(pawn, 2, 47.85)
    await move_axis(pawn, 0, 5.25)
    await _workshop_shift(pawn)
    check(scene.state.workshop.status == "ClosedToday" and scene.state.quarter.can_vote, "Existing workshop shift grants a quarter vote")

    await _to_quarter(pawn, -23.0)
    await key(KEY_V)
    await move_axis(pawn, 2, 51.05)
    check(scene.yard._interaction() == "WorkshopLamps", "Assembly station offers the nearby project choice")
    await key(KEY_E)
    check(scene.yard.console_focused and scene.state.quarter.own_vote == null, "Focusing the assembly terminal does not vote")
    await _capture("ballot")
    await key(KEY_DOWN)
    await key(KEY_ENTER)
    check(scene.state.quarter.own_vote == null, "Assembly status page cannot cast a ballot")
    await key(KEY_ESCAPE)
    check(pawn.eyes.is_current() and scene.state.quarter.own_vote == null, "Cancel restores the camera without casting a ballot")
    await key(KEY_E)
    await key(KEY_ENTER)
    check(scene.state.quarter.own_vote == "WorkshopLamps" and not scene.state.quarter.can_vote, "Assembly ballot is exclusive")
    var saved: Dictionary = JSON.parse_string(scene.bridge.save_campaign(path))
    check(saved.ok and scene._receive(scene.bridge.load_campaign(path)), "Open ballot survives SQLite reload")
    check(scene.state.quarter.own_vote == "WorkshopLamps", "The reloaded campaign keeps Mira's vote")
    pawn.rotation.y = PI
    await _capture("unfunded")
    scene._receive(scene.bridge.advance_days(int(scene.state.quarter.closes_day - scene.state.tick)))
    check(scene.state.quarter.resolution == {"Built": "WorkshopLamps"} and quarter.lamps.visible and not quarter.shelves.visible, "The funded project changes the assembly fixtures")
    check(scene.state.quarter.lamps_votes == 2 and scene.state.quarter.shelves_votes == 1, "Two eligible NPC residents also vote")
    check(scene.state.civic.treasury_stock == prior_reserve - 2, "Assembly materials come from the civic reserve")
    await frames(36)
    check(is_equal_approx(quarter.assembly_hum.volume_db, -29.0), "The funded lamps fade in their positional hum")
    await _capture("funded")
    saved = JSON.parse_string(scene.bridge.save_campaign(path))
    check(saved.ok and scene._receive(scene.bridge.load_campaign(path)), "Funded project saves and restores")
    check(quarter.lamps.visible, "Funded fixture stays visible after reload")
    check(is_equal_approx(quarter.assembly_hum.target_db, -29.0), "Reload reapplies the assembly's powered hum")

    check(scene._receive(scene.bridge.initialize_district_v7(42)), "Starting another campaign resets the assembly")
    scene._receive(scene.bridge.advance_days(1))
    var oren: Node3D = scene.yard.block.street_residents.get(2)
    check(oren != null and quarter.contains(oren.position) and oren.label.text.contains("Home courtyard"), "Oren appears outside his home on his rest day")
    if not OS.get_environment("REVOLUTION_QUARTER_CAPTURE_PREFIX").is_empty() and DisplayServer.get_name() != "headless":
        pawn.rotation.y = 0
        await move_axis(pawn, 2, 47.65)
        await move_axis(pawn, 0, -27.20)
        await _capture("rest-day")
    scene._receive(scene.bridge.advance_days(1))
    var ivo: Node3D = scene.yard.block.street_residents.get(4)
    check(ivo != null and quarter.contains(ivo.position) and ivo.label.text.contains("Home courtyard"), "Ivo's rest day projects his own public path")
    check(ivo != null and ivo.figure.appearance == ivo_look, "The same Ivo moves from work to the courtyard")
    check(oren == null or not quarter.contains(oren.position) or oren.is_queued_for_deletion(), "Oren no longer appears at home on a work day")
    scene._receive(scene.bridge.advance_days(int(scene.state.quarter.closes_day - scene.state.tick)))
    check(scene.state.quarter.resolution == {"Built": "MeetingShelves"} and quarter.shelves.visible and not quarter.lamps.visible, "The NPC tie-break installs the alternative physical project")
    await frames(36)
    check(is_equal_approx(quarter.assembly_hum.volume_db, -80.0) and not quarter.assembly_hum.playing, "The shelves leave the lamp emitter silent")

    var legacy := OS.get_environment("REVOLUTION_QUARTER_LEGACY_SAVE")
    if not legacy.is_empty():
        var old_sign: Label3D = quarter.home_signs[0]
        var old_hum: AudioStreamPlayer3D = quarter.assembly_hum
        check(scene._receive(scene.bridge.load_campaign(legacy)), "Earlier district campaign loads")
        check(scene.yard.block.quarter == null and scene.yard.block.plaza.west_gate.visible, "Earlier campaigns keep the original west wall")
        check(not old_sign.is_inside_tree(), "Earlier campaigns remove quarter labels with their rooms")
        check(not old_hum.is_inside_tree() and old_hum.stream == null, "Earlier campaigns remove the assembly sound source")
        await frames(45)
        check(not environment.fog_enabled, "Removing the quarter returns to the baseline atmosphere")
    scene.queue_free()
    await process_frame
    if remove_save:
        DirAccess.remove_absolute(path)
    if failures > 0:
        quit(1)
        return
    print("Workers' Quarter passed: homes, paid shift, local ballot, NPC votes, reserve, and SQLite")
    quit(0)

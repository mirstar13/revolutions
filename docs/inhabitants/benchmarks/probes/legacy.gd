extends "res://workshop_smoke.gd"

func _run() -> void:
    var slot := OS.get_environment("V4_SAVE")
    if not slot.is_absolute_path() or not FileAccess.file_exists(slot) or FileAccess.file_exists(slot + ".after.db"):
        push_error("Use V4_SAVE with the absolute path of a fresh copy of the archived v4 save")
        quit(1)
        return
    var game = preload("res://main.tscn").instantiate()
    root.add_child(game)
    await frames(30)
    check(game.state.campaign.version == 7 and not game.population.bodies.is_empty() and game.spaces.approach != null, "V7 live bodies and quay notice")
    var previous := OS.get_environment("VELIN_V5_START_SAVE")
    if previous:
        check(game._receive(game.bridge.load_campaign(previous),false,true), "Load actual v5")
        await frames(8)
        check(game.state.campaign.version == 5 and not game.population.bodies.is_empty(), "V5 live bodies")
        check(not game.state.has("shift") and not game.spaces.approach,"V5 has no incident contact")
    var start_version := int(game.state.campaign.version)
    if OS.get_cmdline_user_args().has("--inspect-residents"):
        if not game.resident_inspector:
            push_error("Use the debug extension for the resident inspector check")
            quit(1)
            return
        await key(KEY_F1)
        check(game.resident_inspector.visible and game.resident_inspector.label.text.contains(game.active_person().name), "Inspect district residents and identify the player")
        await key(KEY_TAB)
        check(game.journal.visible and not game.resident_inspector.visible, "Journal controls stay accessible")
        await key(KEY_F1)
        check(not game.resident_inspector.visible, "Keep journal clear")
        await key(KEY_TAB)
        await key(KEY_F1)
        check(game.resident_inspector.visible, "Inspect before switching campaigns")
    check(game._receive(game.bridge.load_campaign(slot),false,true), "Load actual v4")
    await frames(8)
    if game.resident_inspector:
        check(not game.resident_inspector.visible, "Discard previous campaign overlay")
    check(game.state.campaign.version == 4 and not game.state.has("routines") and game.population.bodies.is_empty(), "No live routine")
    check(game.state.tick == 0 and game.state.actor == 1 and game.state.space == "workshop.office" and game.spaces.room != null and game.state.workshop.status == "PackBatch", "Indoor reservation and actor")
    await key(KEY_X)
    check(game.state.space == "clinic.street" and game.state.workshop.status == "PackBatch", "V4 return crossing")
    print("v4 actor=",game.state.actor," space=",game.state.space," reservation=",game.state.workshop.status)
    await frames(3520)
    check(game.state.tick == 0, "Stay on same day before 60s")
    await frames(100)
    check(game.state.tick == 1 and game.population.accepted == 0 and game.population.bodies.is_empty(), "V4 day on legacy clock")
    check(JSON.parse_string(game.bridge.save_campaign(slot + ".after.db")).ok, "Resave")
    if failures == 0:
        if game.resident_inspector: print("Closed the inspector for the journal and legacy load")
        print("Loaded the v4 indoor job into a running v%d scene, crossed, advanced one legacy day and saved under v4" % start_version)
    quit(1 if failures else 0)

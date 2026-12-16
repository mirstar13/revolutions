extends "res://workshop_smoke.gd"
# Run the production district with an optimized extension and a requested
# inspector. A release extension must never register those debug methods.
func _run() -> void:
    var game = preload("res://main.tscn").instantiate()
    root.add_child(game)
    await frames(10)
    for api in ["review_appearances", "transaction_samples", "inspect_residents"]:
        check(not game.bridge.has_method(api), "No developer method in release: "+api)
    check(not game.resident_inspector,"The debug switch has no effect")
    check(game.state.actor==1 and game.state.campaign.version==6, "Start with Mira in v6")
    check(game.state.routines.local.size()==3 and not game.state.routines.has("agents"), "Scoped exterior only")
    check(not game.state.shift.has("local") and not game.state.shift.has("report"), "Unlearned incident withheld")
    for step in 14580:
        if game.state.tick >= 1 or game.population.halted: break
        await physics_frame
    check(game.state.tick==1 and game.population.accepted==80 and game.population.rejected==0, "One day")
    var slot := OS.get_environment("RELEASE_CHECK_SLOT")
    check(JSON.parse_string(game.bridge.save_campaign(slot)).ok,"Save the released campaign")
    print("Release extension day=",game.state.tick," accepted=",game.population.accepted,
        " rejected=",game.population.rejected," crossings=",game.population.crossings)
    game.queue_free()
    await frames(2)
    if not failures: print("Release activity check passed")
    quit(1 if failures else 0)

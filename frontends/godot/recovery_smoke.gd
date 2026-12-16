extends "res://continuity_smoke.gd"
## Fault injection at the frontend boundary, using the real campaign and validator.

func ledger() -> Dictionary:
    return JSON.parse_string(game.bridge.inspect_residents()).value

func _run() -> void:
    game = preload("main.tscn").instantiate()
    root.add_child(game)
    var bridge = game.bridge
    var pop = game.population
    check(game._receive(bridge.cross_connection("workshop.stairs","workshop.office",420,1010)), "Enter Works")
    await step_to(25)
    var saved_step: Dictionary = game.state.routines
    await step_to(26)
    var before := ledger()
    var progress: int = row(2).activity.task.progress
    var worker = pop.bodies[2]
    check(worker.row.performing and worker.row.place == "Packing" and progress > 0, "In progress")
    # Simulate delivery of an old view after Rust has already committed.
    game.state.routines = saved_step
    pop.step(game)
    check(pop.retrying and not pop.halted and pop.rejected == 1, "Recover a stale interval once")
    check(not is_instance_valid(worker) and ledger() == before, "Only the transient body was discarded")
    await frames(30)
    check(game.state.routines.interval == 26 and pop.bodies[2].row.performing, "Rebuild at accepted contact")
    check(ledger() == before and not game.state.routines.has("agents"), "No immediate submission or private view")
    await step_to(27)
    check(row(2).activity.task.progress == progress+1 and not pop.retrying, "Exactly one step after refresh")

    # Two consecutive stale views must exhaust the automatic retry budget.
    before = ledger()
    game.state.routines = saved_step
    pop.step(game)
    await frames(6)
    game.state.routines = saved_step
    game.observe = true
    pop.step(game)
    check(pop.halted and game.journal.visible and game.clock_recovery.is_visible_in_tree(), "Visible pause")
    check(not game.observe and not game.time_controls.visible and not game.close_journal.visible and game.yard.paused, "No automatic skip")
    await key(KEY_TAB)
    await frames(390)
    check(game.journal.visible and pop.rejected == 3 and ledger() == before, "No retries or settlement while paused")
    game.retry_clock.pressed.emit()
    await frames(8)
    check(not pop.halted and not game.journal.visible and ledger() == before, "Retry only rebuilds")
    await step_to(28)
    check(row(2).activity.task.progress == progress+2, "Reservation and progress retained")

    # A bad physical checkpoint with an up-to-date projection is not stale.
    before = ledger()
    check(JSON.parse_string(bridge.save_campaign(slot)).ok, "Save clean checkpoint")
    for attempt in 2:
        pop.bodies[2].position.x += 100.0
        pop.step(game)
        check(pop.halted and game.retry_clock.is_visible_in_tree() and not pop.last_error.is_empty(), "Invalid movement requires intervention")
        await frames(12)
        check(ledger() == before and pop.rejected == 4+attempt, "Rejection is atomic")
        game.retry_clock.pressed.emit()
        await frames(5)
    check(game._receive(bridge.advance_days(1)), "Explicit settlement after recovery")
    var settled := ledger()
    var snapshot: String = bridge.snapshot()
    check(game._receive(bridge.load_campaign(slot),false,true), "Return to the checkpoint")
    await frames(5)
    pop.bodies[2].position.x += 100.0
    pop.step(game)
    check(pop.halted and game._receive(bridge.load_campaign(slot),false,true), "Load the untouched checkpoint while paused")
    check(not pop.halted and not pop.retrying and game.close_journal.visible and not game.clock_recovery.visible, "Load clears recovery")
    await key(KEY_TAB)
    check(game._receive(bridge.advance_days(1)), "Control settlement")
    check(ledger() == settled and str(bridge.snapshot()) == snapshot, "Same events, production, balance and custody as clean run")
    DirAccess.remove_absolute(slot)
    game.queue_free()
    await process_frame
    if not failures: print("Resident clock recovery passed")
    quit(1 if failures else 0)

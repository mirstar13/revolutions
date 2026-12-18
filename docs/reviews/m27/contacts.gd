extends "res://incident_smoke.gd"
## M2.7H observation only. Run at fixed 60 Hz with isolated user data.
## Print what happens, without making today's combat behavior a regression target.

func _run() -> void:
    out = "" # Only process-specific temporary checkpoints, removed by finish().
    game = launch.instantiate()
    root.add_child(game)
    await frames(10)
    pawn = game.yard.pawn
    session = game.bridge

    await walk(2, 11.3)
    await aim(Vector3(-0.6, 2.1, 26))
    await click()
    print("Street click: ", game.yard.notice_text)
    for i in 12:
        var ada = game.population.bodies.get(5)
        print("Interval ", game.state.routines.interval, " street IDs ", game.population.bodies.keys(),
            " Ada ", [ada.position, ada.row.place] if ada else "off floor")
        await frames(180)

    await approach()
    if failures:
        await finish()
        return
    await key(KEY_E)
    var shift = game.spaces.shift
    check(shift.phase == "Begin", "Accepted issue on the ordinary route")
    checkpoint("slip")
    if failures:
        await finish()
        return
    await frames(660)
    print("After waiting at ", pawn.position, " alert ", shift.alert)
    for i in 3:
        if shift.phase != "Begin": break
        await aim(shift.guard.global_position + Vector3.UP)
        await click()
        await frames(24)
        print("Click ", i + 1, " at ", pawn.position, " phase ", shift.phase,
            " stagger ", shift.stagger, " alert ", shift.alert)

    await restore("slip")
    shift = game.spaces.shift
    await aim(shift.rail.global_position)
    await click()
    print("Rail first: broken ", shift.rail.broken, " phase ", shift.phase)

    for target in [-1.26, -1.15]:
        await restore("slip")
        shift = game.spaces.shift
        await walk(2, 1.4)
        for i in 235:
            if shift.warning: break
            await physics_frame
        check(shift.warning, "Visible warning at the test point")
        if failures: break
        await walk(0, target)
        await frames(55)
        print("Mark ", shift.warning_mark.mesh.get_aabb(), " capsule radius ", pawn.collision.shape.radius,
            " displacement ", pawn.global_position - shift.warned_at, " alert ", shift.alert)
        await frames(240)
        print("Resolution ", shift.phase, " condition ", game.local_condition)
        if shift.phase == "Overrun":
            await walk(0, 0)
            await walk(2, 7.5)
            await key(KEY_X)
            print("Returned to ", game.state.space, " HUD ", game.yard.hud.text, " condition ", game.local_condition)
    await finish()

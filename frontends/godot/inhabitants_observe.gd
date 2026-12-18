extends "res://workshop_smoke.gd"
## Leave Mira at the real arrival point. No input, skipping days or camera
## control after setup. Run one to seven days on any supported floor.

func _run() -> void:
    var game = preload("main.tscn").instantiate()
    root.add_child(game)
    var space := OS.get_environment("WATCH_SPACE")
    if space.is_empty(): space = game.state.spatial.exterior
    var days := clampi(OS.get_environment("WATCH_DAYS").to_int(),1,7)
    var path := OS.get_environment("WATCH_SAVE")
    var portals := {
        "clinic.street":[], "clinic.intake":["clinic.entry"], "workshop.office":["workshop.stairs"],
        "court.1":["court.entry"], "court.2":["court.entry","court.stairs"]
    }
    if not portals.has(space):
        push_error("Unsupported floor "+space)
        quit(1)
        return
    for portal in portals[space]:
        for link in game.spaces.exits:
            if link.id != portal: continue
            var point: Dictionary = link.from.at
            check(game._receive(game.bridge.cross_connection(link.id,link.to.space,int(point.x),int(point.z))),"Enter "+link.to.space)
            break
    await observe(game,space,days,path)

func observe(game: Node3D, space: String, days: int, path: String) -> void:
    check(game.state.space==space and game.state.actor==1,"Observer in place")
    await frames(6)
    var population = game.population
    for d in days:
        var peak := 0
        var paths: int = population.navigation.requests
        var transactions: int = population.accepted
        var crossings: int = population.crossings
        for frame in 14580:
            if game.state.tick>d or population.halted: break
            peak = maxi(peak, population.bodies.size())
            await physics_frame
        var snapshot: Dictionary = JSON.parse_string(game.bridge.inspect_residents()).value
        var completed := 0
        var failed := 0
        for resident in snapshot.agents:
            completed += int(resident.activity.completions)
            failed += int(resident.activity.failures)
            if resident.activity.failures:
                print("Failure for ", resident.id," ",resident.activity)
        print("RESIDENT_WATCH ",JSON.stringify({"floor":space,"day":snapshot.day,
            "commands_to_date":snapshot.commands,"events_to_date":snapshot.events,
            "completions_to_date":completed,"failed_to_date":failed,"peak_bodies":peak,
            "batches":population.accepted-transactions,"crossings":population.crossings-crossings,
            "paths":population.navigation.requests-paths,"rejected":population.rejected}))
        check(snapshot.day==d+1 and population.accepted-transactions==80 and failed==0 and population.rejected==0,"Observed an uninterrupted day")
        if failures: break
    if not path.is_empty():
        check(JSON.parse_string(game.bridge.save_campaign(path)).ok,"Save observed world for CLI replay")
    game.queue_free()
    await frames(4)
    if not failures: print("Unattended district passed")
    quit(1 if failures else 0)

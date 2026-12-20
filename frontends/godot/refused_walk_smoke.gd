extends "res://seamless_smoke.gd"
## Give the presentation a future revision. A real sweep must be refused.
## Back out under collision, then retry with the ordinary clock projection.

func _run() -> void:
    await start()
    await walk(0,11)
    await walk(-2.75,24.95,true)
    await face(-2.75,29)
    await key(KEY_E)
    await frames(30)
    var beat: int = game.population.accepted
    for i in 190:
        if game.population.accepted>beat: break
        await physics_frame
    var before: String = game.bridge.snapshot()
    game.state.routines.revision += 1
    Input.action_press(&"yard_forward")
    await frames(48)
    Input.action_release(&"yard_forward")
    await frames(10)
    var walk_map = game.spaces.walk
    check(walk_map.rejected==1 and walk_map.retried==0 and walk_map.stops.has(0),"One refused physical approach")
    check(actor.position.z>26 and actor.position.z<26.36 and spaces.is_empty(),"Fallback stop held without reset")
    check(before==game.bridge.snapshot(),"No strategic write on refusal")
    await walk(-2.75,24.95,false,true)
    check(walk_map.stops.is_empty(),"Reversal clears the stop")
    for i in 190:
        if game.population.accepted>beat+1: break
        await physics_frame
    await walk(-2.75,27.23)
    await walk(-2.75,24.65)
    check(spaces==["clinic.intake","clinic.street"],"Rearmed passage after backing up")
    await finish("refusal",1)

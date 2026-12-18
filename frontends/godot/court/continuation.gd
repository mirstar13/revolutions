extends RefCounted
## Local pose in the same SQLite transaction as its verified world.
## Only an explicit load restores transforms. Commands resume from Rust.

static func xyz(p: Vector3) -> Array:
    return [p.x,p.y,p.z]

static func point(p: Array) -> Vector3:
    return Vector3(p[0],p[1],p[2])

static func body(actor: CharacterBody3D, space: String, history := {}) -> Dictionary:
    var observations := {}
    for link in history:
        observations[link] = xyz(Vector3(history[link]))
    return {"feet":xyz(actor.global_position), "yaw":actor.rotation.y,
        "velocity":xyz(actor.velocity), "space":space, "samples":observations}

static func capture(game: Node3D) -> String:
    var pawn = game.yard.pawn
    var walk = game.spaces.walk
    var peer = game.yard.companion
    var partner := {}
    if peer:
        partner = body(peer,game.state.companion.space,walk.last[1])
        partner.trail = peer.footsteps.map(xyz)
        partner.last_step = xyz(peer.last_step)
    var doors := {}
    for id in walk.rooms:
        var floor = walk.rooms[id]
        doors[id] = floor.doors.map(func(d): return [d.open,d.fraction])
    var agents: Dictionary = game.population.resume.duplicate(true)
    if not game.population.pending:
        for id in game.population.bodies:
            var resident = game.population.bodies[id]
            var saved := body(resident,resident.row.position.space)
            if resident.before.is_finite(): saved.before = xyz(resident.before)
            if resident.after.is_finite(): saved.after = xyz(resident.after)
            agents[str(id)] = saved
    var cast = game.spaces.shift
    var incident := {"guard":xyz(cast.guard.position),"worker":xyz(cast.worker.position),
        "patrol":cast.patrol_clock,"heat":cast.heat,"alert":cast.alert,"stagger":cast.stagger,
        "warning":cast.warning,"at":xyz(cast.warned_at),"recovery":cast.recovery,
        "stowed":cast.stowed,"walking":cast.walking_out,"lane":cast.lane,
        "cases":[],"held":cast.debris_cases.find(cast.handling.held)}
    for item in cast.debris_cases:
        incident.cases.append([xyz(item.position),xyz(item.rotation),xyz(item.linear_velocity)])
    var remainder: float = game.district_elapsed-game.state.routines.interval*game.state.routines.seconds
    return JSON.stringify({"version":1,"actor":int(game.state.actor),
        "player":body(pawn,game.state.space,walk.last[0]),"partner":partner,
        "low":pawn.crouched,"pitch":pawn.head.rotation.x,"third":pawn.third_person,
        "doors":doors,"agents":agents,"shift":incident,"elapsed":remainder},"",true,true)

static func restore_body(actor: CharacterBody3D, saved: Dictionary, history := {}) -> void:
    actor.global_position = point(saved.feet)
    actor.rotation.y = saved.yaw
    actor.velocity = point(saved.velocity)
    for link in saved.samples:
        history[link] = Vector3i(point(saved.samples[link]))

static func restore(game: Node3D, data: Dictionary) -> void:
    var walk = game.spaces.walk
    var pawn = game.yard.pawn
    if pawn.fall_time > 0: pawn.body_mesh.stop_fall()
    restore_body(pawn,data.player,walk.last[0])
    pawn.head.rotation.x = data.pitch
    pawn.crouched = data.low
    pawn.collision.shape.height = 1.24 if data.low else 1.70
    pawn.collision.position.y = pawn.collision.shape.height*.5
    pawn.head.position.y = 1.15 if data.low else 1.58
    pawn.set_third_person(data.third)
    var peer = game.yard.companion
    if peer:
        restore_body(peer,data.partner,walk.last[1])
        peer.footsteps.assign(data.partner.trail.map(point))
        peer.last_step = point(data.partner.last_step)
    for id in walk.rooms:
        var floor = walk.rooms[id]
        for i in floor.doors.size():
            var saved: Array = data.doors[id][i]
            floor.restore_door(floor.doors[i],saved[0],saved[1])
    game.population.resume = data.agents
    game.district_elapsed += clampf(data.elapsed,0,game.state.routines.seconds)
    var cast = game.spaces.shift
    var saved: Dictionary = data.shift
    cast.guard.position = point(saved.guard)
    cast.worker.position = point(saved.worker)
    cast.patrol_clock = saved.patrol
    cast.heat = saved.heat
    cast.alert = saved.alert
    cast.stagger = int(saved.stagger)
    cast.warning = saved.warning
    cast.warned_at = point(saved.at)
    cast.warning_mark.position = cast.to_local(cast.warned_at) + Vector3.UP*.025
    cast.warning_mark.visible = cast.warning
    cast.recovery = saved.recovery
    cast.stowed = saved.stowed
    cast.walking_out = saved.walking
    cast.lane = saved.lane
    cast.project()
    for i in cast.debris_cases.size():
        var item = cast.debris_cases[i]
        item.position = point(saved.cases[i][0])
        item.rotation = point(saved.cases[i][1])
        item.linear_velocity = point(saved.cases[i][2])
        if i==saved.held and cast.equipped and cast.handling.grab(item):
            cast.handling.hold_distance = .56
    cast.update_grip()

static func restore_resident(actor: CharacterBody3D, saved: Dictionary) -> void:
    if saved.space != actor.row.position.space: return
    restore_body(actor,saved)
    actor.previous = actor.position
    if saved.has("before"): actor.before = point(saved.before)
    if saved.has("after"):
        actor.after = point(saved.after)
        actor.status = "Arrived"

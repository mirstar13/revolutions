extends RefCounted
## One body per active person across all connected floors. A single batch
## acknowledges all contacts, including those outside the camera frustum.
const Body = preload("body.gd")
const Navigation = preload("navigation.gd")
var navigation := Navigation.new()
var grids := {}
var bodies := {}
var resume := {}
var space := ""
var pending := false
var accepted := 0
var rejected := 0
var crossings := 0
var transaction_us := 0
var execution_us := 0
var projection_us := 0
var halted := false
var retrying := false
var last_error := ""

func neighbours(game: Node3D, actor: Body) -> PackedVector3Array:
    var positions := PackedVector3Array([game.yard.pawn.position])
    var follower = game.yard.companion
    if follower and follower.mounted: positions.append(follower.position)
    for other in bodies.values():
        if other != actor and other.visible: positions.append(other.position)
    return positions

func discard_bodies() -> void:
    for actor in bodies.values():
        actor.free()
    bodies.clear()
    resume.clear()
    pending = true

func project(game: Node3D, restored: bool) -> void:
    var started := Time.get_ticks_usec()
    var current: String = game.state.get("space", "")
    if restored or space == "" or (current != space and (not game.spaces.walk or grids.is_empty())):
        discard_bodies()
    space = current
    var observed := {}
    for row in game.state.get("routines",{}).get("local",[]):
        var id := int(row.id)
        observed[id] = true
        if bodies.has(id) and bodies[id].rig.appearance != row.appearance:
            bodies[id].free()
            bodies.erase(id)
        var grid: Navigation = grids.get(row.position.space, navigation)
        if bodies.has(id):
            bodies[id].sync(row, grid)
        elif not pending:
            var body := Body.new()
            game.add_child(body)
            body.mount(row, grid, neighbours(game,body))
            bodies[id] = body
        if game.spaces.walk and bodies.has(id):
            var route: Dictionary = game.yard.block.courtyard.get(id,{})
            bodies[id].courtyard(route,grid)
            if not route.is_empty(): game.yard.block.walkers[id] = bodies[id]
    for id in bodies.keys():
        if not observed.has(id):
            bodies[id].free()
            bodies.erase(id)
    projection_us += Time.get_ticks_usec() - started

func execute(game: Node3D, delta: float) -> void:
    if not game.state.has("routines") or halted: return
    var start := Time.get_ticks_usec()
    if pending:
        grids.clear()
        if game.spaces.walk:
            navigation.build(game, game.state.spatial.exterior)
            for id in game.spaces.walk.rooms:
                var grid := Navigation.new()
                grid.build(game, id)
                grids[id] = grid
        else:
            navigation.build(game)
        pending = false
        project(game, false)
        for id in resume:
            var actor = bodies.get(int(id))
            if actor: preload("../court/continuation.gd").restore_resident(actor,resume[id])
        resume.clear()
    var planned := false
    for actor: Body in bodies.values():
        if not planned and actor.status == "Planning":
            actor.plan(grids.get(actor.row.position.space, navigation),neighbours(game,actor))
            planned = true
        actor.execute(game.spaces.walk if game.spaces.walk else game.spaces.room, delta)
    execution_us += Time.get_ticks_usec() - start

# Only a demonstrably stale projection earns one automatic rebuild. A
# rejection against a current projection needs an explicit journal action.
func refresh(game: Node3D, manual := false) -> bool:
    if not manual and retrying: return false
    var encoded: String = game.bridge.snapshot()
    var snapshot: Dictionary = JSON.parse_string(encoded)
    if not snapshot.ok or not snapshot.value.has("routines"): return false
    var fresh: Dictionary = snapshot.value
    if fresh.actor != game.state.actor: return false
    if not manual and fresh.space == space and fresh.tick == game.state.tick and fresh.routines == game.state.routines:
        var stale: bool = fresh.routines.local.size() != bodies.size()
        for row in fresh.routines.local:
            var body = bodies.get(int(row.id))
            if not body or body.row != row: stale = true
        if not stale: return false
    discard_bodies()
    if not game._receive(encoded): return false
    # Give the new bodies a full interval. Never resend old contacts or
    # carry elapsed time into the strategic skip path.
    game.district_elapsed = fresh.routines.interval * fresh.routines.seconds
    retrying = true
    halted = false
    return true

func step(game: Node3D) -> void:
    if pending or halted: return
    var contacts := {}
    for actor: Body in bodies.values():
        if actor.row.place != null: contacts[str(actor.id)] = actor.sample()
    var frame := {"space":space,"interval":int(game.state.routines.interval),
        "day":int(game.state.tick),"samples":contacts}
    var start := Time.get_ticks_usec()
    var result: Dictionary = JSON.parse_string(game.bridge.step_residents(JSON.stringify(frame)))
    transaction_us += Time.get_ticks_usec() - start
    if not result.ok:
        last_error = result.error
        rejected += 1
        if not refresh(game):
            halted = true
            game.pause_resident_clock()
        return
    retrying = false
    last_error = ""
    accepted += 1
    for sample in contacts.values():
        if sample.status is Dictionary and (sample.status.has("Cross") or sample.status.has("Passage")):
            crossings += 1
    game.state.routines = result.value
    project(game, false)

func counts(game: Node3D) -> Vector3i:
    var physical := bodies.size()
    var light := 0
    var follower = game.yard.companion
    if follower and follower.mounted:
        if follower.mode() == "Following": physical += 1
        else: light += 1
    # The two assigned people use the active encounter rig in this space.
    if game.spaces.shift: physical += 2
    if game.spaces.walk or not game.spaces.room:
        light += game.yard.block.street_residents.size()
        if game.yard.block.plaza.steward: light += 1
    return Vector3i(physical, light, game.state.people.size()-1-physical-light)

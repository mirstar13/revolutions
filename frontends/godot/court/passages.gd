extends RefCounted
## Physical district, with one authored transform per room. Never owns the pawn.
const Rooms = preload("rooms.gd")
var rooms := {}
var links := {}
var last := [{}, {}]
var accepted := 0
var followed := 0
var rejected := 0
var retried := 0
var stops := {}
var shoulder_tuck := 0.0
var last_feet := Vector3.INF
var last_look := Vector2.ZERO
var probe := PhysicsShapeQueryParameters3D.new()
var slip_bar: StaticBody3D

static func metres(cm: Array) -> Vector3:
    return Vector3(cm[0], cm[1], cm[2]) * .01

func build(game: Node3D) -> void:
    var layout: Dictionary = game.state.spatial
    var geometry: Dictionary = layout.geometry
    for link in layout.connections:
        if not geometry.openings.has(link.id): continue
        var opening: Dictionary = geometry.openings[link.id]
        links[link.id] = {"a":link.ends[0].space, "b":link.ends[1].space,
            "at":metres(opening.center), "sign":int(opening.normal_z), "half":opening.width*.005, "run":opening.run*.01}
    for definition in layout.rooms:
        if not geometry.rooms.has(definition.id): continue
        var placement: Dictionary = geometry.rooms[definition.id]
        var floor := Rooms.new()
        rooms[definition.id] = floor
        floor.name = definition.id.replace(".", "_")
        floor.position = metres(placement.origin)
        if placement.half_turn: floor.rotation.y = PI
        game.add_child(floor)
        floor.furnish(game.yard, definition, game.state, links)

func access(game: Node3D) -> void:
    var slip: Rooms = rooms["salt.house"]
    var leaf: Dictionary = slip.doors.front()
    # The quay has a separate staff-only safety rail. It also guards an
    # already open leaf when Neri rejoins the party out on the quay.
    if not slip_bar:
        slip_bar = StaticBody3D.new()
        slip.add_child(slip_bar)
        slip_bar.position = leaf.at + Vector3(0,0,.18)
        slip.box(Vector3(0,1.1,0),Vector3(leaf.width, .25,.1),"ochre",false,slip_bar)
        for i in 7:
            slip.box(Vector3(-.94+i*.31,1.1,.06),Vector3(.1,.23,.012),"steel",false,slip_bar).rotation.z = -.35
        game.yard._collision_box(slip_bar,Vector3.UP*1.14,Vector3(leaf.width,2.28,.1))
    leaf.locked = game.yard.companion != null and game.yard.companion.mode() == "Following"
    slip_bar.visible = leaf.locked
    slip_bar.collision_layer = 1 if leaf.locked else 0

func clear() -> void:
    for index in stops.keys(): remove_stop(index)
    for floor in rooms.values():
        floor.free()
    rooms.clear()

func district(space: String, local: Vector3) -> Vector3:
    return rooms[space].to_global(local) if rooms.has(space) else local

# Only an explicit load of a strategic save without a journal pose needs
# these fallback positions. Both actors keep Rust's own floor assignment.
func arrival(space: String) -> Vector3:
    var at := {"clinic.intake":Vector3(2.75,.02,27.8),"court.1":Vector3(-28.2,.02,44.55),
        "court.2":Vector3(-28.2,.02,38),"workshop.office":Vector3(4.25,.02,10.45),
        "salt.house":Vector3(0,.02,11.8)}
    return district(space,at[space])

func height(space: String, at: Vector3) -> float:
    for link in links.values():
        if link.a == space and link.run > 0 and absf(at.x-link.at.x)<=link.half:
            return link.at.y*clampf(1.0-(at.z-link.at.z)/link.run,0,1)
    return rooms[space].base if rooms.has(space) else 0.0

func local_point(space: String, world: Vector3) -> Vector3:
    return rooms[space].to_local(world) if rooms.has(space) else world

# Give the chase boom room below each lintel. Approach by distance on
# either side, with a limited extension rate after an occluder clears.
func follow(pawn: CharacterBody3D, delta: float) -> void:
    var clearance := 5.0
    for floor in rooms.values():
        var here: Vector3 = floor.to_local(pawn.global_position)
        if floor.glazing:
            clearance = minf(clearance,(here+pawn.head.position).distance_to(floor.glazing.position))
        for door in floor.doors:
            clearance = minf(clearance,here.distance_to(door.at))
    var flight_clearance := 5.0
    for link in links.values():
        if link.run == 0: continue
        var bottom: Vector3 = link.at + Vector3(0,-link.at.y,link.run)
        var point := Geometry3D.get_closest_point_to_segment(pawn.global_position,bottom,link.at)
        flight_clearance = minf(flight_clearance,point.distance_to(pawn.global_position))
    var open := smoothstep(1.65,4.7,minf(clearance,flight_clearance))
    var boom: SpringArm3D = pawn.chase_arm
    # Beside a stringer the full 27 cm shoulder offset starts the arm's
    # 16 cm probe inside the rail. Ease inward before reaching the flight.
    var along := smoothstep(.5,.9,absf(cos(pawn.rotation.y)))
    boom.position.x = lerpf(.27,.12,along*(1.0-smoothstep(1.15,2.1,flight_clearance)))
    # A shoulder sliding along masonry can put the probe inside a post
    # as the capsule rounds it. Tuck the pivot over the pawn first.
    var sliding := open>0 and pawn.is_on_wall()
    shoulder_tuck = move_toward(shoulder_tuck,1.0 if sliding else 0.0,delta*(7.0 if sliding else 1.6))
    boom.position.x = lerpf(boom.position.x,.03,shoulder_tuck)
    boom.position.z = .2*shoulder_tuck
    open = minf(open,1.0-shoulder_tuck)
    boom.rotation.x = lerpf(-.065,-.22,open)
    boom.position.y = lerpf(.18,.30,open)
    var desired := lerpf(1.48,3.2,open)
    boom.spring_length = minf(desired, boom.get_hit_length() + delta*4.5)
    var look := Vector2(pawn.rotation.y,pawn.head.rotation.x)
    if pawn.third_person and last_feet.is_finite():
        # Predict corners during a turn. Begin retracting before the camera
        # reaches a wall. The actual SpringArm cast still has final say.
        var motion := pawn.global_position - last_feet
        var turn := Vector2(angle_difference(last_look.x,look.x), look.y-last_look.y)
        if motion.length_squared()+turn.length_squared() > .000001:
            probe.collision_mask = boom.collision_mask
            probe.exclude = [pawn.get_rid()]
            probe.shape = boom.shape
            var space := pawn.get_world_3d().direct_space_state
            var length := boom.get_hit_length()
            for ahead in [1,3,6,9,12,16]:
                var aim: Vector2 = look+turn*ahead
                var yaw := Basis(Vector3.UP,aim.x)
                var head := yaw * Basis(Vector3.RIGHT,aim.y)
                var origin: Vector3 = pawn.global_position + motion*ahead + yaw*pawn.head.position
                probe.transform = Transform3D(Basis.IDENTITY,origin+head*boom.position)
                probe.motion = head*boom.basis.z*desired
                var hit := space.cast_motion(probe)
                if hit.size() != 2 or hit[0] == 1: continue
                var limit := maxf(0,desired*hit[0]-boom.margin)
                if limit < length:
                    boom.spring_length = minf(boom.spring_length,lerpf(length,limit,1.0/ahead))
    last_feet = pawn.global_position
    last_look = look

func door_at(at: Vector3) -> Dictionary:
    for floor in rooms.values():
        var door: Dictionary = floor.door_at(floor.to_local(at))
        if not door.is_empty(): return door
    return {}

func passage_ahead(at: Vector3, destination: Vector3) -> Dictionary:
    for floor in rooms.values():
        var door: Dictionary = floor.passage_ahead(at, destination)
        if not door.is_empty(): return door
    return {}

func toggle(d: Dictionary) -> void:
    d.panel.get_parent().toggle(d)

func handle_door(game: Node3D, key := 0) -> String:
    var d := door_at(game.yard.pawn.global_position)
    if d.is_empty(): return ""
    if d.get("locked",false):
        var reason := "Salt House · no escorts. C   Ask Neri to wait on the quay"
        if key == KEY_E: game.yard.flash_notice(reason)
        return reason
    if key == KEY_E:
        toggle(d)
    if d.moving: return "Sliding…"
    return "E   Close door" if d.open else "E   Slide open"

# A rejected contact never relocates a body. Backing up clears the
# one-way collision stop and arms a new sample. The escort rail above is
# the normal physical permission check, before the sampling plane.
func remove_stop(index: int) -> void:
    var stop: Dictionary = stops[index]
    stop.body.collision_mask = stop.mask
    stop.bar.free()
    stops.erase(index)

func refuse(game: Node3D, body: CharacterBody3D, index: int, link: Dictionary, sign_z: int) -> void:
    rejected += 1
    var bar := StaticBody3D.new()
    bar.collision_layer = 16 << index
    bar.collision_mask = 0
    stops[index] = {"body":body,"mask":body.collision_mask,"bar":bar,"at":link.at,"sign":sign_z}
    body.collision_mask |= bar.collision_layer
    game.add_child(bar)
    bar.global_position = link.at + Vector3(0,1.3,sign_z*.56)
    game.yard._collision_box(bar,Vector3.ZERO,Vector3(link.half*2+.6,3.8,.04))
    if index==1:
        body.footsteps.push_front(link.at-Vector3.BACK*sign_z*.64)
    game.yard.flash_notice("Passage refused · back up to retry")

func submit(game: Node3D, id: String, before: Vector3i, sample: Vector3i, follower: bool) -> bool:
    var revision := int(game.state.routines.revision)
    if game._receive(game.bridge.observe_passage(id,before,sample,follower,revision)): return true
    # Refresh once only if an unrelated accepted input advanced this same
    # actor's revision. Never rebase a sweep onto another floor or order.
    var response: Dictionary = JSON.parse_string(game.bridge.snapshot())
    if not response.ok: return false
    var fresh: Dictionary = response.value
    if fresh.actor!=game.state.actor or fresh.space!=game.state.space or fresh.get("companion")!=game.state.get("companion") or fresh.routines.revision<=revision:
        return false
    retried += 1
    return game._receive(game.bridge.observe_passage(id,before,sample,follower,int(fresh.routines.revision)))

# Keep a sample on the last unambiguous side of the jamb. The 3 cm band
# is smaller than one normal walking step. Turning in it is not passage.
func observe(game: Node3D, body: CharacterBody3D, follower: bool) -> void:
    var space: String = game.state.companion.space if follower else game.state.space
    var index := int(follower)
    var history: Dictionary = last[index]
    var pos := body.global_position
    if stops.has(index):
        var stop: Dictionary = stops[index]
        if (pos.z-stop.at.z)*stop.sign > -.03: return
        remove_stop(index)
    for id in links:
        var link: Dictionary = links[id]
        if space != link.a and space != link.b: continue
        var relative: Vector3 = pos - link.at
        var sign_z: int = link.sign if link.a == space else -link.sign
        if absf(relative.x) > link.half or absf(relative.z) > 1 or relative.y < -.2 or relative.y > 1:
            history.erase(id)
            continue
        var side := roundi(relative.z * sign_z * 100)
        var sample := Vector3i((pos*100).round())
        if side <= -3:
            history[id] = sample
        elif side >= 3 and history.has(id):
            var before: Vector3i = history[id]
            history.clear()
            if submit(game,id,before,sample,follower):
                if follower: followed += 1
                else: accepted += 1
                history[id] = sample
            else:
                refuse(game,body,index,link,sign_z)
            return

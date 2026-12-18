extends RefCounted
## One walk grid per mounted floor. Rust picks the next threshold or station.
## Box projections here are hints. CharacterBody3D resolves actual contact.

const CLEARANCE := .34
var grid := AStarGrid2D.new()
var pitch := .25
var space := ""
var base := 0.0
var requests := 0
var build_us := 0
var path_us := 0
var doors := []
var frame := Transform3D.IDENTITY
var walk

func build(game: Node3D, id := "", homeward := false) -> void:
    var start := Time.get_ticks_usec()
    walk = game.spaces.walk
    space = id if walk else game.state.space
    var room = walk.rooms.get(space) if walk else game.spaces.room
    frame = room.global_transform if room else Transform3D.IDENTITY
    base = room.base if room else 0.0
    pitch = .125 if room else .25
    doors = room.doors if room else []
    # Connected exterior pavement, excluding the quay, yard and open water.
    var lo := Vector2(-34.75, 8.75)
    var hi := Vector2(16.5, 56)
    if homeward:
        lo.y = -7.5
        hi.x = 78
    if room:
        for record in game.state.spatial.rooms:
            if record.id == space:
                var a: Vector3 = frame * (Vector3(record.min.x,0,record.min.z)*.01)
                var b: Vector3 = frame * (Vector3(record.max.x,0,record.max.z)*.01)
                lo = Vector2(minf(a.x,b.x),minf(a.z,b.z))
                hi = Vector2(maxf(a.x,b.x),maxf(a.z,b.z))
    grid = AStarGrid2D.new()
    grid.region = Rect2i(Vector2i((lo / pitch).ceil()), Vector2i(((hi-lo) / pitch).floor()))
    grid.cell_size = Vector2.ONE * pitch
    grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
    grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
    grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
    grid.update()
    var root: Node = room if room and not walk else game
    for shape: CollisionShape3D in root.find_children("*", "CollisionShape3D", true, false):
        var body := shape.get_parent() as StaticBody3D
        if not body or shape.disabled or not (body.collision_layer & 1) or not shape.shape is BoxShape3D:
            continue
        if body.has_meta("passage") or body.has_meta("walk_slope"):
            continue
        var size: Vector3 = shape.shape.size
        var bounds: AABB = shape.global_transform * AABB(-size * .5, size)
        if bounds.end.y <= base + .08 or bounds.position.y >= base + 1.68:
            continue
        var first := Vector2(bounds.position.x, bounds.position.z) - Vector2.ONE * CLEARANCE
        var last := Vector2(bounds.end.x, bounds.end.z) + Vector2.ONE * CLEARANCE
        var a := Vector2i((first / pitch).ceil())
        var b := Vector2i((last / pitch).floor())
        var rect := grid.region.intersection(Rect2i(a, b - a + Vector2i.ONE))
        if rect.has_area():
            grid.fill_solid_region(rect)
            if not room:
                # Leave room for an arm swing along walls. Tight passages
                # remain available when there is no wider pavement.
                grid.fill_weight_scale_region(grid.region.intersection(rect.grow(3)), 1.65)
    build_us += Time.get_ticks_usec() - start

func point(cm: Dictionary) -> Vector3:
    var at := frame * Vector3(cm.x * .01, 0, cm.z * .01)
    at.y = height(at)
    return at

func height(at: Vector3) -> float:
    # Same continuous support plane as the flight in court/kit.gd.
    if walk:
        for link in walk.links.values():
            if link.a == space and link.run > 0 and absf(at.x-link.at.x)<=link.half:
                var height: float = link.at.y
                return height*clampf(1.0-(at.z-link.at.z)/link.run,0,1)
        return base
    if space == "court.1" and absf(at.x + 28.2) < 1:
        return base + clampf((43.6 - at.z) / 4.8, 0, 1) * 3.2
    return base

func cell(at: Vector3) -> Vector2i:
    return Vector2i((Vector2(at.x, at.z) / pitch).round())

func near_open(at: Vector3) -> Vector2i:
    var origin := cell(at)
    var best := origin
    var distance := INF
    for radius in (8 if walk else 4):
        for x in range(-radius, radius+1):
            for z in range(-radius, radius+1):
                var candidate := origin + Vector2i(x, z)
                if not grid.is_in_boundsv(candidate) or grid.is_point_solid(candidate):
                    continue
                var d := grid.get_point_position(candidate).distance_squared_to(Vector2(at.x, at.z))
                if d < distance:
                    best = candidate
                    distance = d
        if distance < INF: break
    return best

func clear(at: Vector3, neighbours: PackedVector3Array) -> bool:
    for other in neighbours:
        if at.distance_squared_to(other) < .68*.68: return false
    return true

func landing(at: Vector3, goal: Vector3, neighbours: PackedVector3Array) -> Vector3:
    # Resolve an occupied threshold before materialisation. Prefer the side
    # facing the next destination, retaining the original point if it is free.
    if clear(at,neighbours): return at
    var best := at
    var distance := INF
    for side in [Vector3.LEFT,Vector3.RIGHT,Vector3.FORWARD,Vector3.BACK]:
        var candidate: Vector3 = at + side * .74
        candidate.y = height(candidate) + .03
        var key := cell(candidate)
        if not grid.is_in_boundsv(key) or grid.is_point_solid(key) or not clear(candidate,neighbours):
            continue
        var d := candidate.distance_squared_to(goal)
        if d < distance:
            best = candidate
            distance = d
    return best

func route(at: Vector3, target: Vector3, neighbours: PackedVector3Array) -> PackedVector3Array:
    var start := Time.get_ticks_usec()
    requests += 1
    var from := near_open(at)
    var to := near_open(target)
    var points := PackedVector3Array()
    if not grid.is_in_boundsv(from) or not grid.is_in_boundsv(to) or grid.is_point_solid(from) or grid.is_point_solid(to):
        path_us += Time.get_ticks_usec() - start
        return points
    # A transient obstruction affects only this query. It never closes a
    # doorway for everyone else, nor clears permanent walls on restoration.
    var temporary: Array[Vector2i] = []
    for other in neighbours:
        if walk and absf(other.y-at.y)>1.9: continue
        # Approach an occupied destination to contact distance. Normal
        # collision and the bounded stall policy handle an unavailable site.
        if other.distance_to(target) < .74: continue
        var center := cell(other)
        var range_cells := ceili(.68 / pitch)
        var radius := minf(.68,Vector2(at.x-other.x,at.z-other.z).length())
        for x in range(-range_cells, range_cells+1):
            for z in range(-range_cells, range_cells+1):
                var key := center + Vector2i(x, z)
                if grid.is_in_boundsv(key) and key != from and key != to and not grid.is_point_solid(key):
                    if grid.get_point_position(key).distance_to(Vector2(other.x,other.z)) >= radius:
                        continue
                    grid.set_point_solid(key)
                    temporary.append(key)
    var path := grid.get_id_path(from, to)
    for key in temporary:
        grid.set_point_solid(key, false)
    # Keep turns. The capsule walks between corners, including on the ramp.
    for i in range(1, path.size()-1):
        if path[i]-path[i-1] != path[i+1]-path[i]:
            var p := grid.get_point_position(path[i])
            points.append(Vector3(p.x, base, p.y))
    if not path.is_empty():
        points.append(target)
    path_us += Time.get_ticks_usec() - start
    return points

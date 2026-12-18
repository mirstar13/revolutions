extends "res://seamless_smoke.gd"
## Leave room for the incoming morning shift. Check the same worker's
## head and feet on every physics tick, including while the leaf is moving.
var worker
var worker_id: int
var previous_worker: Vector3
var exterior := false
var interior := false
var crossing_visible := false
var activity := false
var observed_from_inside := false
var side := ""
var peak_worker := 0.0

func seen(point: Vector3) -> bool:
    var camera := root.get_camera_3d()
    return camera.is_position_in_frustum(point) and not solid(camera.global_position,point)

func monitor() -> void:
    super()
    if not measured or not worker: return
    var feet: Vector3 = worker.position
    var motion := feet.distance_to(previous_worker)
    peak_worker = maxf(peak_worker,motion)
    check(worker.get_instance_id()==worker_id and worker.is_visible_in_tree() and motion<.10,"Continuous incoming worker")
    if absf(feet.z-26)<1.6 and absf(feet.x+2.75)<1.0 and motion>.005 and seen(feet+Vector3.UP*1.35):
        exterior = exterior or feet.z<25.80
        interior = interior or feet.z>26.20
        if absf(feet.z-26)<.045:
            crossing_visible = true
            observed_from_inside = game.state.space=="clinic.intake"
            side = game.state.space
    if absf(actor.position.z-26)<.1 and root.get_camera_3d().global_basis.z.z > .8:
        for resident in game.yard.block.street_residents.values()+[game.yard.companion]:
            if resident.position.z<25 and seen(resident.global_position+Vector3.UP*1.35): activity = true
    previous_worker = feet

func _run() -> void:
    await start()
    var inside := OS.get_cmdline_user_args().has("--inside")
    worker = game.population.bodies[3]
    worker_id = worker.get_instance_id()
    previous_worker = worker.position
    await walk(0,11)
    await walk(-2.75,24.95,true)
    await face(-2.75,28)
    var door: Dictionary = game.spaces.walk.door_at(actor.position)
    await key(KEY_E)
    await frames(28)
    if inside:
        await walk(-2.75,27.78)
        await walk(-1.68,27.86)
        await face(-2.95,25.45,-.18)
    else:
        await walk(-2.75,25.30)
        await key(KEY_E)
        check(door.moving and not door.open,"Closing begins with a clear doorway")
        await walk(-2.75,26.0)
        check(door.open,"An approaching occupant reverses the sliding panel")
        await face(-3.85,20.5,-.10)
        await frames(39)
        await face(-2.75,30)
        await walk(-2.75,24.65,false,true)
        check(activity,"Exterior activity visible on the turn")
        check(game.state.space=="clinic.street","Backed out to watch")
    for tick in 550:
        if crossing_visible: break
        await physics_frame
    if not inside:
        await key(KEY_E)
        check(door.open and not door.moving,"Cannot slide a door onto a passing worker")
    await frames(52)
    print("SIGHT ",view," worker=",worker_id," peak_m=",peak_worker," exterior=",exterior," interior=",interior," at_plane=",crossing_visible," side=",side)
    check(exterior and interior and crossing_visible and inside==observed_from_inside,"Unobstructed through the visible opening")
    if not inside:
        await frames(94)
        await walk(-2.75,27.34)
    await walk(-.10,29.03)
    await face(0,30.30)
    await key(KEY_E)
    await frames(39)
    check(game.state.district.briefed and worker.row.position.space=="clinic.intake","Follow worker to reception")
    await walk(-2.75,27.48)
    await walk(-2.75,24.6)
    await frames(28)
    await finish("watch-inside" if inside else "watch-street")

extends SceneTree
## External so the unmodified c0b50fc and feature builds execute the same
## driver. Clock samples are consecutive completed draws, never movie time.
var game
var actor
var connected := false
var route_only := false
var passes := 4
var step := 0
var last_us := 0
var last_space := ""
var events := []
var recent := []
var trip := 0
var failures := 0
var name_now := ""
var busy := false
var view := "first"

func _initialize() -> void:
    call_deferred("_run")

func require(ok: bool, context: String) -> void:
    if ok: return
    failures += 1
    push_error(context)
    quit(1)

func key(code: Key) -> void:
    var event := InputEventKey.new()
    event.physical_keycode = code
    event.pressed = true
    root.push_input(event,true)

func ticks(n: int) -> void:
    for i in n: await physics_frame

func draws(n: int) -> void:
    for i in n:
        if route_only: await process_frame
        else: await RenderingServer.frame_post_draw

func face(x: float,z: float,pitch := -.08) -> void:
    var angle := atan2(actor.position.x-x,actor.position.z-z)
    var count := maxi(2,ceili(absf(angle_difference(actor.rotation.y,angle))/.06))
    for i in count:
        var event := InputEventMouseMotion.new()
        event.relative = -Vector2(angle_difference(actor.rotation.y,angle),pitch-actor.head.rotation.x)/actor.sensitivity/(count-i)
        root.push_input(event,true)
        await physics_frame

func walk(x: float,z: float) -> void:
    var dest := Vector2(x,z)
    var origin := Vector2(actor.position.x,actor.position.z)
    if dest.distance_to(origin)<.045: return
    await face(x,z)
    var direction := (dest-origin).normalized()
    Input.action_press(&"yard_forward")
    for i in 780:
        var speed := Vector2(actor.velocity.x,actor.velocity.z).length()
        if (dest-Vector2(actor.position.x,actor.position.z)).dot(direction) <= speed*speed/(2*actor.deceleration): break
        await physics_frame
    Input.action_release(&"yard_forward")
    await ticks(8)
    require(dest.distance_to(Vector2(actor.position.x,actor.position.z))<.21,"Missed approach %s from %s at %s"%[dest,origin,actor.position])

func draw_sample() -> void:
    var now := Time.get_ticks_usec()
    var space: String = game.state.space
    var people: Vector3i = game.population.counts(game)
    var sample := [(now-last_us)*.001,
        int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
        int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)),
        people.x, people.y, OS.get_static_memory_usage()/1048576.0]
    if last_us and space!=last_space:
        require(not busy and recent.size()==4 and not name_now.is_empty(),"Overlapping or unexpected crossing")
        events.append({"link":name_now,"pass":trip,"from":last_space,"to":space,"frames":recent.duplicate()})
        busy = true
    if busy:
        var event: Dictionary = events.back()
        event.frames.append(sample)
        if event.frames.size()==9:
            busy = false
            if not route_only: print("WINDOW ",JSON.stringify(event))
    recent.append(sample)
    if recent.size()>4: recent.pop_front()
    last_space = space
    last_us = now
    step += 1

func gate(x: float,z: float) -> void:
    if not connected: return
    await face(x,z)
    var door: Dictionary = game.spaces.walk.door_at(actor.position)
    require(not door.is_empty(),"Cannot reach latch")
    if not door.open: key(KEY_E)
    await ticks(32)
    require(door.open and not door.moving,"Latch did not open")

func passage(id: String, dest: String, x: float,z: float) -> void:
    name_now = id
    var n := events.size()
    await draws(5)
    if connected:
        await walk(x,z)
    else:
        key(KEY_X)
    await draws(6)
    require(events.size()==n+1 and not busy and game.state.space==dest,"Expected "+id+" to "+dest+" at "+str(actor.position))
    name_now = ""

func tour() -> void:
    var street := "clinic.street"
    await walk(0,17)
    var wx := 4.25 if connected else 4.2
    await walk(wx,17)
    for i in passes:
        trip=i+1
        await walk(wx,12.35)
        if not connected: await walk(wx,10.15)
        await passage("workshop.stairs","workshop.office",wx,10.27)
        if not connected: await walk(6.6,13)
        await face(wx if connected else 6.6,16)
        if not connected: await walk(6.6,14.06)
        await passage("workshop.stairs",street,wx,12.35)
        await walk(wx,17)
    await walk(0,17)
    await walk(-2.75,23.44)
    for i in passes:
        trip=i+1
        await walk(-2.75,24.88)
        await gate(-2.75,27.5)
        await passage("clinic.entry","clinic.intake",-2.75,27.42)
        if not connected:
            await walk(0,26.42)
            await walk(0,27.8)
        await passage("clinic.entry",street,-2.75,24.88)
        await walk(-2.75,23.44)
    await walk(-6.40,23.44)
    await walk(-6.40,35.87)
    await walk(-4.75,36.73)
    await walk(-4.75,48.15)
    await walk(-17.7,48.15)
    var cx := -28.2 if connected else -27.2
    await walk(cx,48.15)
    for i in passes:
        trip=i+1
        await walk(cx,45.83 if connected else 45.4)
        await gate(cx,43)
        await passage("court.entry","court.1",cx,43.04)
        if not connected: await walk(-28.2,44.08)
        await walk(-28.2,41.55)
        await walk(-28.2,38.39 if connected else 38.05)
        await passage("court.stairs","court.2",-28.2,36.55)
        if not connected: await walk(-28.2,37.54)
        await face(-28.2,43.1)
        if not connected: await walk(-28.2,38)
        await passage("court.stairs","court.1",-28.2,39.12)
        await walk(-28.2,43.25 if connected else 45.0)
        await passage("court.entry",street,cx,45.83)
        await walk(cx,48.15)
    await walk(-17.65,47.51)
    await walk(-4.75,47.51)
    await walk(4.85,47.51)
    await walk(17.65,47.51)
    await walk(33,47.51)
    for i in passes:
        trip=i+1
        await walk(33,42.5)
        await gate(33,39.57)
        await passage("quay.slip","salt.house",33,39.57)
        if not connected:
            await walk(0,6.31)
            await walk(0,7.5)
        await passage("quay.slip",street,33,42.50)
        await walk(33,44)

func _run() -> void:
    var args := OS.get_cmdline_user_args()
    route_only = args.has("--route-only")
    for arg in args:
        if arg.begins_with("--passes="): passes = int(arg.get_slice("=",1))
    require(passes>=2 and passes<=32,"Use two to 32 complete circuits")
    if not route_only and (DisplayServer.get_name()=="headless" or not Engine.get_write_movie_path().is_empty() or OS.get_cmdline_args().has("--fixed-fps")):
        require(false,"Timings require a live display without fixed playback")
        return
    var start := Time.get_ticks_usec()
    game = preload("res://main.tscn").instantiate()
    root.add_child(game)
    var mounted := (Time.get_ticks_usec()-start)*.001
    actor = game.yard.pawn
    connected = game.state.campaign.version==8
    require(connected or game.state.campaign.version==7,"Only v7 and v8")
    if args.has("--third"):
        key(KEY_V)
        view="third"
    await draws(1)
    var dawn := Time.get_ticks_usec()
    var first := (dawn-start)*.001
    require(actor.third_person==(view=="third") and root.get_camera_3d()==(actor.chase if actor.third_person else actor.eyes),"Missing player camera")
    await ticks(60)
    if route_only: process_frame.connect(draw_sample)
    else: RenderingServer.frame_post_draw.connect(draw_sample)
    var initial := OS.get_static_memory_usage()/1048576.0
    await tour()
    await draws(8)
    if route_only: process_frame.disconnect(draw_sample)
    else: RenderingServer.frame_post_draw.disconnect(draw_sample)
    require(events.size()==passes*10 and game.population.rejected==0 and not game.population.halted,"Incomplete route or rejected resident batch")
    if connected:
        require(game.spaces.walk.accepted==passes*10 and not game.spaces.walk.rejected,"Passage count mismatch")
    if route_only: print("ROUTE ONLY ",game.state.campaign.version," crossings=",events.size())
    else:
        print("TIMING ",JSON.stringify({"campaign":game.state.campaign.version,"view":view,"passes":passes,
            "renderer":RenderingServer.get_video_adapter_name(),"method":RenderingServer.get_current_rendering_method(),
            "scale":root.scaling_3d_scale,"audio":AudioServer.get_driver_name(),"resolution":str(root.size),
            "mount_ms":mounted,"engine_to_draw_ms":dawn*.001,"first_draw_ms":first,"frames":step,"initial_mib":initial,"final_mib":OS.get_static_memory_usage()/1048576.0,
            "batches":game.population.accepted,"rejected":game.population.rejected,"events":events.size()}))
    game.queue_free()
    await ticks(3)
    quit(1 if failures else 0)

extends "res://incident_smoke.gd"
## Render the input route, with optional JPEGs. Use an unrecorded run for timing.
var output_dir := ""
var stage := ""
var data := {}
var mounts := {}
var last_us := 0
var last_space := ""
var capture := false
var street_batches := 0
var skip_saves := false
var checkpoints := {}
var pending_checkpoint := ""
var street_turn := false

func _run() -> void:
    if DisplayServer.get_name()=="headless":
        push_error("Use a display to measure the rendered route.")
        quit(1)
        return
    var args := OS.get_cmdline_user_args()
    var index := args.find("--stills")
    if index>=0 and index+1<args.size():
        output_dir = args[index+1]
        if not output_dir.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output_dir)!=OK:
            push_error("Provide a writable absolute directory for --stills.")
            quit(1)
            return
    capture = not output_dir.is_empty() or not Engine.get_write_movie_path().is_empty()
    skip_saves = args.has("--timing-no-saves")
    if skip_saves and capture:
        push_error("Record stills or movies in a separate run from --timing-no-saves.")
        quit(1)
        return
    out = "" # Never overwrite the smoke suite's independently replayable checkpoints.
    game = launch.instantiate()
    root.add_child(game)
    await frames(30)
    pawn = game.yard.pawn
    session = game.bridge
    RenderingServer.frame_post_draw.connect(sample)
    stage = "opening"
    await frames(121)
    if game.state.has("shift"):
        await approach()
        if not failures: await rescue()
        if not failures: await return_to_work()
        if not failures and capture: await complete_batch(game.state.own_balance)
        if not failures and not capture:
            var entrance: Dictionary = game.state.yard.layout.entrance
            await walk(0,entrance.x*.01)
            await walk(2,entrance.z*.01)
            await face_forward()
            stage = "back"
            await frames(120)
    else:
        # Run this same script against the archived V5 engine and map. The
        # two editions share the street, but V5 has no notice or threshold.
        await walk(2,10.1)
        await walk(0,5.25)
        await walk(2,18.2)
        await frames(4)
        await walk(2,47.5)
        await walk(0,33)
        await walk(2,42.5)
    RenderingServer.frame_post_draw.disconnect(sample)
    if game.state.has("shift") and not failures:
        check(checkpoints.keys()==["notice","issued","seal","escape"],"Four incident checkpoints")
        check(saves.size()==(0 if skip_saves else 4),"Temporary writes match the requested mode")
        check(mounts.has("opening_to_street") and mounts.has("salt.house") and mounts.has("clinic.street"),
            "Rendered opening turn and both crossings")
    report()
    await finish()

func checkpoint(mark: String) -> void:
    # Only the rendered route has optional writes. Smoke tests always save and replay.
    var before := Time.get_ticks_usec()
    if not skip_saves: super.checkpoint(mark)
    checkpoints[mark] = {"write_us":0 if skip_saves else Time.get_ticks_usec()-before}
    pending_checkpoint = mark

func key(code: Key) -> void:
    # Feed the viewport synchronously even with several physics ticks per draw.
    var event := InputEventKey.new()
    event.physical_keycode = code
    event.pressed = true
    root.push_input(event,true)
    await frames(4)

func walk(axis: int, target: float) -> void:
    # Turn and walk forward so the route is legible when recording.
    var sign_dir := signf(target - pawn.position[axis])
    var yaw := (PI if sign_dir>0 else 0.0) if axis==2 else -sign_dir*PI/2
    look(yaw,0)
    if stage=="opening":
        stage = "street"
        street_turn = true
    await frames(3)
    Input.action_press(&"yard_forward")
    for step in 600:
        if (target-pawn.position[axis])*sign_dir<=.095: break
        await physics_frame
    Input.action_release(&"yard_forward")
    await frames(7)
    check(absf(target-pawn.position[axis])<.21,"Walk to "+str(target)+" at "+stage)

func observe(mark: String) -> void:
    var shift = game.spaces.shift
    match mark:
        "notice":
            if capture:
                await walk(0,3.98)
                await aim(game.spaces.approach.heading.global_position)
                await frames(20)
        "approach":
            street_batches = game.population.accepted
            if capture: await aim(Vector3(33,1.7,41.47))
        "slip":
            stage = "slip"
            await frames(120)
        "patrol":
            for tick in 220:
                if shift.warning: break
                await physics_frame
            check(shift.warning,"Marshal warning reached")
            await aim(shift.guard.global_position+Vector3.UP*.91)
        "first":
            await aim(shift.guard.global_position+Vector3.UP)
        "seal":
            if capture: await frames(8)
        "escape":
            stage = "aftermath"
            if capture:
                await frames(217)
                await aim(shift.worker.global_position+Vector3.UP*1.1)
        "return":
            stage = "return"
            return
        "work":
            if capture:
                await walk(0,3.8)
                await key(KEY_V)
                await aim(Vector3(6.6,1.3,11.3))
                await frames(15)
    if output_dir:
        await RenderingServer.frame_post_draw
        var image := root.get_texture().get_image()
        check(image.save_jpg(output_dir.path_join(mark+".jpg"),.93)==OK,"Save "+mark)
        print("Still ",mark," ",pawn.position)
    if capture and mark=="notice": await walk(0,5.25)
    if mark=="slip": stage = "action"

func record(key: String, value: float) -> void:
    if not data.has(key): data[key] = []
    data[key].append(value)

func sample() -> void:
    var now := Time.get_ticks_usec()
    if last_us:
        var ms := (now-last_us)*.001
        # The first draw after the actual turn, crossing or checkpoint can
        # contain several physics ticks. Never classify it by frame number.
        if street_turn:
            mounts["opening_to_street"] = {"first_frame_ms":ms}
            street_turn = false
        elif pending_checkpoint:
            checkpoints[pending_checkpoint].frame_ms = ms
            pending_checkpoint = ""
        elif last_space==game.state.space:
            record("ordinary_frame_ms",ms)
        if last_space!=game.state.space:
            mounts[game.state.space] = {"mount_us":game.spaces.last_mount_us,"first_frame_ms":ms}
            stage = "slip" if game.state.space=="salt.house" else "return"
            last_us = now
            last_space = game.state.space
            return
        record(stage+".frame_ms",ms)
        record(stage+".draws",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
        record(stage+".physics",Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS))
        var counts: Vector3i = game.population.counts(game)
        record(stage+".physical",counts.x)
        record(stage+".light",counts.y)
        record(stage+".abstract",counts.z)
    last_us = now
    last_space = game.state.space

func report() -> void:
    if session.has_method("transaction_samples"):
        for t in JSON.parse_string(session.transaction_samples()).value:
            check(t[1],"Accepted "+t[0])
            record("native_us."+t[0],t[2])
            if t[0]=="residents" and street_batches>0:
                record("native_us.outbound_residents",t[2])
                street_batches -= 1
    var summary := {}
    for key in data:
        var values: Array = data[key]
        values.sort()
        var n := values.size()
        summary[key] = {"n":n,"median":(values[(n-1)/2]+values[n/2])*.5,
            "p95":values[ceili(.95*n)-1],"max":values.back(),"min":values.front()}
    print("INCIDENT ",JSON.stringify({"campaign":game.state.campaign.version,
        "capture":capture,"resolution":str(root.size),"renderer":RenderingServer.get_video_adapter_name(),
        "method":RenderingServer.get_current_rendering_method(),"scale":root.scaling_3d_scale,
        "audio":AudioServer.get_driver_name(),"checkpoint_mode":"skipped" if skip_saves else "enabled",
        "checkpoints":checkpoints,
        "accepted":game.population.accepted,"rejected":game.population.rejected,
        "mounts":mounts,"samples":summary}))

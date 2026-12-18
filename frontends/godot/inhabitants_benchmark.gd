extends "res://inhabitants_smoke.gd"
## Same journey as the movement regression, followed by ordinary room play
## through settlement. Render times include doors, LOD switches and mounts.

var last_time := 0
var pre_draw_us := 0
var initial_interval := {}
var last_execution := 0
var last_path := 0
var last_build := 0
var last_batch := 0
var last_projection := 0
var last_space := ""
var mount_frame := 0
var slowest := {}
var samples := {}
var rendered := false
var measured_frames := 0
var transitions := []

func _run() -> void:
    rendered = DisplayServer.get_name() != "headless"
    if rendered:
        RenderingServer.frame_pre_draw.connect(before_draw)
        RenderingServer.frame_post_draw.connect(sample)
    else: process_frame.connect(sample)
    await super._run()

func before_draw() -> void:
    pre_draw_us = Time.get_ticks_usec()

func record(key: String, value: float) -> void:
    if not samples.has(key): samples[key] = []
    samples[key].append(value)

func sample() -> void:
    if not is_instance_valid(game) or game.state.is_empty(): return
    var now := Time.get_ticks_usec()
    var p = game.population
    var nav = p.navigation
    var space: String = game.state.space
    if last_time > 0:
        measured_frames += 1
        if rendered:
            var elapsed := (now-last_time)/1000.0
            var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
            record("frame_ms",elapsed)
            record(space+".frame_ms",elapsed)
            record(space+".draws",draws)
            # Keep one peak per floor, including the first draws after a
            # crossing. Timing every frame must not entail logging every frame.
            # Keep the initial upstairs interval in the ordinary distribution.
            # The draw callback span includes renderer and synchronization work.
            if measured_frames == 1:
                initial_interval = {"space":space,"first_frame_ms":elapsed,
                    "pre_to_post_us":now-pre_draw_us}
            if space != last_space:
                mount_frame = measured_frames
                transitions.append({"from":last_space,"to":space,"first_frame_ms":elapsed,
                    "mount_us":game.spaces.last_mount_us,"pre_to_post_us":now-pre_draw_us})
            else:
                record("ordinary_frame_ms",elapsed)
            if not slowest.has(space) or slowest[space].ms < elapsed:
                slowest[space] = {"ms":elapsed,"frame":measured_frames,
                    "stage":stage,"space":space,"draws":draws,"pre_to_post_us":now-pre_draw_us,
                    "frames_since_mount":measured_frames-mount_frame,
                    "mount_us":game.spaces.last_mount_us if space!=last_space else 0,
                    "execution_us":p.execution_us-last_execution,
                    "projection_us":p.projection_us-last_projection,
                    "bridge_us":p.transaction_us-last_batch,"path_us":nav.path_us-last_path,
                    "grid_us":nav.build_us-last_build}
        var tiers: Vector3i = p.counts(game)
        record(space+".physical",tiers.x)
        record(space+".autonomous",p.bodies.size())
        record(space+".following",tiers.x-p.bodies.size())
        record(space+".light",tiers.y)
        record(space+".abstract",tiers.z)
        record("execution_us",p.execution_us-last_execution)
        var expected := 101 if game.state.campaign.version>=6 else 99
        check(tiers.x <= 8 and tiers.x+tiers.y+tiers.z == expected,"Resident budget")
    if nav.path_us != last_path: record("path_us_per_active_frame",nav.path_us-last_path)
    if nav.build_us != last_build: record("grid_build_us",nav.build_us-last_build)
    if p.transaction_us != last_batch: record("bridge_us",p.transaction_us-last_batch)
    if p.projection_us != last_projection: record("projection_us",p.projection_us-last_projection)
    last_space = space
    last_projection = p.projection_us
    last_path = nav.path_us
    last_build = nav.build_us
    last_batch = p.transaction_us
    last_execution = p.execution_us
    last_time = now

func distribution(values: Array) -> Dictionary:
    values.sort()
    var n := values.size()
    var median: float = (values[(n-1)/2]+values[n/2])*.5
    return {"n":n,"median":median,"p95":values[ceili(.95*n)-1],"min":values.front(),"max":values.back()}

func finish_review() -> void:
    overlay.hide()
    actor.chase.make_current()
    var before: Dictionary = JSON.parse_string(game.bridge.inspect_residents()).value
    var bed: Dictionary = before.agents[0].activity
    check(bed.performing and bed.task.place=="Bed", "Resting before settlement")
    var expected: int = bed.task.progress + game.state.routines.intervals - before.interval
    var duration: int = before.agents[0].goal.required
    for i in 7200:
        if game.state.tick >= 1 or game.population.halted: break
        await physics_frame
    if rendered:
        # Measure complete frames, including drawing the settlement update.
        if last_batch != game.population.transaction_us: await RenderingServer.frame_post_draw
        RenderingServer.frame_pre_draw.disconnect(before_draw)
        RenderingServer.frame_post_draw.disconnect(sample)
        check(transitions.any(func(t): return t.to=="clinic.intake"),"Rendered clinic reception")
        check(samples.ordinary_frame_ms.size()+transitions.size()==measured_frames,
            "Every draw interval classified once")
        print("RESIDENT_ROUTE ",JSON.stringify({"renderer":RenderingServer.get_video_adapter_name(),
            "method":RenderingServer.get_current_rendering_method(),"scale":root.scaling_3d_scale,
            "audio":AudioServer.get_driver_name(),"resolution":str(root.size),
            "initial_interval":initial_interval,"transitions":transitions}))
    else:
        # Headless process_frame can precede the final clock update.
        if last_batch != game.population.transaction_us: sample()
        process_frame.disconnect(sample)
    var p = game.population
    var report: Dictionary = JSON.parse_string(game.bridge.inspect_residents()).value
    check(report.day==1 and p.accepted==80 and not p.halted,"One complete district day")
    var home: Dictionary = report.agents[0].activity
    if expected >= duration:
        check(home.last==["Bed","Completed"] and home.completions==bed.completions+1, "Rest completed once by midnight")
    else:
        check(home.performing and home.task.place=="Bed" and home.task.progress==expected and home.completions==bed.completions, "Exact rest progress at midnight")
    var rejected := 0
    var player := 0
    for entry in JSON.parse_string(game.bridge.transaction_samples()).value:
        if not entry[1]: rejected += 1
        elif entry[0] == "player": player += 1
        record("core_"+entry[0]+"_us",entry[2])
    var counts := {"completions":0,"failures":0,"interruptions":0,"resumptions":0,"crossings":0}
    for agent in report.agents:
        for field in counts: counts[field] += int(agent.activity[field])
    check(rejected==0 and samples.core_residents_us.size()==80 and samples.bridge_us.size()==80,"No failed or missing transactions")
    var nav = p.navigation
    var activity_events: int = counts.completions+counts.failures+counts.interruptions+counts.resumptions
    print("RESIDENT_DAY ",JSON.stringify({
        "rendered":rendered,"resolution":str(root.size),"frames":measured_frames,
        "accepted_total":report.commands,"accepted_local_player":player,
        "accepted_batches":p.accepted,"rejected":rejected,"journal_events":report.events,
        "activity_events":activity_events,"activity":counts,"physical_crossings":p.crossings,
        "paths":nav.requests,"path_total_us":nav.path_us,"grid_total_us":nav.build_us,
        "execution_total_us":p.execution_us,"bridge_total_us":p.transaction_us}))
    for key in samples:
        print("RESIDENT_SAMPLE ",key," ",JSON.stringify(distribution(samples[key])))
    for space in slowest:
        print("RESIDENT_PEAK ",JSON.stringify(slowest[space]))

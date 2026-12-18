extends "res://architecture_smoke.gd"
## Short display-only walk. No saves, captures, scene resets or position edits.
var previous := 0
var physics_start := 0
var physics_span := 0
var pre_draw := 0
var last_space := ""
var last_cost := {}
var opening := false
var events := []
var input_us := 0
var core_us := 0

func key(code: Key) -> void:
    # Synchronous dispatch includes the native command, view and room mount.
    var event := InputEventKey.new()
    event.physical_keycode = code
    event.pressed = true
    var start := Time.get_ticks_usec()
    root.push_input(event,true)
    input_us = Time.get_ticks_usec()-start
    var last: Array = JSON.parse_string(game.bridge.transaction_samples()).value.back()
    check(last[0]=="player" and last[1], "Crossing transaction")
    core_us = last[2]
    await frames(3)

func costs() -> Dictionary:
    var p = game.population
    return {"bridge_us":p.transaction_us, "execution_us":p.execution_us,
        "projection_us":p.projection_us, "path_us":p.navigation.path_us,
        "grid_us":p.navigation.build_us}

func begin_physics() -> void:
    if not physics_start: physics_start = Time.get_ticks_usec()

func end_physics() -> void:
    physics_span = Time.get_ticks_usec()-physics_start if physics_start else 0
    physics_start = 0

func before_draw() -> void:
    pre_draw = Time.get_ticks_usec()

func after_draw() -> void:
    var now := Time.get_ticks_usec()
    var space: String = game.state.space
    var current := costs()
    if previous and (opening or space != last_space):
        var event := {"from":last_space, "to":"opening_to_street" if opening else space,
            "first_frame_ms":(now-previous)*.001, "physics_span_us":physics_span,
            "input_us":input_us, "core_us":core_us,
            "pre_to_post_us":now-pre_draw, "mount_us":0 if opening else game.spaces.last_mount_us,
            "draws":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)}
        for field in current: event[field] = current[field]-last_cost[field]
        events.append(event)
        opening = false
    previous = now
    last_space = space
    last_cost = current

func _run() -> void:
    if DisplayServer.get_name()=="headless" or not Engine.get_write_movie_path().is_empty():
        push_error("Use an unrecorded display for transitions")
        quit(1)
        return
    game = preload("res://main.tscn").instantiate()
    root.add_child(game)
    actor = game.yard.pawn
    physics_frame.connect(begin_physics)
    process_frame.connect(end_physics)
    RenderingServer.frame_pre_draw.connect(before_draw)
    RenderingServer.frame_post_draw.connect(after_draw)
    await frames(60)
    opening = true
    actor.look_motion(Vector2((actor.rotation.y-PI)/actor.sensitivity,0))
    await frames(12)
    await walk(0,12)
    await walk(-2.75,24.8)
    for i in 2:
        await cross("clinic.intake")
        await cross("clinic.street")
    await walk(-6.3,24.8)
    await walk(-6.3,34.4)
    await walk(-4.5,35.6)
    await walk(-4.5,47.7)
    await walk(-27.2,47.7)
    await walk(-27.2,45.4)
    for i in 2:
        await cross("court.1")
        await cross("clinic.street")
    RenderingServer.frame_post_draw.disconnect(after_draw)
    RenderingServer.frame_pre_draw.disconnect(before_draw)
    physics_frame.disconnect(begin_physics)
    process_frame.disconnect(end_physics)
    check(events.size()==9 and game.population.rejected==0, "Opening and eight crossings")
    for transaction in JSON.parse_string(game.bridge.transaction_samples()).value:
        check(transaction[1], "Accepted "+transaction[0])
    print("PROBE ",JSON.stringify({"campaign":game.state.campaign.version,
        "renderer":RenderingServer.get_video_adapter_name(),
        "method":RenderingServer.get_current_rendering_method(),"scale":root.scaling_3d_scale,
        "audio":AudioServer.get_driver_name(),"resolution":str(root.size),
        "accepted":game.population.accepted,"rejected":game.population.rejected,"events":events}))
    game.queue_free()
    await frames(3)
    quit(1 if failures else 0)

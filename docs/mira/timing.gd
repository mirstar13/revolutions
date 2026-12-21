extends "res://workshop_smoke.gd"
func _initialize():
    call_deferred("_run")
func _run():
    var scene=preload("res://main.tscn").instantiate()
    root.add_child(scene)
    await frames(6)
    await key(KEY_V)
    var times=[]
    var calls=[]
    var previous=0
    for i in 61:
        await RenderingServer.frame_post_draw
        var now=Time.get_ticks_usec()
        if i>=21:
            times.append((now-previous)/1000.)
            calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
        previous=now
    times.sort()
    calls.sort()
    print("LIVE ", scene.state.campaign.version," ",times[19]," ",times[37]," ",calls[19])
    scene.free()
    quit()

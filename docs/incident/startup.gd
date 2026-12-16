extends SceneTree
# Run unchanged on V5 and V6 with --headless --fixed-fps 60.
func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var scene = preload("res://main.tscn").instantiate()
    var start := Time.get_ticks_usec()
    root.add_child(scene)
    print("STREET version=",scene.state.campaign.version," mount_us=",scene.spaces.last_mount_us,
        " ready_us=",Time.get_ticks_usec()-start)
    await physics_frame
    var ok := true
    if OS.get_cmdline_user_args().has("--day"):
        for step in 14580:
            if scene.state.tick>0 or scene.population.halted: break
            await physics_frame
        var us := []
        for sample in JSON.parse_string(scene.bridge.transaction_samples()).value:
            if sample[0]=="residents": us.append(sample[2])
        var failed := 0
        for agent in JSON.parse_string(scene.bridge.inspect_residents()).value.agents:
            failed += int(agent.activity.failures)
        ok = scene.state.tick==1 and scene.population.accepted==80 and scene.population.rejected==0 and us.size()==80 and failed==0
        if ok:
            us.sort()
            print("DAY version=",scene.state.campaign.version," accepted=80 rejected=0 failures=0 resident_us median=",
                (us[39]+us[40])*.5," p95=",us[75]," max=",us.back())
        else:
            push_error("Incomplete day or failed activity")
    scene.queue_free()
    await process_frame
    quit(0 if ok else 1)

extends "res://slip_smoke.gd"
## Play through the district before recording the short uncut issue-desk sequence.
func _run() -> void:
    RenderingServer.render_loop_enabled = false
    await start()
    await approach(false)
    var study := "--inspect" in OS.get_cmdline_user_args()
    RenderingServer.render_loop_enabled = not study
    print("ISSUE START ", Engine.get_process_frames())
    await frames(15)
    await key(KEY_E)
    await frames(35)
    check(shift.equipped, "Issued")
    await key(KEY_G)
    await frames(20)
    check(not shift.equipped, "Stowed")
    await key(KEY_G)
    await frames(22)
    await walk(33,29.52)
    await aim(shift.guard.global_position+Vector3.UP)
    await click()
    await frames(23)
    await aim(shift.guard.global_position+Vector3.UP)
    await click()
    check(shift.phase=="Repelled","Clear approach")
    await walk(33,25.08)
    var item = shift.debris_cases[0]
    for i in 3: await aim(item.global_position)
    await key(KEY_F)
    check(shift.handling.held==item,"Loose case lifted")
    if study:
        # Keep the regular player cameras for aiming and pickup. Isolate the moving contact
        # only after the interaction ray, with no change to the pawn or the case.
        measured = false
        var side := Camera3D.new()
        actor.add_child(side)
        side.fov = 49
        side.position = Vector3(-1.38,1.43,-.23)
        side.look_at(actor.to_global(Vector3(-.10,1.03,-.39)))
        side.make_current()
        print("CONTACT START ", Engine.get_process_frames())
        RenderingServer.render_loop_enabled = true
    await face(33,22,-.78)
    await frames(47)
    await face(36,24,-.67)
    await frames(35)
    await face(33,28,-.55)
    await frames(42)
    check(shift.handling.held==item, "Retained on turn")
    await key(KEY_F)
    check(shift.handling.held==null, "Set down")
    await frames(25)
    await finish("mira-shift")

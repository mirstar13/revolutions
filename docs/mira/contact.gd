extends "res://slip_smoke.gd"
## Sample existing first-person sights and a separate inspection camera.
func still(label: String) -> void:
    await process_frame
    RenderingServer.force_draw()
    var path := OS.get_environment("PEOPLE").path_join(label+".png")
    check(root.get_texture().get_image().save_png(path)==OK,label)

func inspect_grip(label: String) -> void:
    await frames(30)
    await still(label+"-eyes")
    measured=false
    var study := Camera3D.new()
    actor.add_child(study)
    study.fov=36
    study.position=Vector3(.88,1.42,-1.23)
    study.look_at(actor.to_global(Vector3(0,1.25,-.28)))
    study.make_current()
    await still(label)
    study.position=Vector3(-.84,1.32,-1.07)
    study.look_at(actor.to_global(Vector3(0,1.28,-.35)))
    await still(label+"-left")
    study.free()
    actor.eyes.make_current()
    begin_measurement()

func _run() -> void:
    RenderingServer.render_loop_enabled=false
    await start()
    await face(0,0,-1.29)
    await still("down")
    await face(0,0,0)
    await approach(false)
    await key(KEY_E)
    check(shift.equipped,"Kestrel issued")
    await inspect_grip("kestrel")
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
    await face(33,22,-.18)
    await inspect_grip("case")
    measured=false
    var side := Camera3D.new()
    actor.add_child(side)
    side.fov=52
    side.position=Vector3(-1.32,1.52,.62)
    side.look_at(actor.to_global(Vector3(0,1.16,-.23)))
    side.make_current()
    for i in 72:
        var motion := InputEventMouseMotion.new()
        motion.relative=Vector2(-PI/72/actor.sensitivity,0)
        root.push_input(motion,true)
        await physics_frame
        if i in [20,36,55]:
            await still("turn"+str(i))
            check(shift.handling.held==item,"Case retained while turning")
    side.free()
    actor.eyes.make_current()
    await face(33,40)
    await still("turn")
    await key(KEY_F)
    measured=false
    await key(KEY_V)
    actor.begin_fall()
    await frames(42)
    await still("fall")
    await frames(170)
    check(actor.fall_time==0 and actor.body_mesh.mira,"Recovered on same rig")
    await still("rise")
    game.queue_free()
    await process_frame
    quit(1 if failures else 0)

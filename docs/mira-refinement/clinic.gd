extends "res://seamless_smoke.gd"

func sample(label: String) -> void:
    await process_frame
    RenderingServer.force_draw()
    var path := OS.get_environment("PEOPLE").path_join(label + ".png")
    check(root.get_texture().get_image().save_png(path)==OK, label)
    print(label, " ", actor.position, " ", actor.body_mesh.motion, " ", actor.body_mesh.animator.current_animation_position)

func _run() -> void:
    RenderingServer.render_loop_enabled = false
    await start()
    check(actor.third_person,"Use --third")
    await walk(0,11)
    await walk(-2.75,19.5,true)
    await sample("street")
    await walk(-2.75,24.95)
    await face(-2.75,29)
    await key(KEY_E)
    await frames(32)
    Input.action_press("yard_forward")
    await frames(20)
    await sample("door")
    await frames(17)
    Input.action_release("yard_forward")
    await frames(9)
    check(game.state.space=="clinic.intake","Clinic entry")
    await sample("inside")
    await finish("mira-clinic")

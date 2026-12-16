extends "res://workshop_smoke.gd"
## Compare normal staff, disabled character shadows, alternate shadow meshes
## and hidden staff without changing the production service or the review.
const Wardrobe = preload("res://wardrobe.gd")

func draw(label: String) -> void:
    for frame in 12: await RenderingServer.frame_post_draw
    var samples := []
    var start := Time.get_ticks_usec()
    for frame in 60:
        await RenderingServer.frame_post_draw
        var now := Time.get_ticks_usec()
        samples.append((now-start)*.001)
        start = now
    samples.sort()
    print(label," draws=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
        " primitives=",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
        " median=",(samples[29]+samples[30])*.5," p95=",samples[56])
    var shots := OS.get_environment("SHOTS")
    if not shots.is_empty():
        var path := shots.path_join("staff-"+label+".jpg")
        check(root.get_texture().get_image().save_jpg(path,.96)==OK,path)

func _run() -> void:
    var game = preload("res://main.tscn").instantiate()
    root.add_child(game)
    await frames(10)
    game.yard.hud.get_parent().visible = false
    game.yard.pawn.reset_at(Vector3(-2.75,0,24.9))
    await key(KEY_X)
    var camera := Camera3D.new()
    root.add_child(camera)
    camera.fov = 69
    camera.position = Vector3(-1.72,41.64,28.04)
    camera.look_at(Vector3(0,41.45,24))
    camera.make_current()
    await frames(1410)
    game.set_process(false)
    var staff: Array = game.population.bodies.values()
    check(staff.size()==2, "Two staff on the clinic floor")
    var shadows := []
    for actor in staff:
        var rig = actor.rig
        print(actor.id," ",actor.row.place," ",actor.position," LOD ",rig.detail)
        var names := PackedStringArray()
        for mesh in rig.slots.values():
            names.append_array(mesh.get_meta("fittings"))
        for detail in ["Level1","Level2"]:
            var proxy := MeshInstance3D.new()
            proxy.name = detail
            proxy.mesh = Wardrobe.combined(names,detail)
            proxy.skin = rig.slots.values()[0].skin
            rig.skeleton.add_child(proxy)
            proxy.skeleton = NodePath("..")
            proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
            proxy.visible = false
            shadows.append(proxy)
    var modes := ["full","none","Level1","Level2","absent","Level2","Level1","none","full"]
    if OS.get_cmdline_user_args().has("--paired"):
        modes = ["full","absent","absent","full","absent","full","full","absent"]
    if OS.get_cmdline_user_args().has("--props"):
        modes = ["full","nofile","nofile","full","nofile","full","full","nofile"]
    for mode in modes:
        for actor in staff:
            actor.visible = mode != "absent"
            actor.actions.socket.visible = mode != "nofile"
            for mesh in actor.rig.slots.values():
                mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if mode in ["full","nofile"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        for proxy in shadows: proxy.visible = mode == proxy.name
        await draw(mode)
    game.queue_free()
    await process_frame
    quit(1 if failures else 0)

extends "res://workshop_smoke.gd"

var camera := Camera3D.new()
var scene
var prefix := OS.get_environment("SHOTS")

func photo(label: String, at: Vector3, target: Vector3) -> void:
    camera.global_position = at
    camera.look_at(target)
    camera.make_current()
    await frames(4)
    await RenderingServer.frame_post_draw
    check(root.get_texture().get_image().save_jpg(prefix+label+".jpg",.93)==OK,label)

func _run() -> void:
    scene = preload("res://main.tscn").instantiate()
    root.add_child(scene)
    await frames(10)
    scene.yard.hud.get_parent().visible = false
    root.add_child(camera)
    camera.fov = 69
    await photo("clinic",Vector3(2,2.25,15),Vector3(-1,3,26))
    await photo("works",Vector3(-1,1.85,17),Vector3(6,3,8))
    await photo("homes",Vector3(-20,1.9,51),Vector3(-26,3,44))
    await photo("population",Vector3(1,1.52,10),Vector3(6,1.35,15))
    await photo("plaza",Vector3(-6,1.9,39),Vector3(1,3.8,50))
    await photo("passage",Vector3(-5.4,1.8,24),Vector3(-7,2.4,33))
    var pawn = scene.yard.pawn
    pawn.reset_at(Vector3(-2,0,15))
    pawn.rotation.y=PI
    pawn.eyes.make_current()
    await viewpoint("first")
    await key(KEY_V)
    await viewpoint("third")
    await measure("street")
    await key(KEY_V)
    pawn.reset_at(Vector3(4.2,0,10.1))
    await key(KEY_X)
    await photo("desk",Vector3(7.85,41.65,14.2),Vector3(6.6,41.6,10))
    await measure("workshop")
    await photo("press",Vector3(8,41.75,14),Vector3(6.6,41.55,18))
    await key(KEY_X)
    pawn.reset_at(Vector3(-2.75,0,24.9))
    await key(KEY_X)
    await photo("reception",Vector3(-1.72,41.64,28.04),Vector3(0,41.45,24))
    await measure("clinic")
    await photo("treatment",Vector3(3.9,41.73,22.58),Vector3(0,41.1,21.4))
    await key(KEY_X)
    pawn.reset_at(Vector3(-27.2,0,45.4))
    await key(KEY_X)
    await photo("stair",Vector3(-27.38,41.7,45.24),Vector3(-28,43.06,40))
    await measure("court")
    await photo("kitchen",Vector3(-26.1,41.65,42.22),Vector3(-22,41.34,44))
    await photo("door",Vector3(-24.4,41.63,44),Vector3(-23,41.25,41))
    await photo("bed",Vector3(-24.7,41.64,40.5),Vector3(-21,41.12,38.5))
    pawn.reset_at(Vector3(-28.2,43.2,38))
    await key(KEY_X)
    await photo("upper",Vector3(-25.8,41.61,42),Vector3(-22,41.32,44))
    var sample := preload("court/kit.gd").new()
    root.add_child(sample)
    sample.start(scene.yard)
    sample.position.y=90
    sample.box(Vector3(0,-.09,0),Vector3(26,.18,21),"stone")
    sample.box(Vector3(-3.2,1.64,0),Vector3(3.2,3.28,.22),"ochre")
    sample.window(Vector3(-3.2,1.65,.16),1,false,true)
    sample.box(Vector3(0,1.64,0),Vector3(3.2,3.28,.22),"brick")
    sample.portal(Vector3(0,0,.2),1,"04   /   WORKS")
    sample.box(Vector3(3.2,1.64,0),Vector3(3.2,3.28,.22),"lime")
    sample.model("fan",Vector3(3.2,1.93,.18))
    sample.rail(Vector3(3,0,1.6),2.7)
    var sun := DirectionalLight3D.new()
    sample.add_child(sun)
    sun.rotation_degrees=Vector3(-42,-30,0)
    sun.shadow_enabled=true
    camera.environment=Environment.new()
    camera.environment.background_mode=Environment.BG_COLOR
    camera.environment.background_color=Color("#878787")
    camera.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    camera.environment.ambient_light_color=Color.WHITE
    camera.environment.ambient_light_energy=.59
    camera.fov=46
    await photo("modules",Vector3(-3,93,8),Vector3(0,91.46,0))
    quit(1 if failures else 0)

func viewpoint(label: String) -> void:
    await frames(12)
    await RenderingServer.frame_post_draw
    check(root.get_texture().get_image().save_jpg(prefix+label+".jpg",.93)==OK,label)

func measure(label: String) -> void:
    if not OS.has_environment("MEASURE"): return
    var times := []
    var physics := []
    for i in 12: await RenderingServer.frame_post_draw
    var start := Time.get_ticks_usec()
    for i in 60:
        await RenderingServer.frame_post_draw
        var now := Time.get_ticks_usec()
        times.append((now-start)*.001)
        physics.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000)
        start=now
    times.sort()
    physics.sort()
    print("SAMPLE ",label," ",OS.get_processor_name()," ",DisplayServer.window_get_size(),
        " draws ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
        " primitives ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
        " texture MiB ",Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)/1048576,
        " physics ms ",(physics[29]+physics[30])*.5,
        " mount us ",scene.spaces.last_mount_us,
        " median ",(times[29]+times[30])*.5," p95 ",times[56])

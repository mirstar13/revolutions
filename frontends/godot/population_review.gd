extends "res://workshop_smoke.gd"

const Figure = preload("res://district_figure.gd")
var camera := Camera3D.new()
var studio := Node3D.new()
var output := OS.get_environment("PEOPLE")
var looks: Dictionary

func photo(label: String) -> void:
    await process_frame
    await RenderingServer.frame_post_draw
    check(root.get_texture().get_image().save_png(output+label+".png")==OK,"Save "+label)

func _run() -> void:
    var scene = preload("res://main.tscn").instantiate()
    root.add_child(scene)
    await frames(6)
    collect(scene)
    scene.queue_free()
    await process_frame
    root.add_child(studio)
    studio.add_child(camera)
    camera.environment = Environment.new()
    camera.environment.background_mode = Environment.BG_COLOR
    camera.environment.background_color = Color("#797978")
    camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    camera.environment.ambient_light_color = Color.WHITE
    camera.environment.ambient_light_energy = 0.62
    var sun := DirectionalLight3D.new()
    studio.add_child(sun)
    sun.rotation_degrees = Vector3(-32,145,0)
    sun.light_energy = 1.15
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.make_current()
    if OS.has_environment("CROWD"):
        await benchmark()
    else:
        await review()
    quit(1 if failures else 0)

func collect(scene: Node3D) -> void:
    # Freeze the original seed-42 street/companion iteration at 736839f.
    # Some of these residents now start indoors and leave the street budget.
    var cohort := PackedInt32Array([1,11,17,18,19,2,22,23,24,29,3,39,4,5,6,7,8,9])
    var fitting: Dictionary = JSON.parse_string(scene.bridge.review_appearances(cohort))
    check(fitting.ok, "Review cohort")
    for id in cohort:
        looks[str(id)] = fitting.value[str(id)]

func model(id: String) -> Figure:
    var actor := Figure.new()
    check(actor.dress(looks[id]),"Fit "+id)
    studio.add_child(actor)
    actor.animator.advance(0.1)
    actor.animator.pause()
    return actor

func review() -> void:
    var ids := ["1","7","4","5","2","6","17","29"]
    var group := []
    for i in 8:
        var actor := model(ids[i])
        group.append(actor)
        actor.position.x = (3.5-i)*0.84
    camera.position = Vector3(0,.92,-5)
    camera.rotation.y = PI
    camera.size = 2.12
    for i in 2:
        camera.position.x = 1.68-i*3.36
        await photo("row"+str(i))
    camera.size = .65
    for i in 5:
        camera.position.x=group[i].position.x
        camera.position.y=1.61*group[i].figure.scale.y
        group[i].rotation.y = .32
        await photo("face"+str(i))
    for actor in group: actor.free()
    camera.size = 2.02
    camera.position = Vector3(0,.92,-5)
    for i in 3:
        var actor := model("1")
        actor.position.x = (.99-i)*.85
        actor.set_detail(i)
    await photo("levels")
    for actor in studio.get_children():
        if actor is Figure: actor.free()
    camera.position.x = 1.68
    camera.size = 2.12
    for i in 4:
        var actor := Figure.new()
        studio.add_child(actor)
        actor.position.x = (3.5-i)*.84
        if i != 0:
            actor.set_appearance(int(ids[i]))
            actor.scale = Vector3.ONE*(.92 if i==1 else .8)
            actor.set_coat(Color(preload("res://street_resident.gd").COAT_COLORS[int(ids[i])%4]))
        actor.animator.advance(.1)
        actor.animator.pause()
    await photo("legacy")

func benchmark() -> void:
    camera.projection = Camera3D.PROJECTION_PERSPECTIVE
    camera.fov = 52
    camera.position = Vector3(0,4.4,-5.7)
    camera.look_at(Vector3(0,.8,4))
    RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
    for count in [1,10,25,50]:
        for mode in ["legacy","near","distance"]:
            await measure(count,mode)

func measure(count: int, mode: String) -> void:
    var actors: Array[Figure] = []
    var ids := looks.keys()
    var start := Time.get_ticks_usec()
    for i in count:
        var actor := Figure.new()
        if mode!="legacy": actor.dress(looks[ids[i%ids.size()]])
        studio.add_child(actor)
        if mode=="legacy":
            actor.set_appearance(i)
            actor.scale = Vector3.ONE*.8
        actor.position = Vector3(((i%10)-4.5)*.8 if count>1 else 0,0,(i/10)*2.1)
        actor.pose(1.2)
        actor.animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
        actors.append(actor)
    var build := Time.get_ticks_usec()-start
    start = Time.get_ticks_usec()
    if mode=="distance":
        for actor in actors: actor.update_distance(camera.position.distance_to(actor.position))
    var swap := Time.get_ticks_usec()-start
    var triangles := 0
    var textures := {}
    for actor in actors:
        for node: MeshInstance3D in actor.figure.find_children("*","MeshInstance3D",true,false):
            if not node.visible: continue
            for i in node.mesh.get_surface_count():
                triangles += node.mesh.surface_get_array_index_len(i)/3
                var mat := node.get_active_material(i) as StandardMaterial3D
                if mat and mat.albedo_texture:
                    textures[mat.albedo_texture] = true
    var bytes := 0
    for texture in textures:
        bytes += texture.get_image().get_data_size()
    var times := []
    var motion := []
    var cpu := []
    var gpu := []
    for frame in 80:
        start = Time.get_ticks_usec()
        for actor in actors: actor.animator.advance(1.0/60)
        var elapsed := Time.get_ticks_usec()-start
        await RenderingServer.frame_post_draw
        if frame>=20:
            times.append((Time.get_ticks_usec()-start)/1000.0)
            motion.append(elapsed)
            cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
            gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
    for samples in [times,motion,cpu,gpu]: samples.sort()
    print("SAMPLE ",[count,mode,triangles,Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),bytes,build,swap,motion[30],cpu[30],gpu[30],times[30],times[56]])
    for actor in actors: actor.free()
    await process_frame

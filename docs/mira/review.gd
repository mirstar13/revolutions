extends "res://population_review.gd"

func _initialize() -> void:
    call_deferred("_run")

var meshes := {}
var use_mira := false
var key_light := DirectionalLight3D.new()

func collect(scene: Node3D) -> void:
    var pawn = scene.yard.pawn
    # This file also runs against the untouched 78ed5c1 project.
    if scene.has_method("is_mira"):
        use_mira = scene.is_mira(scene.state)
        check(use_mira and pawn.body_mesh.mira,"Live v8 cut")
    check(scene.state.campaign.version==8 and scene.state.actor==1,"Default Mira")
    looks = {"mira":pawn.body_mesh.appearance, "oren":scene.population.bodies[2].rig.appearance,
        "orra":scene.spaces.shift.guard.get_child(0).appearance}
    for key in pawn.body_mesh.slots:
        var piece = pawn.body_mesh.slots[key]
        meshes[key] = [piece.mesh, piece.material_override]
    pawn.rotation.y = PI
    await key(KEY_V)
    await frames(20)
    await photo("chase")
    Input.action_press("yard_forward")
    await frames(32)
    await photo("walking")
    Input.action_release("yard_forward")
    print("Gait ",pawn.position," ",pawn.body_mesh.motion," ",pawn.body_mesh.animator.current_animation_position)

func review() -> void:
    camera.position = Vector3(0,.88,-5)
    camera.rotation.y = PI
    camera.size = 1.86
    var a := model("mira")
    camera.position=Vector3(-.263,.875,-5)
    camera.size=.36
    await photo("rest")
    camera.position=Vector3(0,.88,-5)
    camera.size=1.86
    for item in [["front",0],["side",PI/2],["back",PI],["angle",.68]]:
        a.rotation.y=item[1]
        await photo(item[0])
    for i in 3:
        a.set_detail(i)
        await photo("level"+str(i))
        var triangles := 0
        var textures := {}
        var surfaces := 0
        for part in a.slots.values():
            triangles += part.mesh.surface_get_array_index_len(0)/3
            surfaces += part.mesh.get_surface_count()
            var tex = part.material_override.albedo_texture
            textures[tex] = tex.get_image().get_data_size()
        print("LOD ",i," ",triangles," ",surfaces," ",textures.values()," ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
    a.set_detail(0)
    camera.position.y=1.61
    camera.size=.365
    a.rotation.y=.27
    await photo("head")
    for colour in ["98c8fc","ffc08a"]:
        key_light.light_color=Color(colour)
        await photo(colour)
    key_light.light_color=Color.WHITE
    a.rotation.y=1.48
    await photo("profile")
    camera.position.y=1.30
    camera.size=1.02
    for subject in ["mira","oren","orra"]:
        var f := a if subject=="mira" else model(subject)
        a.visible = f==a
        f.rotation.y=.37
        await photo(subject)
        if f!=a: f.free()
    a.visible=true
    for action in ["Walk","CarryIdle","InductorReady"]:
        a.animator.play(action,0)
        a.animator.seek(.24,true)
        a.animator.pause()
        a.set_grasp(0 if action=="Walk" else .85)
        await photo(action)
    a.animator.play("Idle",0)
    a.animator.seek(.032,true)
    a.animator.pause()
    a.set_grasp(0)
    a.rotation.y=0
    camera.position=Vector3(0,.88,-5)
    camera.size=1.86
    var grey := StandardMaterial3D.new()
    grey.cull_mode=BaseMaterial3D.CULL_DISABLED
    grey.albedo_color=Color("#b7b7b7")
    for part in a.slots.values(): part.material_override=grey
    for i in 2:
        a.rotation.y=.65*i
        await photo("grey"+str(i))
    grey.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    grey.albedo_color=Color.BLACK
    for i in 2:
        a.rotation.y=PI/2*i
        await photo("ink"+str(i))
    a.free()

func _run() -> void:
    var scene = preload("res://main.tscn").instantiate()
    root.add_child(scene)
    await frames(6)
    await collect(scene)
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
    studio.add_child(key_light)
    key_light.rotation_degrees = Vector3(-32,145,0)
    key_light.light_energy = 1.15
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.make_current()
    await review()
    quit(1 if failures else 0)


func model(id: String) -> Figure:
    var actor := Figure.new()
    actor.local_player = id=="mira"
    if use_mira and actor.local_player:
        check(actor.call("dress",looks[id],true),"Production Mira")
    else:
        check(actor.dress(looks[id]),"Fit "+id)
    studio.add_child(actor)
    actor.animator.advance(.1)
    actor.animator.pause()
    if actor.local_player:
        for key in meshes:
            check(meshes[key]==[actor.slots[key].mesh,actor.slots[key].material_override],"Production "+key)
    return actor

extends SceneTree
## Offline turntable for the exported production meshes. Run with SALT_CAPTURE set.
const LIB := "res://assets/characters/"
var stage := Node3D.new()
var subjects := Node3D.new()
var cam := Camera3D.new()
var output := OS.get_environment("SALT_CAPTURE")
var failed := false

func _initialize() -> void:
    run.call_deferred()

func clear_models() -> void:
    for child in subjects.get_children(): child.free()

func model(label: String, x: float, yaw := 0.0) -> Node3D:
    var scene := load(LIB + label + ".glb") as PackedScene
    var resident := scene.instantiate() as Node3D
    subjects.add_child(resident)
    resident.position.x = x
    resident.rotation.y = yaw
    if label == "workwear":
        for item in ["ServiceCapHead","SpectacleHead","CanvasVest","UtilityBelt"]:
            resident.find_child(item,true,false).hide()
    return resident

func texture_storage(subject: Node3D) -> void:
    var textures := {}
    for part: MeshInstance3D in subject.find_children("*","MeshInstance3D",true,false):
        for i in part.mesh.get_surface_count():
            var material := part.mesh.surface_get_material(i) as StandardMaterial3D
            if material == null or material.albedo_texture == null: continue
            var tex := material.albedo_texture
            if textures.has(tex.get_rid()): continue
            textures[tex.get_rid()] = true
            var img := tex.get_image()
            print(tex.resource_path," ",img.get_width(),"x",img.get_height(),
                    " format ",Image.get_format_name(img.get_format())," mipmaps ",img.has_mipmaps(),
                    " bytes ",img.get_data_size())

func photo(label: String, height: float, span: float) -> void:
    cam.position = Vector3(0,height,-4)
    cam.look_at(Vector3(0,height,0))
    cam.size = span
    for frame in 3: await process_frame
    await RenderingServer.frame_post_draw
    if root.get_texture().get_image().save_png(output.path_join(label+".png")) != OK:
        failed = true

func wireframe(subject: Node3D) -> void:
    var mat := StandardMaterial3D.new()
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.albedo_color = Color("#28333a")
    for surface: MeshInstance3D in subject.find_children("*","MeshInstance3D",true,false):
        var lines := ImmediateMesh.new()
        lines.surface_begin(Mesh.PRIMITIVE_LINES,mat)
        var triangles := surface.mesh.get_faces()
        for i in range(0,triangles.size(),3):
            for j in 3:
                lines.surface_add_vertex(triangles[i+j])
                lines.surface_add_vertex(triangles[i+(j+1)%3])
        lines.surface_end()
        surface.mesh = lines

func run() -> void:
    if output.is_empty():
        push_error("SALT_CAPTURE must name the output directory")
        quit(1)
        return
    root.scaling_3d_scale = 1.0
    root.add_child(stage)
    stage.add_child(subjects)
    stage.add_child(cam)
    cam.projection = Camera3D.PROJECTION_ORTHOGONAL
    var world := WorldEnvironment.new()
    world.environment = Environment.new()
    world.environment.background_mode = Environment.BG_COLOR
    world.environment.background_color = Color("#b4b8b8")
    world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    world.environment.ambient_light_color = Color.WHITE
    world.environment.ambient_light_energy = 0.82
    stage.add_child(world)
    var light := DirectionalLight3D.new()
    stage.add_child(light)
    light.rotation_degrees = Vector3(-32,145,0)
    light.light_energy = 0.85
    for i in 3: model(["Ren","Mara","Orra"][i],(1-i)*0.80)
    for subject in subjects.get_children(): texture_storage(subject)
    await photo("residents",0.86,1.91)
    clear_models()
    for i in 3: model(["Ren","Mara","Orra"][i],(1-i)*0.33)
    await photo("faces",1.56,0.64)
    clear_models()
    for who in ["Ren","Mara","Orra","Rigger"]:
        for i in 3: model(who,(1-i)*0.78,i*PI/2)
        await photo(who.to_lower()+"-turn",0.86,1.91)
        clear_models()
    model("workwear",0.64)
    model("Ren",0)
    model("Rigger",-0.64)
    await photo("comparison",0.86,1.91)
    clear_models()
    var arms := model("SlipCarbine",0,PI/2)
    arms.position.y = 1.09
    arms = model("WatchCarbine",0,PI/2)
    arms.position.y = 0.80
    for subject in subjects.get_children(): texture_storage(subject)
    await photo("carbines",0.95,0.68)
    clear_models()
    wireframe(model("Ren",0.4))
    wireframe(model("Mara",-0.4,-PI*0.25))
    await photo("wire",0.86,1.91)
    quit(1 if failed else 0)

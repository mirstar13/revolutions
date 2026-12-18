extends Node3D
## Tide intake, inspection floor and a covered loading slip.
const Brick = preload("brick.png")
const Sheet = preload("sheet.png")
const Concrete = preload("res://assets/industrial/concrete.png")
const Tread = preload("res://assets/industrial/tread.png")
var surfaces := {}
var district := false
var connected := false
var shift_sky: Environment

func paint(color: String, tile: Texture2D = null, tiling := 1.0) -> StandardMaterial3D:
    var key := color + str(tile) + str(tiling)
    if surfaces.has(key): return surfaces[key]
    var m := StandardMaterial3D.new()
    m.albedo_color = Color(color)
    m.albedo_texture = tile
    if tile:
        m.uv1_triplanar = true
        m.uv1_world_triplanar = true
        m.uv1_scale = Vector3.ONE * tiling
        m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
    surfaces[key] = m
    return m

func box(at: Vector3, size: Vector3, mat: Material, solid := false) -> MeshInstance3D:
    var n := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = size
    mesh.material = mat
    n.mesh = mesh
    add_child(n)
    n.position = at
    if solid:
        var body := StaticBody3D.new()
        var shape := BoxShape3D.new()
        shape.size = size
        var c := CollisionShape3D.new()
        c.shape = shape
        n.add_child(body)
        body.add_child(c)
    return n

func pipe(a: Vector3,b: Vector3,r: float,m: Material) -> MeshInstance3D:
    var cyl := CylinderMesh.new()
    cyl.radial_segments = 12
    cyl.rings = 0
    cyl.top_radius = r
    cyl.bottom_radius = r
    cyl.height = a.distance_to(b)
    cyl.material = m
    var n := MeshInstance3D.new()
    n.mesh = cyl
    add_child(n)
    n.position = (a+b)*0.5
    n.quaternion = Quaternion(Vector3.UP,(b-a).normalized())
    return n

func lettering(words: String, at: Vector3, pixel: float, tint: Color) -> Label3D:
    var l := Label3D.new()
    l.text = words
    l.font_size = 64
    l.outline_size = 0
    l.modulate = tint
    l.pixel_size = pixel
    add_child(l)
    l.position = at
    return l

func prop(path: String, at: Vector3, yaw := 0.0) -> void:
    var n := (load("res://assets/"+path+".glb") as PackedScene).instantiate() as Node3D
    add_child(n)
    n.position = at
    n.rotation.y = yaw

func lamp(at: Vector3,color:Color,power:float) -> void:
    var l := OmniLight3D.new()
    l.light_color = color
    l.light_energy = power
    l.omni_range = 9
    add_child(l)
    l.position = at
    box(at+Vector3.UP*0.19,Vector3(0.7,0.12,0.26),paint("#413d34"))
    box(at,Vector3(0.52,0.11,0.18),paint("#ffe1a3"))

func _ready() -> void:
    if not connected:
        var env := Environment.new()
        var weather := ProceduralSkyMaterial.new()
        weather.sky_top_color = Color("#576869")
        weather.sky_horizon_color = Color("#adb6b1")
        weather.ground_horizon_color = weather.sky_horizon_color
        weather.ground_bottom_color = Color("#676c63")
        weather.sun_angle_max = 2.0
        env.sky = Sky.new()
        env.sky.sky_material = weather
        env.background_mode = Environment.BG_SKY
        env.background_color = Color("#99a6a4")
        env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
        env.ambient_light_color = Color("#c4cbc5")
        env.ambient_light_energy = 0.42
        env.fog_enabled = true
        env.fog_light_color = Color("#aab8b4")
        env.fog_density = 0.007
        shift_sky = env
        if not district:
            var sky := WorldEnvironment.new()
            sky.environment = env
            add_child(sky)
        var sun := DirectionalLight3D.new()
        sun.rotation_degrees = Vector3(-31,-41,0)
        sun.light_color = Color("#e7dcc6")
        sun.light_energy = 0.86
        # All playable architecture fits in one directional shadow split.
        if not district: RenderingServer.directional_shadow_atlas_set_size(1024,true)
        sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
        sun.directional_shadow_max_distance = 30.0
        sun.shadow_enabled = true
        add_child(sun)
    var wall := paint("#efddc1",Brick,0.86)
    var tin := paint("#ccd0b8",Sheet,0.48)
    var iron := paint("#424c45")
    var rust := paint("#755642",Concrete,1.8)
    var floor_mat := paint("#999a86",Concrete,0.6)
    box(Vector3(0,-0.23,1),Vector3(15,0.46,24),floor_mat,true)
    for x in [-7.3,7.3]:
        box(Vector3(x,1,1),Vector3(0.4,2,24),wall,true)
        box(Vector3(x,3,-4.5),Vector3(0.4,4,12.6),wall,true)
    box(Vector3(0,2.4,-10.7),Vector3(15,4.8,0.4),wall,true)
    var seawall: MeshInstance3D
    if not connected: seawall = box(Vector3(0,1.1,13),Vector3(15,2.2,0.4),wall,true)
    # Divided loading doors, clerestory glazing and exposed tied rafters.
    for x in [-5.0,5.0]:
        box(Vector3(x,2.15,1.8),Vector3(4.5,4.3,0.32),wall,true)
        box(Vector3(x,0.64,2),Vector3(4.5,1.24,0.07),paint("#4f655b",Concrete))
    box(Vector3(0,3.8,1.8),Vector3(5.7,1.2,0.35),tin,true)
    for z in [-10,-6,-2,1.8]:
        box(Vector3(0,4.6,z),Vector3(14.8,0.22,0.18),iron)
        for side in [-1,1]:
            pipe(Vector3(0,5.85,z),Vector3(side*7.4,4.6,z),0.11,iron)
            pipe(Vector3(side*3.4,4.6,z),Vector3(0,5.85,z),0.065,iron)
    for side in [-1,1]:
        var roof := box(Vector3(side*3.7,5.29,-4.5),Vector3(7.7,0.13,13.2),tin)
        roof.rotation.z = -side*0.167
    for z in [-8,-4,0]:
        box(Vector3(-7.02,3.35,z),Vector3(0.12,1.5,2.7),paint("#96b6ad"))
        for dz in [-0.85,0,0.85]:
            box(Vector3(-6.93,3.35,z+dz),Vector3(0.09,1.5,0.06),iron)
    lettering("S A L T   H O U S E",Vector3(0,3.83,2.01),0.007,Color("#ebe3c8"))
    lettering("TIDE INTAKE     /     1936",Vector3(0,3.39,2.01),0.0029,Color("#ebe3c8"))
    var poster := StandardMaterial3D.new()
    poster.albedo_texture = preload("order.png")
    var notice := MeshInstance3D.new()
    var paper := QuadMesh.new()
    paper.size = Vector2(0.83,1.15)
    paper.material = poster
    notice.mesh = paper
    add_child(notice)
    notice.position = Vector3(3.66,1.86,2.015)
    for z in [-6,-2]:
        prop("foundry/fabrication_press",Vector3(-4.9,0,z))
        box(Vector3(-4.9,0.45,z),Vector3(2.2,0.9,1.5),iron,true)
        pipe(Vector3(-5.3,1.5,z),Vector3(-6.5,1.5,z),0.3,rust)
    for y in [1.5,2.3]:
        pipe(Vector3(-6.52,y,-10),Vector3(-6.52,y,9.7),0.16,rust)
        for z in [-8,-4,0,4,8]:
            pipe(Vector3(-6.52,y,z),Vector3(-6.52,y,z+0.12),0.22,iron)
    # Pipe bridge crosses the slip and feeds the distant surge tower.
    for x in [-5.8,5.8]:
        box(Vector3(x,2.35,8.8),Vector3(0.18,4.7,0.19),iron,true)
    pipe(Vector3(-7,4.55,8.8),Vector3(11,4.55,8.8),0.32,rust)
    for x in [9,12]:
        pipe(Vector3(x,0,-12),Vector3(x,8.4,-12),0.15,iron)
    pipe(Vector3(10.5,6.6,-12),Vector3(10.5,10.4,-12),2.6,tin)
    for x in [-9,-13,15]:
        pipe(Vector3(x,0,-21),Vector3(x,11+x*0.17,-21),0.64,wall)
    for i in 12:
        var a := float(i)/12
        var b := float(i+1)/12
        pipe(Vector3(-7+15*a,7.5-2*sin(PI*a),3.7+a),Vector3(-7+15*b,7.5-2*sin(PI*b),3.7+b),0.033,iron)
    for x in [-4.3,4.3]:
        box(Vector3(x,0.8,-5.4),Vector3(6,1.6,0.34),tin,true)
    prop("industrial/models/workbench",Vector3(5.6,0,-2.4))
    prop("industrial/models/terminal_monitor",Vector3(5.6,0.86,-2.4))
    prop("industrial/models/steel_locker",Vector3(6,0,-8))
    prop("industrial/models/courtyard_bench",Vector3(-4.9,0,3.15))
    for pos in [Vector3(5,0,4.6),Vector3(5.8,0,4.6),Vector3(5.5,0.57,4.6)]:
        prop("industrial/models/supply_crate",pos)
    for pos in [Vector3(-3.3,2.9,-4.4),Vector3(2.6,2.8,-7.3),Vector3(-3,2.8,2.2)]:
        lamp(pos,Color("#ffc481"),2.4)
    var hum := preload("res://local_ambience.gd").new()
    add_child(hum)
    hum.position = Vector3(-5,1,-2)
    hum.configure(preload("res://assets/industrial/relay_hum.wav"),2.6,20)
    hum.set_level(-29 if district else -20, 0.78)
    if district:
        const Ambience = preload("res://local_ambience.gd")
        Ambience.place(self, Vector3(-3.6, 1.8, -8.6), preload("res://assets/district/intake.wav"), -19, 5, 22)
        Ambience.place(self, Vector3(1, -.2, 13), preload("res://assets/district/water.wav"), -20, 5, 18)

    # Paired wet wells, overhead delivery headers and wheel-operated sluices.
    for x in [-3.6,3.8]:
        pipe(Vector3(x,0,-8.6),Vector3(x,2.7,-8.6),1.08,iron)
        for y in [0.2,1.45,2.66]:
            pipe(Vector3(x,y,-8.6),Vector3(x,y+0.08,-8.6),1.14,rust)
        pipe(Vector3(x,2.7,-8.6),Vector3(x,3.65,-8.6),0.28,rust)
        pipe(Vector3(x,3.6,-8.6),Vector3(x,3.6,-2.5),0.26,rust)
        var hub := Vector3(x,1.5,-7.42)
        var torus := TorusMesh.new()
        torus.inner_radius = 0.26
        torus.outer_radius = 0.31
        torus.material = rust
        var wheel := MeshInstance3D.new()
        wheel.mesh = torus
        add_child(wheel)
        wheel.position = hub
        wheel.rotation.x = PI/2
        for spoke in 3:
            var axis := Vector3(cos(spoke*PI/3),sin(spoke*PI/3),0)*0.28
            pipe(hub-axis,hub+axis,0.028,rust)
    lettering("WELL   2",Vector3(3.8,1.95,-7.49),0.0035,Color("#c8bda2"))
    # Instrument board, shift desk, drain grates and the night crew's enamel mugs.
    box(Vector3(4.65,1.6,-4.98),Vector3(2.4,1.3,0.18),iron)
    for x in [3.94,4.62,5.30]:
        pipe(Vector3(x,1.83,-4.89),Vector3(x,1.83,-4.85),0.19,paint("#d1c9a8"))
        box(Vector3(x,1.84,-4.82),Vector3(0.033,0.22,0.02),iron).rotation.z = x-4.4
        box(Vector3(x,1.28,-4.82),Vector3(0.106,0.17,0.09),rust)
    for z in [-3,-1,1,3]:
        box(Vector3(-2.2,0.015,z),Vector3(0.36,0.028,1.94),paint("#414b45",Tread,1.4))
    for x in [5.2,5.4]:
        pipe(Vector3(x,0.88,-2.35),Vector3(x,1.01,-2.35),0.057,paint("#e6d9ba"))
    # The upper header tank and its ladder break the silhouette above the brick yard.
    var tank := paint("#859b93",Sheet,0.65)
    var center := Vector3(6,0,4.0)
    for dx in [-0.86,0.86]:
        for dz in [-0.7,0.7]:
            var foot := center+Vector3(dx,0,dz)
            pipe(foot,foot+Vector3.UP*4.85,0.12,iron)
    pipe(center+Vector3.UP*4.62,center+Vector3.UP*6.86,1.47,tank)
    for y in [4.67,5.75,6.83]:
        pipe(center+Vector3.UP*y,center+Vector3.UP*(y+0.07),1.52,iron)
    for dx in [-0.26,0.26]:
        var foot := center+Vector3(dx,0.15,1.55)
        pipe(foot,foot+Vector3.UP*6.95,0.036,iron)
    for i in 20:
        var rung := center+Vector3(0,0.34+i*0.34,1.55)
        pipe(rung+Vector3.LEFT*0.26,rung+Vector3.RIGHT*0.26,0.025,rust)
    for x in [-5.7,-4.25]:
        box(Vector3(x,2.52,2.01),Vector3(1.33,1.02,0.15),iron)
        for offset in [-0.31,0.31]:
            box(Vector3(x+offset,2.52,2.10),Vector3(0.52,0.85,0.035),paint("#637b76",Concrete,1.5))
        box(Vector3(x,2.00,2.12),Vector3(1.49,0.09,0.28),floor_mat)
    # Anchor both ends of the suspended feeder to actual insulators.
    for foot in [Vector3(-7,0,3.7),Vector3(8,0,4.7)]:
        pipe(foot,foot+Vector3.UP*7.7,0.11,iron)
        pipe(foot+Vector3.UP*7.35,foot+Vector3.UP*7.56,0.19,tank)
    if connected:
        # Collision for the wells, loose-stock pallets and service consoles.
        for x in [-3.6,3.8]:
            box(Vector3(x,1.34,-8.6),Vector3(1.66,2.68,1.66),iron,true)
        for pos in [Vector3(5.6,.42,-2.4),Vector3(-4.9,.21,3.15)]:
            box(pos,Vector3(1.7,pos.y*2,.54),iron,true)
        box(Vector3(5.5,.39,4.6),Vector3(1.44,.78,.62),iron,true)
    if district:
        loading_slip(seawall, iron, rust)
    preload("res://static_mesh_batches.gd").build(self)

func loading_slip(seawall: MeshInstance3D, iron: Material, rust: Material) -> void:
    var salt := paint("#e0daba",Concrete,1.4)
    var enamel := paint("#487167",Concrete,1.6)
    if not connected:
        # Detach the static body in place before lowering the masonry under the railing.
        seawall.get_child(0).reparent(self)
        (seawall.mesh as BoxMesh).size.y = .32
        seawall.position.y = .16
        for i in range(-3,4):
            var foot := Vector3(i*2.35,.32,13)
            pipe(foot,foot+Vector3.UP*1.88,.055,rust)
            pipe(foot,foot+Vector3.UP*.18,.12,salt)
        for y in [.34,.96,2.15]:
            box(Vector3(0,y,13),Vector3(14.4,.08,.42 if y<.5 else .09),salt if y<.5 else iron)

        # Distant wharf. The current leaves a high tide band on the opposite wall.
        box(Vector3(0,-.52,18),Vector3(40,.2,10),paint("#366568",Concrete,.32))
        box(Vector3(0,.02,23),Vector3(40,1.4,.72),iron)
        box(Vector3(0,-.1,22.62),Vector3(40,.16,.07),salt)
        for i in range(-4,5):
            var x := i*3.1
            pipe(Vector3(x,-.45,22.2),Vector3(x,1.12,22.2),.23,rust)
            box(Vector3(x,-.41,19.5+sin(i)*2),Vector3(1.3+cos(i),.01,.07),paint("#8ea59c"))

    # Flanged delivery main and a lit lintel above the hanging East Quay sign.
    for side in [-1,1]:
        for dx in [0,.16]:
            var collar := Vector3(side*(4.15+dx),4.55,8.8)
            pipe(collar,collar+Vector3.RIGHT*.08,.43,iron)
        box(Vector3(side*5.8,1.05,8.8),Vector3(.23,2.1,.22),enamel)
        box(Vector3(side*5.8,.22,8.8),Vector3(.29,.44,.28),salt)
        box(Vector3(side*2.86,1.54,2.04),Vector3(.21,3.08,.15),rust)
        for i in 4:
            box(Vector3(side*2.86,.42+.45*i,2.13),Vector3(.18,.16,.02),salt)
        # Thin worn stripes stay clear of Orra's moving amber warning.
        for i in 6:
            box(Vector3(side*1.58,.005,2.45+.84*i),Vector3(.115,.008,.76),salt)
        for i in 5:
            box(Vector3(side*(1.67+i*.34),.006,7.5),Vector3(.16,.008,.62),salt).rotation.y = side*.46
    box(Vector3(0,3.12,8.8),Vector3(3.44,.11,.44),enamel)
    var tube := paint("#d4f1df")
    tube.emission_enabled = true
    tube.emission = Color("#98c4af")
    box(Vector3(0,3.04,8.64),Vector3(2.62,.06,.085),tube)

    # Cool intake task light separates the rail and worker from the brick.
    box(Vector3(0,1.46,-10.46),Vector3(4.85,2.92,.06),salt)
    for x in [-.82,.82]:
        pipe(Vector3(x,3.03,-5.7),Vector3(x,4.6,-6),.028,iron)
        box(Vector3(x*1.8,.81,-5.2),Vector3(.26,1.6,.07),enamel)
        for i in 3:
            box(Vector3(x*1.8,.3+.44*i,-5.15),Vector3(.24,.15,.035),salt)
    box(Vector3(0,3.03,-5.7),Vector3(2.1,.13,.32),iron)
    box(Vector3(0,2.95,-5.7),Vector3(1.96,.07,.24),tube)
    var intake := OmniLight3D.new()
    intake.position = Vector3(0,2.71,-5.7)
    intake.light_color = Color("#cbedea")
    intake.light_energy = 2.1
    intake.omni_range = 5.8
    add_child(intake)

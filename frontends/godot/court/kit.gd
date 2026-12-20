extends Node3D
## Metres, +Z frontage, Y up. Only fixed parts enter the Salt House batches.
const TEXTURES = {
    "lime":preload("plaster.png"), "ochre":preload("plaster.png"),
    "brick":preload("brick.png"), "stone":preload("cement.png"),
    "road":preload("cement.png"), "wood":preload("wood.png"),
    "teal":preload("plaster.png"), "steel":preload("cement.png"),
    "rust":preload("cement.png"), "cream":preload("plaster.png"),
    "salt":preload("cement.png"), "green":preload("../salt_house/sheet.png"),
    "patch":preload("plaster.png"), "paint":preload("cement.png")
}
const TINT = {
    "lime":"d6ded9","cream":"ffffff","ochre":"d79660","brick":"f2ddd1",
    "wood":"fff5ea","stone":"dadad3","road":"817f77","teal":"538e85",
    "steel":"535b5c","rust":"b56138","glass":"243939","light":"ffd18b",
    "blue":"568192","linen":"d4c7a6","red":"c63327", "green":"488769", "paint":"ffbc53",
    "salt":"fffae5","patch":"b8aa96","tube":"daffff","enamel":"173038","sage":"738969"
}
const MODELS = {
    "fan":preload("extractor.glb"),
    "bed":preload("../assets/industrial/models/rowhouse_bed.glb"),
    "bench":preload("../assets/industrial/models/workbench.glb"),
    "locker":preload("../assets/industrial/models/steel_locker.glb"),
    "monitor":preload("../assets/industrial/models/terminal_monitor.glb"),
    "crate":preload("../assets/industrial/models/supply_crate.glb")
}
var fixed := Node3D.new()
var yard
var surfaces := {}
var doors := []
var sites := {}

func start(host: Node3D) -> void:
    yard = host
    add_child(fixed)

func bake() -> void:
    preload("../static_mesh_batches.gd").build(fixed)
    for node in fixed.find_children("*","MeshInstance3D",true,false):
        if not node.mesh: node.free()

func material(key: String) -> StandardMaterial3D:
    if key not in surfaces:
        var m := StandardMaterial3D.new()
        m.albedo_color = Color(TINT[key])
        if key in TEXTURES:
            m.albedo_texture = TEXTURES[key]
            m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
            m.uv1_triplanar = true
            m.uv1_world_triplanar = true
            m.uv1_scale = Vector3.ONE / 3.2
        if key == "light":
            m.emission_enabled = true
            m.emission = Color("#a95c27")
        elif key == "tube":
            m.emission_enabled = true
            m.emission = Color("a6e5ec")
        surfaces[key] = m
    return surfaces[key]

func box(at: Vector3, size: Vector3, skin: String, solid := false, parent: Node3D = fixed) -> MeshInstance3D:
    var n: MeshInstance3D = yard._box(parent,at,size,"ffffff",solid)
    n.material_override = material(skin)
    # Only use the opaque core of static wall and floor boxes. Never infer
    # a blocker from a batch's bounds, which may span a window or a door.
    if yard.connected and parent == fixed and solid and skin != "glass" and size[size.min_axis_index()] > .04:
        var broad := int(size.x > 1.25) + int(size.y > 1.25) + int(size.z > 1.25)
        if broad >= 2:
            var shape := BoxOccluder3D.new()
            shape.size = size - Vector3.ONE*.04
            var blocker := OccluderInstance3D.new()
            blocker.occluder = shape
            blocker.position = at
            fixed.add_child(blocker)
    return n

func model(key: String, at: Vector3, yaw := 0.0) -> Node3D:
    var n: Node3D = MODELS[key].instantiate()
    fixed.add_child(n)
    n.position = at
    n.rotation.y = yaw
    return n

func signboard(at: Vector3, caption: String, width: float, side := 1, height := .51) -> void:
    box(at,Vector3(width,height,.08),"enamel")
    for y in [-1,1]:
        box(at+Vector3(0,y*(height*.5-.035),.044*side),Vector3(width-.08,.018,.012),"linen")
    var label := Label3D.new()
    label.text = caption
    label.position = at + Vector3(0,0,.048*side)
    label.rotation.y = 0 if side == 1 else PI
    label.font_size = 64
    label.outline_size = 0
    label.pixel_size = minf(height*.015,width/(caption.length()*46))
    label.modulate = Color("#fff0c8")
    label.double_sided = false
    add_child(label)

func strip(at: Vector3, width: float, warm := true, reach := 3.2) -> void:
    box(at,Vector3(width+.16,.12,.27),"steel")
    box(at-Vector3.UP*.075,Vector3(width,.06,.17),"light" if warm else "tube")
    var bulb := OmniLight3D.new()
    bulb.position = at-Vector3.UP*.25
    bulb.omni_range = reach
    bulb.light_color = Color("ffbf76" if warm else "c3efff")
    bulb.light_energy = 1.65
    add_child(bulb)

func pipe(a: Vector3, b: Vector3, radius := .055, skin := "rust") -> void:
    var n := MeshInstance3D.new()
    var c := CylinderMesh.new()
    c.radial_segments = 8
    c.rings = 0
    c.top_radius = radius
    c.bottom_radius = radius
    c.height = a.distance_to(b)
    n.mesh = c
    n.position = (a+b)*.5
    n.quaternion = Quaternion(Vector3.UP,(b-a).normalized())
    n.material_override = material(skin)
    fixed.add_child(n)

func window(at: Vector3, side: int, warm: bool, shutters := false) -> void:
    box(at,Vector3(1.63,1.94,.15),"steel")
    for x in [-.37,.37]:
        for y in [-.26,.59]:
            box(at+Vector3(x,y,.09*side),Vector3(.66,1.14 if y<0 else .44,.05),"light" if warm else "glass")
    box(at+Vector3(0,-.96,.11*side),Vector3(1.88,.12,.38),"stone")
    box(at+Vector3(0,1,.05*side),Vector3(1.86,.13,.24),"lime")
    if shutters:
        for x in [-1.04,1.04]:
            box(at+Vector3(x,0,0),Vector3(.41,1.8,.11),"teal")
            for y in 8:
                box(at+Vector3(x,.7-y*.2,.07*side),Vector3(.36,.055,.06),"steel")

func rail(at: Vector3, width: float) -> void:
    for y in [.12,.87]:
        box(at+Vector3.UP*y,Vector3(width,.06,.065),"steel")
    for i in range(13):
        box(at+Vector3(width*(i/12.0-.5),.45,0),Vector3(.037,.88,.04),"steel")

func balcony(at: Vector3, side: int) -> void:
    box(at+Vector3(0,0,.54*side),Vector3(2.8,.15,1.23),"stone")
    rail(at+Vector3(0,0,1.12*side),2.7)
    for x in [-1.32,1.32]:
        box(at+Vector3(x,.45,.56*side),Vector3(.07,.9,1.1),"teal")
    box(at+Vector3(-.6,.24,.8*side),Vector3(.86,.3,.38),"rust")
    for i in 5:
        box(at+Vector3(-.9+i*.15,.49,.8*side),Vector3(.14,.28+(i%2)*.24,.19),"sage").rotation.z = .4-i*.2

func portal(at: Vector3, side: int, caption: String) -> void:
    box(at+Vector3(0,1.16,0),Vector3(1.68,2.32,.16),"wood")
    for x in [-.88,.88]:
        box(at+Vector3(x,1.18,0),Vector3(.13,2.36,.34),"stone")
        box(at+Vector3(x*.46,1.68,.1*side),Vector3(.66,.93,.05),"glass")
        box(at+Vector3(x*.46,.6,.1*side),Vector3(.66,.89,.05),"teal")
    box(at+Vector3(0,1,.15*side),Vector3(.32,.08,.08),"light")
    signboard(at+Vector3(0,2.57,.14*side),caption,2.66,side)
    box(at+Vector3(0,2.91,.56*side),Vector3(3.1,.12,1.36),"steel")
    box(at+Vector3(0,2.82,.91*side),Vector3(1.1,.05,.1),"light")

func sliding_door(at: Vector3, width := 1.6, towards := -1) -> void:
    var panel := StaticBody3D.new()
    panel.set_meta("passage", true)
    add_child(panel)
    panel.position = at
    var h := 2.44 if width > 1.6 else 2.32
    box(Vector3(0,h*.5,0),Vector3(width-.01,h,.09),"teal",true,panel)
    for side in [-1,1]:
        box(Vector3(0,1.65,.05*side),Vector3(1.14,.72,.025),"glass",false,panel)
        box(Vector3(.61,.95,.1*side),Vector3(.065,.4,.07),"linen",false,panel)
    box(at+Vector3.UP*(h+.07),Vector3(width*2,.12,.18),"steel")
    doors.append({"panel":panel,"at":at,"open":false,"moving":false,"width":width,"fraction":0.0,"towards":towards})

func door_at(at: Vector3) -> Dictionary:
    for d in doors:
        if at.distance_to(d.at)<1.9: return d
    return {}

func passage_ahead(at: Vector3, destination: Vector3) -> Dictionary:
    for d in doors:
        var center: Vector3 = to_global(d.at)
        var relative := at - center
        if absf(relative.x) > d.width*.5+.26 or absf(relative.z) > 1.25 or absf(relative.y) > 1.6: continue
        if d.moving or (not d.open and relative.z * (destination.z - center.z) <= .04):
            return d
    return {}

func in_passage(d: Dictionary, actor: Node3D) -> bool:
    var gap: Vector3 = actor.global_position - to_global(d.at)
    var margin := .92 if actor == yard.pawn and actor.carrying_case else .54
    return absf(gap.y)<2.35 and absf(gap.z)<margin and absf(gap.x)<d.width*.5+margin

func obstructed(d: Dictionary) -> bool:
    if in_passage(d,yard.pawn) or (yard.companion and in_passage(d,yard.companion)): return true
    var box_shape := BoxShape3D.new()
    box_shape.size = Vector3(d.width+.15,2.4,.48)
    var query := PhysicsShapeQueryParameters3D.new()
    query.shape = box_shape
    query.transform = Transform3D(Basis.IDENTITY,to_global(d.at+Vector3.UP*1.22))
    query.collision_mask = 4 | 8
    return not get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func toggle(d: Dictionary, occupants: Array = []) -> void:
    if d.moving or d.get("locked",false): return
    if yard.connected:
        if d.open and obstructed(d): return
    elif in_passage(d, yard.pawn): return
    if d.open:
        for actor in occupants:
            if in_passage(d, actor): return
    d.moving = true
    d.open = not d.open
    preload("../local_ambience.gd").cue(self, d.at + Vector3.UP * 1.8, preload("../assets/district/slide.wav"), -10)
    if yard.connected:
        set_physics_process(true)
        return
    var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
    tween.tween_property(d.panel,"position",d.at+Vector3.LEFT*(1.63 if d.open else 0.0),.43)
    tween.finished.connect(func(): d.moving = false)

func restore_door(d: Dictionary, opened: bool, fraction: float) -> void:
    d.open = opened
    d.fraction = clampf(fraction,0,1)
    d.moving = not is_equal_approx(d.fraction,1.0 if opened else 0.0)
    d.panel.position = d.at + Vector3.RIGHT*((d.width+.03)*d.fraction*d.towards)
    if d.moving: set_physics_process(true)

func _physics_process(delta: float) -> void:
    if not yard or not yard.connected:
        set_physics_process(false)
        return
    if yard.paused: return
    var active := false
    for d in doors:
        if not d.moving: continue
        if not d.open and obstructed(d): d.open = true
        var goal := 1.0 if d.open else 0.0
        d.fraction = move_toward(d.fraction,goal,delta/.43)
        d.panel.position = d.at + Vector3.RIGHT*((d.width+.03)*d.fraction*d.towards)
        d.moving = d.fraction != goal
        active = active or d.moving
    set_physics_process(active)

func stairs(at: Vector3) -> void:
    # Ascend towards -Z. Continuous slope for the capsule and chase camera.
    for i in 16:
        box(at+Vector3(0,.2*i+.1,-.3*i-.15),Vector3(2,.2,.3),"stone")
        box(at+Vector3(0,.2*i+.2,-.3*i-.04),Vector3(2,.018,.08),"rust")
    var slope := StaticBody3D.new()
    slope.set_meta("walk_slope", true)
    add_child(slope)
    slope.position = at+Vector3(0,1.54,-2.4)
    slope.rotation.x = atan2(3.2,4.8)
    yard._collision_box(slope,Vector3.ZERO,Vector3(2,.18,5.77))
    box(at+Vector3(0,3.1,-5.7),Vector3(2.2,.2,1.8),"stone",true)
    for x in [-1,1]:
        var a := at+Vector3(x,1,0)
        pipe(a,a+Vector3(0,3.2,-4.8),.05,"steel")
        for i in 9:
            var b := a+Vector3(0,.4*i,-.6*i)
            pipe(b-Vector3.UP,b,.032,"steel")
        yard._collision_box(self,at+Vector3(x,2.1,-3.3),Vector3(.1,4.2,6.6))

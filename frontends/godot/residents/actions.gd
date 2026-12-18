extends RefCounted
## Local pose targets for the authored furniture. Props are visual supplies,
## never an inventory item or an additional production transaction.
const SEATS := {
    "Breakfast": Vector3(-22.83, .49, 43.34),
    "Bed": Vector3(-20.79, .67, 38.9),
    "Waiting": Vector3(2.5, .49, 25.31),
    "Break": Vector3(8.7, .49, 15.25)
}
const HANDS := ["Packing", "Reception", "Desk", "Treatment"]
const BENCH := Vector3(8.64,1.119,18.55)
var seat := preload("seated.gd").new()
var hands := preload("../workwear_contacts.gd").new()
static var carton_mesh: ArrayMesh
static var file_mesh: ArrayMesh
var package := MeshInstance3D.new()
var file := MeshInstance3D.new()
var socket := Node3D.new()
var sit := 0.0
var seated_at := Vector3.ZERO
var phase := 0.0
var was_handling := false
var door_time := 0.0
var handle := Vector3.ZERO
var yaw := 0.0
var cases := preload("../carry_presentation.gd").new()
var held: Node3D

func carry(rig: Node3D, item: Variant) -> void:
    if item == null:
        held = null
        cases.keep({})
        return
    var id := int(item)
    cases.keep({id:true})
    cases.place_case(id,preload("../local_inventory.gd").Case,rig,Vector3(0,.92,-.34),true)
    held = cases.items[id]

static func prop(pieces: Array, material: StandardMaterial3D) -> ArrayMesh:
    # A rigid prop moves as a whole. Bake the coloured parts once, keeping
    # flat face normals and the same winding as the original boxes.
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    surface.set_material(material)
    var box := BoxMesh.new()
    for piece in pieces:
        box.size = piece[0]
        var face := box.get_mesh_arrays()
        surface.set_color(Color(piece[2]))
        for i in face[Mesh.ARRAY_INDEX]:
            surface.set_normal(face[Mesh.ARRAY_NORMAL][i])
            surface.add_vertex(face[Mesh.ARRAY_VERTEX][i] + piece[1])
    return surface.commit()

static func build_props() -> void:
    var material := StandardMaterial3D.new()
    material.vertex_color_use_as_albedo = true
    material.vertex_color_is_srgb = true
    material.roughness = .83
    carton_mesh = prop([
        [Vector3(.4,.23,.27),Vector3.ZERO,"ba874c"],
        [Vector3(.075,.235,.276),Vector3(.07,0,0),"e5ce92"],
        [Vector3(.13,.072,.005),Vector3(-.085,0,-.136),"e5ead4"]
    ],material)
    var pages := [
        [Vector3(.34,.038,.24),Vector3.ZERO,"28545e"],
        [Vector3(.302,.009,.21),Vector3(.01,.021,0),"eee3c4"]
    ]
    for line in 3:
        pages.append([Vector3(.17,.002,.008),Vector3(.034,.026,-.058+line*.03),"416063"])
    file_mesh = prop(pages,material)

func setup(rig: Node3D) -> void:
    rig.skeleton.add_child(seat)
    rig.skeleton.add_child(hands)
    rig.add_child(socket)
    socket.add_child(package)
    package.top_level = true
    socket.add_child(file)
    if not carton_mesh: build_props()
    package.mesh = carton_mesh
    file.mesh = file_mesh
    file.hide()
    package.hide()
    hands.active = false
    seat.active = false

func reach(at: Vector3) -> void:
    handle = at
    door_time = .5

func update(body: CharacterBody3D, delta: float, speed: float) -> void:
    var rig: Node3D = body.rig
    var place: String = str(body.row.place) if body.row.performing and body.status == "Arrived" else ""
    var sitting := SEATS.has(place)
    var stowing := place=="Locker" and held != null
    var handling := place in HANDS or stowing
    if sitting:
        seated_at = body.frame * SEATS[place]
    sit = move_toward(sit, 1.0 if sitting else 0.0, delta * 1.45)
    if sitting or handling:
        yaw = PI
        if place == "Treatment" or place == "Bed": yaw = PI * .5
        if stowing: yaw = 0.0
        yaw += body.frame.basis.get_euler().y
    if handling or sit > 0:
        body.rotation.y = lerp_angle(body.rotation.y, yaw, minf(1, delta * 9))
    seat.weight = smoothstep(0, 1, sit)
    var stand_height: float = rig.figure.scale.y * .92
    rig.position = rig.get_parent().to_local(seated_at + Vector3.UP * (.095 - stand_height)) * seat.weight if sit > 0 else Vector3.ZERO
    phase = phase + delta if handling and was_handling else 0.0
    was_handling = handling
    # Put the carton down at the end of each work beat. The hand targets
    # follow it to the surface, and it stays there during a rest break.
    var cycle := fposmod(phase, 3.0)
    var lift := smoothstep(.33,1.12,cycle) * (1.0-smoothstep(1.81,2.7,cycle))
    var slide := .122 * sin(phase * PI / 3.0)
    var lean := .13 + .16 * (1.0-lift) if handling else .08 * sit
    var gaze := .41 - .11 * lift if handling else .16 * sit
    seat.lean = move_toward(seat.lean,lean,delta*.9)
    seat.gaze = move_toward(seat.gaze,gaze,delta*1.35)
    seat.active = sit > 0 or seat.gaze > .001
    door_time = maxf(0,door_time-delta)
    package.visible = body.row.position.space == "workshop.office" and body.row.place in ["Packing","Break"]
    file.visible = handling and place != "Packing" and not stowing
    hands.active = handling or door_time > 0 or sit > 0 or held != null
    hands.grip = socket if hands.active else null
    hands.support_hand_only = door_time > 0
    socket.rotation = Vector3.ZERO
    if package.visible:
        package.global_transform = body.frame * Transform3D(Basis(Vector3.UP,PI),BENCH)
    if held and door_time <= 0:
        var put_down := smoothstep(.5, 2.4, phase) if stowing else 0.0
        held.position = Vector3(0,1.035,-.34).lerp(Vector3(0,.94,-.59),put_down)
        hands.grip = held
        hands.grip_size = held.bounds
    elif place == "Packing":
        hands.grip_size = Vector3(.43,.23,.27)
        var raised := Vector3(slide,1.265,-.375)
        package.global_position = (body.frame * BENCH).lerp(rig.to_global(raised),lift)
        if cycle >= 2.7 and cycle - delta < 2.7:
            preload("../local_ambience.gd").cue(package, Vector3.ZERO, preload("../assets/foundry/wood_contact.wav"), -15)
        package.rotation = Vector3(-.2*lift, PI+slide*lift,0)
        socket.global_transform = package.global_transform
    elif handling:
        hands.grip_size = Vector3(.36,.04,.24)
        socket.position = Vector3(slide*.6, 1.04 + lift*.14, -.48 + lift*.13)
        socket.rotation.x = -.32*lift
    elif door_time > 0:
        hands.grip_size = Vector3.ZERO
        socket.global_position = handle
    elif sit > 0:
        hands.grip_size = Vector3(.45,.1,0)
        socket.position = Vector3(0,1.033,-.31)
    rig.set_grasp(.68 if held or (handling and cycle > .2 and cycle < 2.8) else 0.0)
    rig.pose(speed, true, handling or held != null)

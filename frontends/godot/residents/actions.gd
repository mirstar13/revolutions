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
var seat := preload("seated.gd").new()
var hands := preload("../workwear_contacts.gd").new()
var package := Node3D.new()
var file := Node3D.new()
var socket := Node3D.new()
var sit := 0.0
var seated_at := Vector3.ZERO
var phase := 0.0
var door_time := 0.0
var handle := Vector3.ZERO
var yaw := 0.0

func piece(holder: Node3D, size: Vector3, offset: Vector3, color: String) -> void:
    var node := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = size
    var material := StandardMaterial3D.new()
    material.albedo_color = Color(color)
    material.roughness = .83
    box.material = material
    node.mesh = box
    node.position = offset
    holder.add_child(node)

func setup(rig: Node3D) -> void:
    rig.skeleton.add_child(seat)
    rig.skeleton.add_child(hands)
    rig.add_child(socket)
    socket.add_child(package)
    socket.add_child(file)
    piece(package,Vector3(.4,.23,.27),Vector3.ZERO,"ba874c")
    piece(package,Vector3(.075,.235,.276),Vector3(.07,0,0),"e5ce92")
    piece(package,Vector3(.13,.072,.005),Vector3(-.085,0,-.136),"e5ead4")
    piece(file,Vector3(.34,.038,.24),Vector3.ZERO,"28545e")
    piece(file,Vector3(.302,.009,.21),Vector3(.01,.021,0),"eee3c4")
    for line in 3:
        piece(file,Vector3(.17,.002,.008),Vector3(.034,.026,-.058+line*.03),"416063")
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
    var handling := place in HANDS
    if sitting:
        seated_at = SEATS[place]
        seated_at.y += 40
    sit = move_toward(sit, 1.0 if sitting else 0.0, delta * 1.45)
    if sitting or handling:
        yaw = PI
        if place == "Treatment" or place == "Bed": yaw = PI * .5
    if handling or sit > 0:
        body.rotation.y = lerp_angle(body.rotation.y, yaw, minf(1, delta * 9))
    seat.weight = smoothstep(0, 1, sit)
    seat.active = sit > 0
    var stand_height: float = rig.figure.scale.y * .92
    rig.position = rig.get_parent().to_local(seated_at + Vector3.UP * (.095 - stand_height)) * seat.weight if sit > 0 else Vector3.ZERO
    phase += delta
    door_time = maxf(0,door_time-delta)
    package.visible = place == "Packing"
    file.visible = handling and not package.visible
    hands.active = handling or door_time > 0 or sit > 0
    hands.grip = socket if hands.active else null
    hands.support_hand_only = door_time > 0
    if handling:
        var lift := .5 - .5 * cos(phase * 2.45)
        var slide := .105 * sin(phase * 1.225)
        if package.visible:
            hands.grip_size = Vector3(.43,.23,.27)
            socket.position = Vector3(slide,1.08+lift*.16,-.52+lift*.19)
            socket.rotation.x = -.12*lift
        else:
            hands.grip_size = Vector3(.36,.04,.24)
            socket.position = Vector3(slide*.6, .99 + lift*.14, -.47 + lift*.13)
            socket.rotation.x = -.32*lift
    elif door_time > 0:
        hands.grip_size = Vector3.ZERO
        socket.global_position = handle
    elif sit > 0:
        hands.grip_size = Vector3(.45,.1,0)
        socket.position = Vector3(0,1.033,-.31)
    rig.set_grasp(.68 if handling else 0.0)
    rig.pose(speed, true, handling)

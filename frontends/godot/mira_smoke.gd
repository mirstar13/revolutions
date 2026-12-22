extends "res://slip_smoke.gd"

var wrists: Array[Vector3] = []

# Read after IK, before Godot restores the animation pose.
func sample() -> void:
    if not is_instance_valid(actor.contacts.grip): return
    var sk: Skeleton3D = actor.body_mesh.skeleton
    wrists.clear()
    for side in [".L", ".R"]:
        var joint := sk.get_bone_global_pose(sk.find_bone("Wrist"+side))
        wrists.append(actor.contacts.grip.to_local(sk.to_global(joint.origin)))

func fingers(stock: float, rim: float) -> void:
    var body = actor.body_mesh
    for level in [1,2,0]:
        body.set_detail(level)
        check(body.hands.size()==2,"Both hands at level %d" % level)
        for hand in body.hands:
            check(is_equal_approx(hand.get_blend_shape_value(hand.find_blend_shape_by_name("Grip")),stock),"Stock grip after swap")
            check(is_equal_approx(hand.get_blend_shape_value(hand.find_blend_shape_by_name("Cradle")),rim),"Case grip after swap")

func check_lid(item: RigidBody3D) -> void:
    # The thumb pads end 90 mm forward of the wrist, on the top of the lid.
    var lid: MeshInstance3D = item.find_child("lid",true,false)
    var box: AABB = (item.global_transform.affine_inverse()*lid.global_transform)*lid.get_aabb()
    check(wrists.size()==2,"Both case wrists sampled")
    for pos in wrists:
        var pad := pos+Vector3(0,.056,-.089)
        check(box.grow(.004).has_point(pad) and absf(pad.y-box.end.y)<.004,"Thumb on case lid")

func _run() -> void:
    await start()
    await approach(false)
    actor.contacts.modification_processed.connect(sample)
    await key(KEY_E)
    await frames(18)
    check(shift.equipped and actor.contacts.grip == shift.held,"Issued Kestrel")
    print("Stock wrists ", wrists)
    check(wrists.size()==2 and wrists[0].distance_to(Vector3(-.059,-.025,-.002))<.006
        and wrists[1].distance_to(Vector3(.065,-.030,.144))<.006,"Stock sockets after IK")
    fingers(1,0)
    await key(KEY_G)
    await frames(4)
    check(not shift.equipped and actor.contacts.grip == null,"Released both wrists on stow")
    fingers(0,0)
    await key(KEY_G)
    await walk(33,29.52)
    await aim(shift.guard.global_position+Vector3.UP)
    await click()
    await frames(23)
    await aim(shift.guard.global_position+Vector3.UP)
    await click()
    check(shift.phase=="Repelled","Live issue still works")
    await walk(33,25.08)
    var item = shift.debris_cases[0]
    for i in 3: await aim(item.global_position)
    await key(KEY_F)
    check(shift.handling.held==item,"Lifted case")
    await face(33,22,-.18)
    await frames(30)
    print("Case wrists ", wrists)
    check_lid(item)
    await face(33,22,-.78)
    await frames(46)
    check_lid(item)
    await face(36,24,-.67)
    await frames(35)
    check_lid(item)
    fingers(0,1)
    await key(KEY_F)
    await frames(6)
    check(shift.handling.held==null and actor.contacts.grip==shift.held,"Case released")
    fingers(1,0)
    await finish("mira-grip")

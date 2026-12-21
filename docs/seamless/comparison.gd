extends "timing.gd"
## Matched first-person stills in the two real games. Use room-local
## coordinates inside because the v7 intake lived 40 m above the street.

func still(label: String, x: float, z: float, forward: float, pitch: float) -> void:
    var room = game.spaces.room
    var target := Vector3(x,0,z)
    var point: Vector3 = room.to_global(target) if room else target
    await walk(point.x,point.z)
    var aim: Vector3 = actor.global_position+(room.global_basis.z if room else Vector3.BACK)*forward
    await face(aim.x,aim.z,pitch)
    await draws(6)
    var feet: Vector3 = room.to_local(actor.global_position) if room else actor.global_position
    var camera := root.get_camera_3d()
    var sight: Vector3 = -camera.global_basis.z
    if room: sight = room.global_basis.inverse()*sight
    require(feet.distance_to(target)<.08 and camera==actor.eyes,"Unmatched eye at "+label)
    var version: int = game.state.campaign.version
    if not route_only:
        var path := OS.get_environment("VELIN_COMPARE_DIR").path_join("v%d-%s.png"%[version,label])
        require(root.get_texture().get_image().save_png(path)==OK,"Save "+path)
    print("MATCH ",JSON.stringify({"campaign":version,"label":label,"space":game.state.space,
        "feet":[feet.x,feet.y,feet.z],"sight":[sight.x,sight.y,sight.z],"fov":camera.fov}))

func _run() -> void:
    route_only = OS.get_cmdline_user_args().has("--route-only")
    game = preload("res://main.tscn").instantiate()
    root.add_child(game)
    actor = game.yard.pawn
    connected = game.state.campaign.version==8
    require(connected or game.state.campaign.version==7,"Only v7 and v8")
    await ticks(60)
    await walk(0,17)
    await still("works",4.25,18.2,-7,.16)
    await still("street",-.4,18.9,8,.21)
    await still("door",-2.75,23.2,5,.18)
    await walk(-2.75,24.88)
    if connected:
        await gate(-2.75,27.5)
        await walk(-2.75,27.5)
        require(game.spaces.walk.accepted==1,"Walk through the clinic door")
    else:
        key(KEY_X)
        await ticks(24)
    require(game.state.space=="clinic.intake" and game.spaces.room!=null,"Reach intake")
    await still("intake",0,27.5,-4,-.07)
    await still("pane",-1.95,27.1,8,-.04)
    game.queue_free()
    await ticks(3)
    print("COMPARISON v",8 if connected else 7," failures=",failures)
    quit(1 if failures else 0)

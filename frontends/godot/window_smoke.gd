extends "res://flights_smoke.gd"
## Walk up before Oren leaves for work. No clock or resident interventions.
var watching := false
var visible_steps := 0
var first_seen := Vector3.ZERO
var last_seen := Vector3.ZERO

func pane_ray(a: Vector3, b: Vector3, pane: StaticBody3D) -> bool:
    var space := actor.get_world_3d().direct_space_state as PhysicsDirectSpaceState3D
    var ray := PhysicsRayQueryParameters3D.create(a,b,1,[actor.get_rid()])
    if space.intersect_ray(ray).get("collider") != pane: return false
    ray.exclude = [actor.get_rid(),pane.get_rid()]
    return space.intersect_ray(ray).is_empty()

func monitor() -> void:
    super()
    if not measured or game.state.space!="court.2": return
    var camera := root.get_camera_3d()
    var pane: StaticBody3D = game.spaces.walk.rooms["court.2"].glazing
    check(camera.global_position.z < pane.global_position.z-.04,"Upper camera stays inside at the pane and on the turn")
    if not watching: return
    var worker = game.population.bodies[2]
    var target: Vector3 = worker.global_position+Vector3.UP*1.15
    if worker.status != "Walking" or not worker.is_visible_in_tree() or not camera.is_position_in_frustum(target): return
    if not pane_ray(camera.global_position,target,pane): return
    # The projected coordinates are canvas pixels, even on a headless
    # 64-pixel surface. Keep Oren's torso clear of Mira and the mullion.
    var eye := camera.global_position
    var through := eye.lerp(target,(pane.global_position.z-eye.z)/(target.z-eye.z))
    if absf(through.x+22.29)<.09 or absf(through.x-pane.global_position.x)>1.21: return
    if view=="third":
        var at := camera.unproject_position(target)
        var head := camera.unproject_position(actor.head.global_position)
        if absf(at.x-head.x)<root.get_visible_rect().size.x*.13: return
    if not visible_steps: first_seen = target
    last_seen = target
    visible_steps += 1

func passage() -> void:
    var leaf: Dictionary = game.spaces.walk.door_at(actor.position)
    check(not leaf.is_empty(),"Reached a sliding door")
    if leaf.is_empty(): return
    if leaf.open and not leaf.moving: return
    if not leaf.open: await key(KEY_E)
    await frames(30)

func see_street() -> void:
    await walk(0,12.2,true)
    await walk(-6.48,19.65,true)
    await walk(-6.4,35.87,true)
    await walk(-4.75,36.73,true)
    await walk(-4.75,48.15,true)
    # Keep right to pass Oren coming down the same flight.
    await walk(-27.64,45.68,true)
    await face(-27.64,43.2)
    await passage()
    await walk(-27.64,36.62,true)
    await walk(-23.56,38.67,true)
    await passage()
    await walk(-23.56,40.86,true)
    await walk(-21.28,41.44,true)
    await walk(-21.28,44.17,true)
    await face(-20.3,46.2,-1.05)
    var pane: StaticBody3D = game.spaces.walk.rooms["court.2"].glazing
    var mid := pane.global_position + Vector3.RIGHT*.5
    check(pane_ray(mid+Vector3.FORWARD,mid+Vector3.BACK,pane) and pane_ray(mid+Vector3.BACK,mid+Vector3.FORWARD,pane),"Single solid pane from either side")
    for x in [-1.76,1.76]:
        var wall: Vector3 = pane.global_position+Vector3.RIGHT*x
        check(solid(wall+Vector3.FORWARD,wall+Vector3.BACK) and not pane_ray(wall+Vector3.FORWARD,wall+Vector3.BACK,pane),"Opaque jamb")
    watching = true
    while steps < 1790: await physics_frame
    watching = false
    print("SIGHT ",view," resident=2 steps=",visible_steps," metres=",last_seen.distance_to(first_seen)," from=",first_seen," to=",last_seen)
    check(visible_steps>30 and first_seen.distance_to(last_seen)>1,"Oren walks below the window")
    await face(-21.28,45.6)
    Input.action_press(&"yard_forward")
    await frames(24)
    Input.action_release(&"yard_forward")
    await frames(10)
    check(absf(actor.position.z-pane.global_position.z+.45)<.02,"Mira stops at the sill")
    await face(-21.28,41.06)
    await frames(25)
    await walk(-21.23,41.06)
    await walk(-23.56,40.86)
    await walk(-23.56,38.47)
    await walk(-24.49,37.08)
    await walk(-28.2,36.64)
    await face(-28.2,43.9,-.60)
    await frames(56)
    await walk(-28.2,43.36)
    await walk(-28.2,48.15)
    await walk(-21.8,48.15)
    await face(-21.8,44.6,.59)
    await frames(64)
    var camera := root.get_camera_3d()
    var point := Vector3(-21.75,4.95,44.16)
    check(camera.is_position_in_frustum(point) and pane_ray(camera.global_position,point,pane),"Reverse view into the upper kitchen")
    check(spaces==["court.1","court.2","court.1","clinic.street"],"Out and back through both links")

func clinic_window() -> void:
    await walk(0,17)
    await walk(3.13,23.60)
    await face(0,31.1,.01)
    var pane: StaticBody3D = game.spaces.walk.rooms["clinic.intake"].glazing
    var camera := root.get_camera_3d()
    var worker = game.population.bodies[3]
    for tick in 1100:
        if worker.status=="Arrived" and worker.row.position.space=="clinic.intake": break
        await physics_frame
    var target: Vector3 = worker.global_position+Vector3.UP*1.48
    check(worker.is_visible_in_tree() and camera.is_position_in_frustum(target) and pane_ray(camera.global_position,target,pane),"Sela behind the observation pane")
    await frames(40)
    await walk(-2.75,23.58)
    await walk(-2.75,24.88)
    await face(-2.75,27)
    await passage()
    await walk(-2.75,27.43)
    await walk(1.95,27.9)
    await face(5.2,21.82,-.06)
    var walkers := {}
    for tick in 180:
        await physics_frame
        for resident in game.yard.block.street_residents.values():
            target = resident.global_position+Vector3.UP*1.38
            if resident.is_visible_in_tree() and camera.is_position_in_frustum(target) and pane_ray(camera.global_position,target,pane):
                walkers[resident.resident_name] = true
    print("SIGHT ",view," clinic resident=3 exterior=",walkers.keys())
    check(not walkers.is_empty(),"Pedestrians visible from the clinic bay")
    await walk(-2.75,27.5)
    await walk(-2.75,24.5)
    check(spaces==["clinic.intake","clinic.street"],"Left by the same door")

func _run() -> void:
    await start()
    if OS.get_cmdline_user_args().has("--clinic"):
        await clinic_window()
        await finish("glass")
    else:
        await see_street()
        await finish("window")

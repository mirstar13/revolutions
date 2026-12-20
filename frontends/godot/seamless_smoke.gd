extends "res://workshop_smoke.gd"
## Play through the ordinary campaign. The only driver inputs are movement
## actions and mouse/key events. Monitor every physics tick, including stops.

var game
var actor
var view := "first"
var measured := false
var previous: Vector3
var previous_camera: Vector3
var camera_id: int
var pawn_id: int
var resets: int
var steps := 0
var peak := 0.0
var lens_peak := 0.0
var people := {}
var street_people := {}
var spaces := []
var previous_space := ""
var last_aim := Vector2.ZERO
var last_velocity := Vector3.ZERO
var held
var peer_id: int
var previous_peer: Vector3
var partner_space := ""
var followed := 0
var lagged := false
var mounted := {}
var case_id := 0
var ambience := []
var camera_query := PhysicsPointQueryParameters3D.new()

func _initialize() -> void:
    call_deferred("_run")

func start() -> void:
    game = preload("main.tscn").instantiate()
    root.add_child(game)
    await frames(10)
    actor = game.yard.pawn
    check(game.state.campaign.version == 8 and game.spaces.walk != null, "Default walking campaign")
    if OS.get_cmdline_user_args().has("--third"):
        await key(KEY_V)
        view = "third"
    else:
        # Match the input dispatch interval in both views before measuring.
        await frames(3)
    check(actor.third_person == (view == "third"),"Requested player camera")
    physics_frame.connect(monitor)
    begin_measurement()

func begin_measurement() -> void:
    pawn_id = actor.get_instance_id()
    resets = actor.reset_count
    previous = actor.global_position
    var camera := root.get_camera_3d()
    camera_id = camera.get_instance_id()
    previous_camera = camera.global_position
    previous_space = game.state.space
    people.clear()
    for id in game.population.bodies:
        people[id] = game.population.bodies[id].get_instance_id()
    street_people.clear()
    for id in game.yard.block.street_residents:
        street_people[id] = game.yard.block.street_residents[id].get_instance_id()
    held = game.state.inventory.carried
    ambience.clear()
    for loop in get_nodes_in_group(&"velin_loops"):
        if game.is_ancestor_of(loop):
            ambience.append(loop)
    camera_query.collision_mask = 1
    camera_query.exclude = [actor.get_rid()]
    check(ambience.size()>=7,"Local street and indoor ambience present")
    peer_id = game.yard.companion.get_instance_id()
    previous_peer = game.yard.companion.position
    partner_space = game.state.companion.space
    followed = game.spaces.walk.followed
    mounted.clear()
    for id in game.spaces.walk.rooms:
        mounted[id] = game.spaces.walk.rooms[id].get_instance_id()
    measured = true

func monitor() -> void:
    if not measured: return
    steps += 1
    var camera: Camera3D = actor.chase if view=="third" else actor.eyes
    var console: bool = game.yard.console_focused and not game.spaces.room and actor.position.z < 6
    check(camera == root.get_camera_3d() or console,"Player camera active outside the service-yard terminal")
    var displacement := previous.distance_to(actor.global_position)
    peak = maxf(peak,displacement)
    var motion := previous_camera.distance_to(camera.global_position)
    lens_peak = maxf(lens_peak, motion)
    check(motion < .36,"Camera jumped %.3f m at %s (step %d, yaw %.3f, pitch %.3f, arm %.2f)"%[motion,actor.position,steps,actor.rotation.y,actor.head.rotation.x,actor.chase_arm.get_hit_length()])
    check(game.yard.pawn.get_instance_id()==pawn_id and actor.reset_count==resets, "Same pawn without resets")
    check(displacement < .16 and actor.is_on_floor(), "Continuous support at %s after %s" % [actor.position,previous])
    check(camera.get_instance_id()==camera_id and (actor.movement_enabled or console), "Continuous camera and controls")
    check(game.spaces.street.visible and game.yard.block.visible and game.yard.atmosphere.sunlight.visible, "Street stays live")
    check(camera.environment==null and camera.far==125,"Continuous environment and projection")
    if view=="third":
        check(not solid(actor.head.global_position,camera.global_position),"Blocked chase view at %s on step %d"%[actor.position,steps])
    camera_query.position = camera.global_position
    check(actor.get_world_3d().direct_space_state.intersect_point(camera_query,1).is_empty(),"Camera inside solid at %s on step %d"%[camera.global_position,steps])
    for loop in ambience:
        check(is_instance_valid(loop) and loop.active and loop.is_inside_tree(),"Ambient loop stopped or replaced")
    check(not game.population.halted,game.population.last_error)
    for id in people:
        check(game.population.bodies.has(id) and game.population.bodies[id].get_instance_id()==people[id], "Resident %d replaced"%id)
    check(mounted.size()==5 and game.spaces.walk.links.size()==5, "Complete district mounted")
    for id in mounted:
        var floor = game.spaces.walk.rooms[id]
        check(floor.visible and floor.get_instance_id()==mounted[id],"Floor replaced or unloaded "+id)
    var peer = game.yard.companion
    check(peer.visible and peer_id==peer.get_instance_id() and peer.position.distance_to(previous_peer)<.155,"Neri discontinuity %s to %s"%[previous_peer,peer.position])
    if partner_space != game.state.companion.space:
        followed += 1
        partner_space = game.state.companion.space
    if peer.mode()=="Following" and partner_space != game.state.space: lagged = true
    previous_peer = peer.position
    if game.state.inventory.carried:
        var item = game.yard.inventory.placement.items[int(game.state.inventory.carried.id)]
        if case_id: check(item.get_instance_id()==case_id,"Case identity")
        case_id = item.get_instance_id()
    var aim := Vector2(actor.rotation.y,actor.head.rotation.x)
    if game.state.space != previous_space:
        var street: Dictionary = game.yard.block.street_residents
        for id in street_people:
            check(street.has(id) and street[id].get_instance_id()==street_people[id] and street[id].is_visible_in_tree() and not street[id].paused,"Street resident %d lost or paused"%id)
        spaces.append(game.state.space)
        print("WALK ",view," ",previous_space," -> ",game.state.space," tick=",steps," feet=",actor.position," velocity=",actor.velocity," aim=",aim," step=",displacement," camera=",motion)
        check(actor.velocity.distance_to(last_velocity)<1.4 and last_aim.distance_to(aim)<.02, "Preserved momentum and aim")
        check(held == game.state.inventory.carried,"Held item crosses intact")
        previous_space = game.state.space
    previous_camera = camera.global_position
    previous = actor.global_position
    last_aim = aim
    last_velocity = actor.velocity
    held = game.state.inventory.carried
    if failures > 5:
        measured = false
        quit(1)

func face(x: float, z: float, pitch := -.07) -> void:
    var angle := atan2(actor.position.x-x,actor.position.z-z)
    var count := maxi(2,ceili(absf(angle_difference(actor.rotation.y,angle))/.043))
    count = maxi(count,ceili(absf(actor.head.rotation.x-pitch)/.022))
    for i in count:
        var turn := angle_difference(actor.rotation.y,angle)
        var event := InputEventMouseMotion.new()
        event.relative = -Vector2(turn,pitch-actor.head.rotation.x)/actor.sensitivity/(count-i)
        root.push_input(event,true)
        await physics_frame

func walk(x: float,z: float, fast := false, back := false) -> void:
    var to := Vector2(x,z)
    var start := Vector2(actor.position.x,actor.position.z)
    var direction := (to-start).normalized()
    if start.distance_to(to) < .045: return
    if not back: await face(x,z)
    var action := &"yard_back" if back else &"yard_forward"
    if fast: Input.action_press(&"yard_run")
    Input.action_press(action)
    for i in 900:
        var remaining := (to-Vector2(actor.position.x,actor.position.z)).dot(direction)
        var speed := Vector2(actor.velocity.x,actor.velocity.z).length()
        if remaining <= speed*speed/(2*actor.deceleration): break
        await physics_frame
    Input.action_release(action)
    if fast: Input.action_release(&"yard_run")
    await frames(9)
    check(to.distance_to(Vector2(actor.position.x,actor.position.z)) < .16,"Walk to %s from %s stopped at %s"%[to,start,actor.position])

func solid(a: Vector3, b: Vector3) -> bool:
    var query := PhysicsRayQueryParameters3D.create(a,b,1,[actor.get_rid()])
    return not actor.get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func clinic() -> void:
    for side in [-1,1]:
        var pipe := Vector3(2.02*side,2.4,6.65)
        check(solid(pipe-Vector3.RIGHT*.3,pipe+Vector3.RIGHT*.3),"Yard pipes stop the camera")
    await walk(0,11)
    await walk(-2.75,24.95,true)
    await face(-2.75,29)
    var line := Vector3(-2.75,1.3,25.15)
    var door: Dictionary = game.spaces.walk.door_at(actor.position)
    check(not door.is_empty() and not door.open and solid(line,line+Vector3.BACK*2), "Closed clinic leaf blocks sight")
    await key(KEY_X)
    Input.action_press(&"yard_forward")
    await frames(27)
    Input.action_release(&"yard_forward")
    await frames(8)
    check(actor.position.z < 25.65 and spaces.is_empty(),"Closed door physically blocked")
    await key(KEY_E)
    check(door.moving and solid(line,line+Vector3.BACK*2),"Panel remains solid during opening")
    await frames(28)
    check(door.open and not solid(line,line+Vector3.BACK*2),"Clear ray through open door")
    await walk(-2.75,26.0)
    await key(KEY_E)
    check(door.open and not door.moving, "Occupant prevents closing")
    var count := spaces.size()
    await frames(32)
    check(count==spaces.size(),"Standing still does not retrigger")
    await walk(-2.75,24.93,false,true)
    check(game.state.space=="clinic.street","Backed out")
    await walk(-2.75,27.78,true)
    check(game.state.space=="clinic.intake","Fast clinic entry")
    await walk(0,29.03)
    await face(0,30.3)
    await key(KEY_E)
    check(game.state.district.briefed,"One usable intake")
    await key(KEY_B)
    check(game.state.district.clinic_stock==0, "Empty dispensary cannot supply aid")
    await walk(2.7,27.79)
    var bench = game.yard.furniture[&"clinic.waiting.bench"]
    check(not bench.broken and bench.position.distance_to(Vector3(2.7,bench.position.y,26.7))<.01,"Rotated waiting bench")
    await key(KEY_E)
    check(bench.broken,"Test the clinic slats at their physical location")
    await key(KEY_E)
    check(not bench.broken,"Replace the same slats")
    await walk(-2.75,27.55)
    await walk(-2.75,24.5)
    check(game.state.space=="clinic.street","Clinic exit")
    check(spaces.size() in [2,4] and spaces[-2]=="clinic.intake", "Only completed traversals counted")
    await walk(-1.27,24.3)
    await face(-2.75,26.9)
    await frames(450)
    check(game.population.bodies[3].row.position.space == "clinic.intake", "Clinic worker walks in")

func finish(route: String, expected_refusals := 0) -> void:
    measured = false
    check(not game.population.halted and game.population.rejected==0, "Resident batches accepted")
    check(game.spaces.walk.accepted==spaces.size() and game.spaces.walk.rejected==expected_refusals,"One observation per crossing")
    check(followed==game.spaces.walk.followed,"One observation per companion crossing")
    var dir := OS.get_environment("REVOLUTIONS_SEAMLESS_DIR")
    if not dir.is_empty():
        var path := dir.path_join(route+"-"+view+".db")
        check(game.save_to(path),"Export "+path+" "+game.status.text)
    for body in game.population.bodies.values():
        print("RESIDENT ",body.id," ",body.row.position.space," ",body.position," ",body.status," ",body.error," goal=",body.target)
    print("WALK RESULT ",route," ",view," pawn=",pawn_id," steps=",steps," peak_m=",peak," camera_peak_m=",lens_peak," crossings=",spaces," follower=",followed," lag=",lagged," residents=",game.population.crossings," batches=",game.population.accepted," failures=",failures)
    game.queue_free()
    await process_frame
    quit(1 if failures else 0)

func _run() -> void:
    await start()
    await clinic()
    await finish("clinic")

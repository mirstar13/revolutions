extends SceneTree
## Drives the playable pawn and its camera rays through a complete rescue.
var scene: Node3D
var capture := OS.get_environment("SALT_CAPTURE")
var fixed_view := OS.get_environment("SALT_VIEW")
var failed := false
var sample: Array[float] = []

func _initialize() -> void:
    run.call_deferred()

func frames(count:int) -> void:
    for i in count:
        await physics_frame

func shot(name:String) -> void:
    if capture.is_empty(): return
    await RenderingServer.frame_post_draw
    check(root.get_texture().get_image().save_png(capture+"/"+name+".png")==OK,"write "+name)

func check(ok:bool,what:String) -> void:
    if not ok:
        failed = true
        push_error(what)

func check_grip() -> void:
    var rig: Skeleton3D = scene.pawn.body_mesh.skeleton
    for side in [-1,1]:
        var idx := rig.find_bone("Forearm.L" if side < 0 else "Forearm.R")
        var palm := Vector3(side*0.269,0.890,-0.009)
        var pose := rig.get_bone_global_pose(idx)*rig.get_bone_global_rest(idx).affine_inverse()
        var at: Vector3 = scene.held.to_local(rig.to_global(pose*palm))
        var socket := Vector3(-0.027,0.005,-0.074) if side < 0 else Vector3(0.029,-0.021,0.052)
        check(at.distance_to(socket)<0.025,"palm reaches the carbine grip")

func aim(point:Vector3) -> void:
    var pawn:CharacterBody3D = scene.pawn
    for i in 5:
        var camera := root.get_camera_3d()
        var dir := (point-camera.global_position).normalized()
        var desired := atan2(-dir.x,-dir.z)
        pawn.rotation.y = desired
        pawn.head.rotation.x += asin(dir.y)-asin(-camera.global_basis.z.y)
        await frames(1)

func press_key(key:Key) -> void:
    var e := InputEventKey.new()
    e.keycode = key
    e.pressed = true
    root.push_input(e,true)
    e.pressed = false
    root.push_input(e,true)

func click() -> void:
    var e := InputEventMouseButton.new()
    e.button_index = MOUSE_BUTTON_LEFT
    e.pressed = true
    root.push_input(e,true)
    e.pressed = false
    root.push_input(e,true)

# Review-only orbit on the actual collision-tested chase arm.
func review_angle(angle:float) -> void:
    var arm:SpringArm3D = scene.pawn.chase_arm
    var start := arm.rotation.y
    var pitch:float = scene.pawn.head.rotation.x
    for i in 32:
        var t := smoothstep(0,31,i)
        scene.pawn.head.rotation.x = lerpf(pitch,0.0,t)
        arm.rotation.y = lerpf(start,angle,t)
        await frames(1)

func run() -> void:
    scene = load("res://salt_house/last_shift.tscn").instantiate()
    root.add_child(scene)
    await frames(16)
    scene.pawn.contacts.modification_processed.connect(check_grip,CONNECT_ONE_SHOT)
    check(scene.phase=="Begin","shift did not begin")
    check(scene.pawn.body_mesh.skeleton.find_bone("Wrist.L") >= 0,"Ren uses the extended rig")
    check(scene.pawn.body_mesh.animator.has_animation("SitDown"),"seated transition imported")
    check(not scene.menu.visible and not scene.diagnostics.visible,"visible developer overlay")
    await shot("01-loading-slip")
    if not capture.is_empty():
        scene.pawn.head.rotation.x = -1.29
        await frames(6)
        await shot("01-body")
        scene.pawn.head.rotation.x = 0
    if not capture.is_empty():
        var previous_pos:Vector3 = scene.pawn.position
        scene.pawn.reset_at(Vector3(-5.3,0.02,11.3))
        await aim(Vector3(0,2.4,1.8))
        await shot("00-tidal-works")
        scene.pawn.reset_at(previous_pos)
    if OS.get_environment("SALT_BENCH") == "1":
        var face: MeshInstance3D = scene.pawn.body_mesh.regular_head
        var paint := face.mesh.surface_get_material(0) as StandardMaterial3D
        var atlas := paint.albedo_texture.get_image()
        print("Ren atlas bytes ",atlas.get_data_size()," mipmaps ",atlas.has_mipmaps())
        for i in 30: await RenderingServer.frame_post_draw
        var previous := Time.get_ticks_usec()
        for i in 90:
            await RenderingServer.frame_post_draw
            var now := Time.get_ticks_usec()
            sample.append((now-previous)/1000.0)
            previous = now
        sample.sort()
        print("90 draws median/P95 ms ",sample[45]," / ",sample[85]," calls ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
    if OS.get_environment("SALT_BENCH_ONLY") == "1":
        quit(0)
        return
    if fixed_view != "first": press_key(KEY_V)
    if scene.pawn.third_person:
        var arm: SpringArm3D = scene.pawn.chase_arm
        var distance := arm.spring_length
        var height := arm.position.y
        press_key(KEY_BRACKETRIGHT)
        press_key(KEY_PAGEUP)
        check(arm.spring_length > distance and arm.position.y > height,"shoulder framing controls")
        press_key(KEY_BRACKETLEFT)
        press_key(KEY_PAGEDOWN)
    Input.action_press("yard_forward")
    await frames(82)
    Input.action_release("yard_forward")
    await frames(6)
    await shot("02-third-person")
    await aim(scene.guard.position+Vector3.UP*0.98)
    click()
    check(scene.stagger==1,"third-person aimed hit")
    await frames(22)
    if fixed_view.is_empty(): press_key(KEY_V)
    await aim(scene.guard.position+Vector3.UP*0.96)
    click()
    check(scene.phase=="Repelled","first-person aimed hit")
    await frames(4)
    await shot("03-pump-floor")
    scene.pawn.rotation.y = 0
    scene.pawn.head.rotation.x = 0
    Input.action_press("yard_forward")
    await frames(72)
    Input.action_release("yard_forward")
    await frames(8)
    await aim(scene.rail.position)
    click()
    check(scene.rail.broken,"barrier remains closed")
    await frames(2)
    await shot("04-seal-burst")
    scene.pawn.rotation.y = 0
    scene.pawn.head.rotation.x = 0
    Input.action_press("yard_forward")
    await frames(18)
    Input.action_release("yard_forward")
    await frames(7)
    await aim(scene.worker.position+Vector3.UP*1.53)
    await shot("05-shift-worker")
    press_key(KEY_E)
    check(scene.phase=="Escaped","worker did not escape at exit")
    if fixed_view.is_empty(): press_key(KEY_V)
    for i in 76:
        await aim(scene.worker.position+Vector3.UP)
        await frames(1)
    await aim(scene.worker.position+Vector3.UP)
    await shot("06-aftermath")
    if not capture.is_empty():
        await review_angle(1.15)
        Input.action_press("yard_crouch")
        await frames(30)
        await shot("07-crouch")
        Input.action_press("yard_back")
        await frames(24)
        Input.action_release("yard_back")
        Input.action_release("yard_crouch")
        await review_angle(0.0)
    check(not scene.walking_out and scene.worker.position.z > 3.8,"worker did not reach the slip")
    # Stage a repeatable camera at the surviving tool case after the rescue.
    var case_body: RigidBody3D = scene.debris_cases[0]
    var case_at := case_body.global_position
    scene.pawn.reset_at(Vector3(case_at.x,0.02,case_at.z+1.35))
    scene.camera_mode(false)
    await frames(6)
    await aim(case_body.global_position)
    press_key(KEY_F)
    check(scene.handling.held == case_body,"Ren can lift the tool case")
    scene.pawn.head.rotation.x = -0.32
    await frames(24)
    if not capture.is_empty():
        await frames(28)
        await shot("08-pickup")
    scene.camera_mode(true)
    check(scene.handling.held == case_body and not scene.held.visible,"view switch preserves the carried case")
    if not capture.is_empty():
        await review_angle(1.43)
        check(case_body.global_position.distance_to(scene.pawn.global_position+Vector3.UP*1.16)<0.85,"case rests within reach")
    await shot("08-carry")
    Input.action_press("yard_back")
    await frames(22)
    Input.action_release("yard_back")
    press_key(KEY_F)
    check(scene.handling.held == null and scene.held.visible,"setting down restores issued equipment")
    if not capture.is_empty():
        await review_angle(0.0)
        scene.pawn.head.rotation.x = -0.1
    scene.pawn.begin_fall(Vector3.LEFT)
    var saw_recovery := false
    for i in 200:
        await frames(1)
        if scene.pawn.body_mesh.recovering: saw_recovery = true
    check(saw_recovery and scene.pawn.fall_time == 0,"articulated player recovery")
    if not capture.is_empty():
        scene.pawn.reset_at(Vector3(0,0.02,6.8))
        scene.camera_mode(true)
        await frames(25)
        Input.action_press("yard_left")
        await frames(18)
        Input.action_release("yard_left")
        Input.action_press("yard_run")
        Input.action_press("yard_forward")
        await frames(52)
        Input.action_release("yard_forward")
        Input.action_release("yard_run")
        await frames(24)
    var save_path := OS.get_environment("SALT_TEST_SAVE")
    var temporary := save_path.is_empty()
    if temporary: save_path = OS.get_temp_dir()+"/salt-smoke-"+str(OS.get_process_id())+".sqlite"
    var stored:Dictionary = JSON.parse_string(scene.bridge.save_shift(save_path))
    check(stored.ok,"SQLite save")
    var fresh:Object = ClassDB.instantiate(&"FoundryBridge")
    fresh.start_salt_house()
    var restored:Dictionary = JSON.parse_string(fresh.load_shift(save_path))
    check(restored.ok and restored.value.digest==stored.value.digest and restored.value.furniture[0].broken,"SQLite restore")
    var replay:Dictionary = JSON.parse_string(fresh.verify_replay())
    check(replay.ok and replay.value.encounters[0].phase=="Escaped","native replay")
    if DisplayServer.get_name() == "headless":
        var blocked: Object = ClassDB.instantiate(&"FoundryBridge")
        blocked.reset_session()
        check(not JSON.parse_string(blocked.load_shift(save_path)).ok,"Foundry opened a shift save")
        var original := scene
        scene = load("res://salt_house/last_shift.tscn").instantiate()
        root.remove_child(original)
        original.queue_free()
        root.add_child(scene)
        await frames(4)
        scene.pawn.reset_at(Vector3(0,0.02,0))
        await frames(320)
        check(scene.phase=="Overrun" and not scene.pawn.movement_enabled,"marshal failed to hold the intake")
        check(scene.receive(scene.bridge.load_shift(save_path)),"restore through active scene")
        scene.project_state()
        check(scene.phase=="Escaped" and scene.rail.broken and scene.pawn.movement_enabled,"restored visual aftermath")
    if temporary: DirAccess.remove_absolute(save_path)
    if not Engine.get_write_movie_path().is_empty():
        # Let the movie audio mixer retire playback references before shutdown.
        for voice in scene.find_children("*","AudioStreamPlayer3D",true,false):
            voice.stop()
            voice.stream = null
        await frames(8)
    print("Salt House finished; phase ",scene.phase," digest ",scene.state.digest)
    quit(1 if failed else 0)

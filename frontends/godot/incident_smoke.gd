extends "res://workshop_smoke.gd"
## Walk with the ordinary pawn. All aim changes pass through mouse look.
var game
var pawn
var session
var launch := preload("res://main.tscn")

func look(yaw: float, pitch: float) -> void:
    var e := InputEventMouseMotion.new()
    e.relative = Vector2(wrapf(pawn.rotation.y-yaw,-PI,PI),pawn.head.rotation.x-pitch)/pawn.sensitivity
    root.push_input(e,true)

func face_forward() -> void:
    look(0,0)
    await frames(3)

func aim(point: Vector3) -> void:
    for i in 5:
        var camera := root.get_camera_3d()
        var dir := (point-camera.global_position).normalized()
        look(atan2(-dir.x,-dir.z),pawn.head.rotation.x + asin(dir.y)-asin(-camera.global_basis.z.y))
        await frames(1)

func click() -> void:
    var e := InputEventMouseButton.new()
    e.button_index = MOUSE_BUTTON_LEFT
    e.pressed = true
    root.push_input(e,true)
    e.pressed = false
    root.push_input(e,true)
    await frames(2)

func walk(axis: int, target: float) -> void:
    await face_forward()
    await move_axis(pawn,axis,target)
    await frames(4)

func approach() -> void:
    await walk(2,10.1)
    await walk(0,5.25)
    await walk(2,18.2)
    check(game.yard.prompt.text.contains("notice"),"Waterfront notice within reach")
    await key(KEY_E)
    check(game.state.shift.phase=="Discover" and game.terminal.text.contains("Mara Tern"),"Read the public report")
    await walk(2,47.5)
    await walk(0,33)
    await walk(2,42.5)
    check(game.yard.prompt.text.contains("SALT HOUSE"),"Loading slip at East Quay")
    await key(KEY_X)
    check(game.state.space=="salt.house" and game.spaces.shift!=null,"Slip mounted")

func rescue() -> void:
    var shift = game.spaces.shift
    check(game.state.actor==1 and game.yard.pawn==pawn and session==game.bridge,"One Mira and session")
    check(not shift.equipped,"No issue on entry")
    await key(KEY_E)
    check(shift.phase=="Begin" and shift.equipped and game.state.inventory.issued[0].id==211,"Authorized issue")
    await key(KEY_V)
    check(pawn.third_person,"Chase camera")
    await walk(2,1.4)
    await aim(shift.guard.global_position+Vector3.UP)
    await click()
    check(shift.stagger==1,"Interrupt patrol through chase camera")
    await frames(24)
    await key(KEY_V)
    check(not pawn.third_person,"First-person camera")
    await aim(shift.guard.global_position+Vector3.UP)
    await click()
    check(shift.phase=="Repelled","Repel patrol")
    await walk(2,-3.0)
    await aim(shift.rail.global_position)
    await click()
    check(shift.rail.broken,"Open the intake")
    await walk(2,-4.42)
    await aim(shift.worker.global_position+Vector3.UP*1.35)
    await key(KEY_E)
    check(shift.phase=="Escaped","Call the witness through")
    await frames(435)
    check(not shift.walking_out and shift.worker.position.z>3.8,"Mara reached safety")
    check(game.population.accepted>0 and game.population.rejected==0,"Resident clock continues")

func return_to_work() -> void:
    await walk(0,1.15)
    await walk(2,7.5)
    await walk(0,0)
    await key(KEY_X)
    check(game.state.space=="clinic.street" and not game.spaces.shift,"Unload after leaving")
    check(game.state.shift.phase=="Escaped" and game.bridge==session,"Outcome survived departure")
    await walk(2,47.5)
    await walk(0,5.25)
    await walk(2,10.1)
    await walk(0,6.6)
    await key(KEY_E)
    check(game.state.workshop.status=="PackBatch","Return to ordinary paid work")

func _run() -> void:
    game = launch.instantiate()
    root.add_child(game)
    await frames(10)
    pawn = game.yard.pawn
    session = game.bridge
    await approach()
    if not failures: await rescue()
    if not failures: await return_to_work()
    if failures: print("Stopped in ",game.state.space," at ",pawn.position," phase ",game.state.shift.phase)
    game.queue_free()
    await process_frame
    if not failures: print("Velin incident passed")
    quit(1 if failures else 0)

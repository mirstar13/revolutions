extends "res://seamless_smoke.gd"
## Follow the quay markings from the yard. Keep the same cast even when
## withdrawing through the open slip. No encounter setup commands.

var shift
var guard_id: int
var worker_id: int
var waited_at: Vector3
var order := ""

func approach(escorted: bool) -> void:
    shift = game.spaces.shift
    guard_id = shift.guard.get_instance_id()
    worker_id = shift.worker.get_instance_id()
    check(not game.state.shift.has("local") and not game.state.shift.has("report"), "The street does not disclose the incident")
    await walk(0,17.1,true)
    await walk(5.25,18.18)
    if escorted:
        await walk(-5.9,21.14,true)
        await key(KEY_E)
        check(game.yard.companion.mode()=="Following","Invite Neri at her post")
        await walk(5.38,21.05)
    elif order=="rescue":
        await key(KEY_E)
        check(game.state.shift.phase=="Discover" and game.terminal.text.contains("Mara Tern"),"Read public notice")
    await walk(5.38,35.87,true)
    await walk(4.85,47.51,true)
    await walk(17.65,47.51,true)
    await walk(33,47.51,true)
    await walk(33,42.45)
    var door: Dictionary = game.spaces.walk.door_at(actor.position)
    check(not door.is_empty() and not door.open and solid(Vector3(33,1.3,42), Vector3(33,1.3,39)), "Slip doors closed")
    if escorted:
        await frames(70)
        await key(KEY_E)
        check(not door.open and game.yard.notice_text.contains("Neri"),"Escort denial is visible")
        Input.action_press(&"yard_forward")
        await frames(32)
        Input.action_release(&"yard_forward")
        await frames(10)
        check(actor.position.z>41.39 and spaces.is_empty() and game.yard.companion.mode()=="Following","No forced separation")
        await key(KEY_C)
        check(game.yard.companion.mode()=="Waiting","Ask Neri to wait deliberately")
        waited_at=game.yard.companion.position
    await key(KEY_E)
    await frames(32)
    check(door.open and not solid(Vector3(33,1.3,42),Vector3(33,1.3,39)), "Slip ray clears")
    await walk(33,39.58)
    check(game.state.space=="salt.house" and game.state.shift.has("local"),"Enter the loading slip")
    check(game.state.shift.phase in [null,"Discover"] and not shift.equipped and game.state.inventory.get("issued",[]).is_empty(),"No issue on entry")
    var sign := Vector3(33,3.68,36.9)
    check(solid(sign+Vector3.FORWARD,sign+Vector3.BACK),"Solid Issue 41 board")
    check(not solid(sign+Vector3.FORWARD-Vector3.UP*.8,sign+Vector3.BACK-Vector3.UP*.8),"Clear chase sightline under Issue 41")
    await walk(33,35.6)

func aim(point: Vector3) -> void:
    for i in 12:
        var camera := root.get_camera_3d()
        var dir := (point-camera.global_position).normalized()
        var yaw := angle_difference(actor.rotation.y,atan2(-dir.x,-dir.z))
        var pitch := asin(dir.y)-asin(-camera.global_basis.z.y)
        var turn := InputEventMouseMotion.new()
        turn.relative = -Vector2(yaw,pitch).limit_length(.042)/actor.sensitivity
        root.push_input(turn,true)
        await physics_frame

func click() -> void:
    var e := InputEventMouseButton.new()
    e.button_index = MOUSE_BUTTON_LEFT
    e.pressed = true
    root.push_input(e,true)
    e.pressed = false
    root.push_input(e,true)
    await frames(2)

func rescue() -> void:
    await walk(33,29.52)
    await aim(shift.guard.global_position+Vector3.UP)
    await click()
    check(shift.stagger==1,"Interrupt Orra")
    await frames(23)
    await aim(shift.guard.global_position+Vector3.UP)
    await click()
    check(shift.phase=="Repelled","Repel patrol")
    await walk(33,25.08)
    await aim(shift.rail.global_position)
    await click()
    check(shift.rail.broken,"Physical seal impact")
    await walk(33,23.71)
    await key(KEY_E)
    check(shift.phase=="Escaped","Call the witness through")
    await frames(448)
    check(not shift.walking_out and shift.worker.position.z>3.8,"Mara reached safety")
    check(shift.guard.position.distance_to(shift.retreat)<.1,"Orra withdrew")
    await walk(33,35.6)

func withdraw() -> void:
    var time: float = shift.patrol_clock
    await key(KEY_G)
    check(shift.stowed and not shift.equipped and shift.phase=="Begin","Explicit stand-down leaves shift open")
    await walk(33,42.53,true)
    check(game.state.space=="clinic.street" and shift.phase=="Begin" and not game.state.shift.has("local"),"No result on walking away")
    await frames(38)
    check(shift.patrol_clock>time+1 and shift.guard.get_instance_id()==guard_id, "Patrol continued outside")
    check(game.yard.companion.position==waited_at and game.yard.companion.mounted,"Same Neri waiting on the quay")
    await walk(33,35.6)
    check(game.state.inventory.issued.size()==1 and shift.stowed, "Same issue on return")
    await key(KEY_G)
    check(shift.equipped and shift.phase=="Begin","Resume deliberately")
    await walk(33,29.5)
    for i in 210:
        if shift.warning: break
        await physics_frame
    check(shift.warning and shift.warning_mark.visible,"Marshal telegraphs the danger")
    await frames(315)
    check(shift.phase=="Overrun" and game.local_condition.strain==32 and not shift.equipped,"Overrun applies condition")
    check(actor.fall_time==0 and actor.movement_enabled,"Recover mobility")
    await walk(33,35.6)

func hall() -> void:
    # Finish the continuous route at the physical notice board. A journal
    # time skip and reading at the terminal are deliberate pauses.
    await walk(33,47.51)
    await walk(17.65,47.51,true)
    await walk(4.85,47.51,true)
    await walk(0,47.96)
    await face(0,50.0,.12)
    check(not game.state.civic.has("notice"),"No decision on returning from rescue")
    measured = false
    for day in [1,2,3]:
        await key(KEY_TAB)
        check(game.journal.visible and game.time_controls.get_child(0).has_focus(),"Journal day control")
        game.time_controls.get_child(0).pressed.emit()
        await key(KEY_TAB)
        await frames(8)
        check(game.state.tick==day,"District day advanced")
        if day==1: check(not game.state.civic.has("notice"),"Private receipt")
        if day==2:
            check(game.yard.prompt.text.contains("Read Salt House"),"Notice at Civic Hall")
            await key(KEY_F)
            check(game.yard.console_focused and game.yard.block.plaza.screen.text.contains("Decision pending"),"Read pending case")
            await key(KEY_DOWN)
            await key(KEY_ENTER)
            check(not game.yard.console_focused and game.terminal.text.contains("private testimony"),"Filed once")
    var publication: Dictionary = game.state.civic.get("notice",{}).get("publication",{})
    check(publication.get("change_bp")==-12 and publication.get("current_bp")==1588,"Published civic result")
    await key(KEY_F)
    check(game.yard.console_focused and game.yard.block.plaza.screen.text.contains("Exit confirmed"),"Read published finding")
    await key(KEY_ESCAPE)
    check(root.get_camera_3d().get_instance_id()==camera_id and actor.movement_enabled,"Same camera after reading")
    print("CIVIC ",view," publication=",publication)

func _run() -> void:
    await start()
    var args := OS.get_cmdline_user_args()
    order = "rescue" if args.has("--rescue") else "withdraw" if args.has("--withdraw") else "quiet"
    await approach(order=="withdraw")
    if failures:
        await finish(order)
        return
    if order != "quiet":
        await key(KEY_E)
        check(shift.phase=="Begin" and shift.equipped and game.state.inventory.issued.size()==1,"Accept at issue desk")
        if order=="rescue": await rescue()
        else: await withdraw()
    await walk(33,42.58)
    check(game.state.space=="clinic.street","Walk back out")
    check(game.spaces.shift==shift and shift.guard.get_instance_id()==guard_id and shift.worker.get_instance_id()==worker_id, "Same Orra and Mara")
    if order=="withdraw":
        check(spaces==["salt.house","clinic.street","salt.house","clinic.street"],"Withdrew and returned")
        check(shift.phase=="Overrun" and game.yard.companion.position==waited_at, "Curfew and order persist")
        await key(KEY_C)
        check(game.yard.companion.mode()=="Following","Rejoin by order")
        var door: Dictionary = game.spaces.walk.door_at(actor.position)
        check(door.open and door.locked and game.spaces.walk.slip_bar.visible,"Escort rail guards an already open slip")
        await face(33,39.12)
        Input.action_press(&"yard_forward")
        await frames(41)
        Input.action_release(&"yard_forward")
        await frames(9)
        check(actor.position.z>41.39 and spaces.size()==4 and game.state.space=="clinic.street","No escort bypass through an open leaf")
    else:
        check(spaces==["salt.house","clinic.street"],"Round trip")
        if order=="quiet":
            check(shift.phase==null and not shift.equipped and not shift.rail.broken,"Quiet exit")
        else:
            check(shift.phase=="Escaped" and shift.rail.broken,"Rescue preserved")
            await hall()
    await finish(order)

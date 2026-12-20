extends "res://slip_smoke.gd"
## Sample the input event itself. Yard consumes pending_action on the next tick.
func test_click(situation: String, inside: bool) -> void:
    var phase = shift.phase
    var item = shift.handling.held
    var issued: Array = game.state.inventory.issued.duplicate(true)
    var integrity: int = game.state.yard.integrity
    var patrol: float = shift.patrol_clock
    var fire: bool = inside and situation=="drawn"
    check(game.spaces.on_shift()==inside and shift.recovery==0,"Location and rested issue")
    var event := InputEventMouseButton.new()
    event.button_index = MOUSE_BUTTON_LEFT
    event.pressed = true
    root.push_input(event,true)
    var pending: String = game.yard.pending_action
    event.pressed = false
    root.push_input(event,true)
    await frames(4)
    print("BOUNDARY ",view," ",situation," at=",game.state.space," pending=",pending," recovery=",shift.recovery," prompt=",game.yard.prompt.text)
    check(pending=="" and not game.yard.prompt.text.contains("automaton") and not game.yard.note.text.contains("Pulse"),"No unrelated pulse")
    if not fire:
        var reason := "Tool case" if item else "stowed" if shift.stowed else "outside Salt House"
        check(game.yard.prompt.visible and game.yard.prompt.text.contains(reason),"Explain the unavailable action")
    check((shift.recovery>0)==fire,"Kestrel permission, "+situation)
    check(shift.handling.held==item and shift.stowed==(situation=="stowed") and shift.equipped==(situation!="stowed"),"Same grip")
    check(game.state.inventory.issued==issued and issued.size()==1,"One continuing issue")
    check(shift.phase==phase and shift.guard.get_instance_id()==guard_id and shift.worker.get_instance_id()==worker_id,"Same encounter")
    check(game.state.yard.integrity==integrity,"Automaton unchanged")
    if phase=="Begin": check(shift.patrol_clock>patrol,"Patrol continues")
    await frames(21)

func _run() -> void:
    await start()
    check(game.yard.on_service_floor(),"Start in the Yard")
    await click()
    check(game.yard.notice_text.contains("Pulse missed"),"Actual Yard still handles pulses")
    await approach(false)
    await key(KEY_E)
    check(shift.phase=="Begin" and shift.equipped,"Accept the issue at the desk")
    for mode in ["drawn","stowed"]:
        if mode=="stowed":
            await walk(33,35.6)
            await key(KEY_G)
        await walk(33,40.46)
        await test_click(mode,true)
        await walk(33,42.31)
        await test_click(mode,false)
        await walk(33,40.46)
        await face(33,42.6)
        await test_click(mode,true)
    await walk(33,42.62)
    check(spaces==["salt.house","clinic.street","salt.house","clinic.street","salt.house","clinic.street"],"Cross once per change of side")
    await finish("boundary")

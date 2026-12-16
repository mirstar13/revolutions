extends "res://workshop_smoke.gd"
## Walk with the ordinary pawn. All aim changes pass through mouse look.
var game
var pawn
var session
var launch := preload("res://main.tscn")
var out := OS.get_environment("VELIN_INCIDENT_DIR")
var saves := {}
var neri
var waited_at: Vector3

func checkpoint(stage: String) -> void:
    var folder := out if out else ProjectSettings.globalize_path("user://")
    var filename := "incident-" + stage + ".db"
    if not out: filename = str(OS.get_process_id())+"-"+filename
    var path := folder.path_join(filename)
    var result: Dictionary = JSON.parse_string(session.save_campaign(path))
    check(result.ok,"Native save "+stage)
    if result.ok: saves[stage] = {"path":path,"state":result.value}

func restore(stage: String) -> void:
    var save: Dictionary = saves[stage]
    check(game._receive(session.load_campaign(save.path),false,true),"Native reload "+stage)
    game.activity_sampler.reset()
    check(game.state == save.state and game.bridge == session and game.yard.pawn == pawn,
        "Exact actor projection, session and pawn after "+stage)
    await frames(4)

func finish() -> void:
    if failures: print("Stopped in ",game.state.space," at ",pawn.position," phase ",game.state.shift.phase)
    game.queue_free()
    await process_frame
    if not out:
        for save in saves.values(): DirAccess.remove_absolute(save.path)
    if not failures: print("Velin incident passed ",saves.keys())
    quit(1 if failures else 0)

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

# The optional rendered review samples these same inputs and transitions.
func observe(_stage: String) -> void:
    pass

func approach(with_companion := false) -> void:
    await walk(2,10.1)
    await walk(0,5.25)
    await walk(2,18.2)
    check(game.yard.prompt.text.contains("notice"),"Waterfront notice within reach")
    await key(KEY_E)
    check(game.state.shift.phase=="Discover" and game.terminal.text.contains("Mara Tern"),"Read the public report")
    if with_companion:
        await walk(2,20.9)
        await walk(0,-5.9)
        await key(KEY_E)
        neri = game.yard.companion
        check(neri.mode()=="Following","Invite Neri at her post")
        await walk(0,5.25)
    else:
        checkpoint("notice")
        await observe("notice")
    await walk(2,47.5)
    await walk(0,33)
    await observe("approach")
    await walk(2,42.5)
    check(game.yard.prompt.text.contains("SALT HOUSE"),"Loading slip at East Quay")
    if with_companion:
        await frames(55)
        await key(KEY_X)
        check(game.state.space=="clinic.street" and neri.mode()=="Following","No forced separation")
        await key(KEY_C)
        check(neri.mode()=="Waiting","Neri waits on explicit order")
        waited_at = neri.position
    await key(KEY_X)
    check(game.state.space=="salt.house" and game.spaces.shift!=null,"Slip mounted")
    await observe("slip")

func rescue() -> void:
    var shift = game.spaces.shift
    check(game.state.actor==1 and game.yard.pawn==pawn and session==game.bridge,"One Mira and session")
    check(not shift.equipped,"No issue on entry")
    check(game.population.counts(game)==Vector3i(2,0,99),"Both assigned people are physical at the slip")
    await key(KEY_E)
    check(shift.phase=="Begin" and shift.equipped and game.state.inventory.issued[0].id==211,"Authorized issue")
    check(shift.guard.get_child(0).inductor_equipped,"Marshal reacts to issue")
    checkpoint("issued")
    await key(KEY_V)
    check(pawn.third_person,"Chase camera")
    await walk(2,1.4)
    await observe("patrol")
    await aim(shift.guard.global_position+Vector3.UP)
    await click()
    check(shift.stagger==1,"Interrupt patrol through chase camera")
    await frames(24)
    await key(KEY_V)
    check(not pawn.third_person,"First-person camera")
    await observe("first")
    await aim(shift.guard.global_position+Vector3.UP)
    await click()
    check(shift.phase=="Repelled","Repel patrol")
    await walk(2,-3.0)
    await aim(shift.debris_cases[0].global_position)
    await key(KEY_F)
    check(shift.handling.held!=null and not shift.held.visible,"Handle a loose case at the intake")
    await click()
    check(not shift.rail.broken,"Cannot fire while carrying a case")
    await key(KEY_F)
    check(shift.handling.held==null and pawn.carried_load_kg==0 and shift.held.visible,"Set down the case")
    await aim(shift.rail.global_position)
    await click()
    check(shift.rail.broken,"Open the intake")
    checkpoint("seal")
    await observe("seal")
    await walk(2,-4.42)
    await aim(shift.worker.global_position+Vector3.UP*1.35)
    var call_at: Vector3 = pawn.position
    await key(KEY_E)
    check(shift.phase=="Escaped","Call the witness through")
    check(not pawn.contacts.asymmetric_grip and pawn.contacts.grip==null,"Return to ordinary carrying pose")
    await observe("escape")
    await frames(435)
    check(not shift.walking_out and shift.worker.position.z>3.8,"Mara reached safety")
    check(shift.guard.position.distance_to(shift.retreat)<.1,"Orra withdrew from the passage")
    check(pawn.position.distance_to(call_at)<.25,"Mara passed without pushing the caller")
    checkpoint("escape")
    check(game.population.accepted>0 and game.population.rejected==0,"Resident clock continues")

func return_to_work() -> void:
    await walk(0,1.15)
    await walk(2,7.5)
    await walk(0,0)
    var floor_ref: WeakRef = weakref(game.spaces.shift)
    var gear_ref: WeakRef = weakref(game.spaces.shift.held)
    await key(KEY_X)
    check(game.state.space=="clinic.street" and not game.spaces.shift,"Unload after leaving")
    check(not floor_ref.get_ref() and not gear_ref.get_ref() and not pawn.eyes.environment,
        "Release the room, attached gear and camera override")
    check(game.state.shift.phase=="Escaped" and game.bridge==session,"Outcome survived departure")
    await observe("return")
    await walk(2,47.5)
    await walk(0,5.25)
    await walk(2,10.1)
    await walk(0,6.6)
    await key(KEY_E)
    check(game.state.workshop.status=="PackBatch","Return to ordinary paid work")

func complete_batch(balance: int) -> void:
    await walk(0,8.9)
    await walk(2,17.45)
    await key(KEY_E)
    await walk(2,10.1)
    await walk(0,6.6)
    await key(KEY_E)
    check(game.state.workshop.status=="ClosedToday" and game.state.own_balance==balance+6,"One paid batch")
    await observe("work")

func _run() -> void:
    game = launch.instantiate()
    root.add_child(game)
    await frames(10)
    pawn = game.yard.pawn
    session = game.bridge
    checkpoint("opening")
    await approach()
    if not failures: await rescue()
    if not failures: await return_to_work()
    if not failures:
        var balance: int = game.state.own_balance
        await complete_batch(balance)
        checkpoint("work")
        for stage in ["opening","notice","issued","seal","escape","work"]:
            await restore(stage)
            match stage:
                "opening": check(not game.state.shift.has("report"),"No future knowledge")
                "notice": check(game.state.shift.phase=="Discover" and not game.spaces.shift,"Known from district")
                "issued":
                    check(game.spaces.shift.equipped and not game.spaces.shift.rail.broken,"Issue retained")
                    var cast: Dictionary = game.state.appearances
                    game.queue_free()
                    await process_frame
                    game = launch.instantiate()
                    root.add_child(game)
                    await frames(4)
                    pawn = game.yard.pawn
                    check(game.bridge==session and game.spaces.shift.equipped and game.state.appearances==cast,"Full remount preserves session and cast")
                    await replace_with_v5()
                "seal": check(game.spaces.shift.phase=="Repelled" and game.spaces.shift.rail.broken,"Open rail on reload")
                "escape":
                    var restored = game.spaces.shift
                    check(restored.worker.position == restored.safe and restored.rail.broken and not restored.equipped,"Mara safe on restore")
                    await key(KEY_X)
                    await key(KEY_X)
                    check(game.spaces.shift.worker.position==restored_position() and game.spaces.shift.rail.broken,"Safe on reentry")
                    await key(KEY_E)
                    check(game.state.shift.phase=="Escaped","No restart")
                "work": check(game.state.own_balance==balance+6 and game.state.workshop.status=="ClosedToday","No double pay")
    await finish()

# Use an actual v5 CLI save when checking both native editions in CI.
func replace_with_v5() -> void:
    var start := OS.get_environment("VELIN_V5_START_SAVE")
    if start.is_empty(): return
    var path := OS.get_environment("VELIN_V5_MILLENNIUM_SAVE")
    check(game._receive(session.load_campaign(start),false,true),"Restore previous edition during issue")
    await frames(4)
    check(game.state.campaign.version==5 and game.state.people.size()==100,"Exact inhabitants edition")
    check(not game.state.has("shift") and not game.spaces.shift and not game.spaces.approach,
        "No active shift or quay notice in V5")
    check(game.yard.pawn==pawn and not pawn.body_mesh.inductor_equipped and pawn.contacts.grip==null,
        "Clear equipment presentation on changing editions")
    check(JSON.parse_string(session.advance_days(1000)).ok,"Advance original inhabitants rules")
    check(not path.is_empty() and JSON.parse_string(session.save_campaign(path)).ok,"Export native V5 millennium")

func restored_position() -> Vector3:
    var safe: Dictionary = game.state.shift.local.definition.shift.safe
    return Vector3(safe.x*.01,0,safe.z*.01)

extends "res://flights_smoke.gd"
## Pause in the real journal. Only Load may restore a pose. Every trip
## on either side of Save or Load uses the same monitored walk as the tour.


func remember(label: String, x: float, z: float, back := false) -> void:
    var dir := OS.get_environment("REVOLUTIONS_SEAMLESS_DIR")
    if dir.is_empty():
        dir = ProjectSettings.globalize_path("user://walk-%d"%OS.get_process_id())
        DirAccess.make_dir_recursive_absolute(dir)
    var path := dir.path_join("save-"+label+"-"+view+".db")
    measured = false
    await key(KEY_TAB)
    check(game.journal.visible,"Save in journal")
    var expected: Dictionary = JSON.parse_string(game.Continuation.capture(game))
    var carried = game.state.inventory.carried
    var order = game.state.companion.order
    check(game.save_to(path),"Save "+label+" "+game.status.text)
    if failures: quit(1); return
    # Invalid local data cannot replace a known-good transaction.
    var wrong: Dictionary = expected.duplicate(true)
    wrong.player.space = "salt.house"
    check(not JSON.parse_string(game.bridge.save_walk(path,JSON.stringify(wrong))).ok,"Reject another logical side")
    wrong = expected.duplicate(true)
    wrong.player.feet[1] += 3.2
    check(not JSON.parse_string(game.bridge.save_walk(path,JSON.stringify(wrong))).ok,"Reject another physical floor")
    wrong = expected.duplicate(true)
    wrong.doors.erase("clinic.intake")
    check(not JSON.parse_string(game.bridge.save_walk(path,JSON.stringify(wrong))).ok,"Reject incomplete local data")
    await key(KEY_TAB)
    begin_measurement()
    await walk(x,z,false,back)
    check(actor.position.distance_to(game.Continuation.point(expected.player.feet))>.4,"Moved before restoring "+label)
    check(game.spaces.walk.accepted==spaces.size() and game.spaces.walk.rejected==0,"No missing pre-load events")
    check(game.spaces.walk.followed==followed,"Neri counted separately")
    measured = false
    await key(KEY_TAB)
    if not game.load_from(path):
        check(false,"Load "+label+" "+game.status.text)
        quit(1)
        return
    var actual: Dictionary = JSON.parse_string(game.Continuation.capture(game))
    for k in ["actor","player","partner","doors","low","pitch","third"]:
        check(expected[k]==actual[k],"Restored "+label+" "+k+" expected "+str(expected[k])+" got "+str(actual[k]))
    check(order==game.state.companion.order and carried==game.state.inventory.carried,"Custody and order after load")
    check(game.spaces.walk.accepted==0,"Load does not emit a passage")
    print("RESUME ",view," ",label," feet=",actor.position," floor=",game.state.space," partner=",game.yard.companion.position," carried=",carried!=null)
    await key(KEY_TAB)
    await frames(6)
    spaces.clear()
    begin_measurement()

func saved_clinic() -> void:
    await walk(0,11)
    await walk(-2.75,24.95,true)
    await face(-2.75,29)
    await remember("outside",-2.75,24.1,true)
    await key(KEY_E)
    await frames(7)
    await remember("opening",-2.75,24.07,true)
    await frames(30)
    await walk(-2.75,26.0)
    await remember("threshold",-2.75,24.8,true)
    await walk(-2.75,26.74)
    check(game.state.space=="clinic.intake","Resumed across the jamb")
    Input.action_press(&"yard_crouch")
    await frames(18)
    check(actor.crouched,"Low stance")
    await remember("intake",-2.75,27.8)
    Input.action_release(&"yard_crouch")
    await frames(20)
    await walk(-2.75,24.53,false,true)
    check(spaces==["clinic.street"],"Reversed after load without a duplicate")
    # Negative protocol checks, separate from the measured walk.
    measured = false
    var before: String = game.bridge.snapshot()
    var rev := int(game.state.routines.revision)
    for probe in [[rev-1,-275],[rev,175]]:
        var response: Dictionary = JSON.parse_string(game.bridge.observe_passage("clinic.entry",
            Vector3i(probe[1],0,2590),Vector3i(probe[1],0,2608),false,probe[0]))
        check(not response.ok and before==game.bridge.snapshot(),"Reject stale and out-of-aperture input atomically")
    # Emulate an obsolete presentation revision. The next physical
    # crossing must recover exactly once, with no second accepted event.
    game.state.routines.revision = rev-1
    begin_measurement()
    await walk(-2.75,27.53,true)
    check(game.spaces.walk.retried==1,"Exactly one retry on stale presentation")
    await walk(-2.75,24.52)
    check(spaces==["clinic.street","clinic.intake","clinic.street"],"Usable following rejection")

func saved_stairs() -> void:
    await walk(0,12.2)
    await walk(-5.9,21.14,true)
    await key(KEY_E)
    check(game.yard.companion.mode()=="Following","Invite Neri")
    await walk(-6.43,23.5)
    await walk(-6.4,35.87,true)
    await walk(-4.75,36.73)
    await walk(-4.75,48.15,true)
    await walk(-17.7,48.15,true)
    await walk(-26.8,48.15,true)
    await walk(-26.8,49.99)
    await key(KEY_E)
    check(game.state.inventory.carried!=null,"Carry the lending case")
    await walk(-28.2,45.68)
    await face(-28.2,43.25)
    var door: Dictionary = game.spaces.walk.door_at(actor.position)
    if not door.open: await key(KEY_E)
    await frames(32)
    await walk(-28.2,43.02)
    await walk(-28.2,39.79)
    check(game.state.companion.space=="court.1" and game.yard.companion.position.y>.1,"Neri reached the flight "+str(game.yard.companion.position))
    check(lagged,"Leader and follower crossed independently")
    await remember("flight",-28.2,36.42)
    await walk(-28.2,36.17)
    await walk(-26.78,36.77)
    await frames(32)
    check(game.state.space=="court.2" and game.state.companion.space=="court.2","Both reached upper home")
    await remember("landing",-28.2,36.57)
    await walk(-28.2,36.62)
    await walk(-28.2,43.35)
    await walk(-28.2,46.94)
    await frames(25)
    check(game.state.space=="clinic.street" and game.state.companion.space=="clinic.street" and game.state.inventory.carried!=null,"Returned home with Neri and the original case")

func saved_works() -> void:
    await walk(0,12.2)
    await walk(-5.9,21.14,true)
    await key(KEY_E)
    await walk(0,17.1)
    await walk(4.25,17.1)
    await walk(4.25,13.4)
    check(absf(actor.position.y-1.6)<.15 and game.yard.companion.position.y>.1,"Both on Works flight")
    await remember("works-flight",4.25,10.36)
    await walk(4.25,10.36)
    await walk(5.65,10.36)
    await frames(24)
    check(game.state.space=="workshop.office" and game.state.companion.space=="workshop.office","Neri reached the office")
    await key(KEY_C)
    check(game.yard.companion.mode()=="Waiting","Ask Neri to wait upstairs")
    await remember("office",6.64,10.32)
    await key(KEY_C)
    await walk(4.25,10.36)
    await walk(4.25,17.27)
    await frames(42)
    check(game.state.companion.space=="clinic.street" and game.yard.companion.position.y<.1,"Both down at street level")
    check(spaces==["clinic.street"] and followed==1,"Separate Works exits")

func _run() -> void:
    await start()
    if OS.get_cmdline_user_args().has("--works"):
        await saved_works()
        await finish("restore-works")
    elif OS.get_cmdline_user_args().has("--stairs"):
        await saved_stairs()
        await finish("restore-court")
    else:
        await saved_clinic()
        await finish("restore-clinic")

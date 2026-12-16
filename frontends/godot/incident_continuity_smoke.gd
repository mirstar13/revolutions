extends "res://incident_smoke.gd"
## An unfinished incident, one waiting companion and the other ending.
func _run() -> void:
    game = launch.instantiate()
    root.add_child(game)
    await frames(10)
    pawn = game.yard.pawn
    session = game.bridge
    await approach(true)
    if failures:
        await finish()
        return
    check(game.yard.companion==neri and not neri.mounted and neri.position==waited_at,"Wait outside")
    await key(KEY_E)
    var shift = game.spaces.shift
    check(shift.phase=="Begin","Accepted the shift")
    await walk(2,1.4)
    for i in 235:
        if shift.warning: break
        await physics_frame
    check(shift.warning and shift.warning_mark.visible,"Readable patrol warning")
    await key(KEY_TAB)
    var elapsed: float = game.district_elapsed
    var windup: float = shift.alert
    await frames(210)
    check(game.journal.visible and game.district_elapsed==elapsed and shift.alert==windup,"Journal pauses action and district")
    await key(KEY_TAB)
    await walk(0,-2.05)
    await frames(90)
    check(shift.phase=="Begin" and not shift.warning and game.local_condition.strain==0,"Step clear before discharge")
    checkpoint("active")
    await restore("active")
    shift = game.spaces.shift
    check(shift.equipped and shift.phase=="Begin" and not shift.warning and pawn.position.z>7,"Resume at slip")
    check(game.yard.companion==neri and not neri.mounted and neri.position==waited_at,"Same wait after load")
    await key(KEY_X)
    check(not game.spaces.shift and neri.mounted and neri.position==waited_at and game.yard.companion==neri,"Safe departure")
    await key(KEY_TAB)
    game.time_controls.get_child(0).pressed.emit()
    check(game.state.tick==1 and game.state.shift.phase=="Begin","A day away settles without a combat result")
    await key(KEY_TAB)
    await key(KEY_X)
    shift = game.spaces.shift
    check(shift.phase=="Begin" and shift.equipped and game.state.inventory.issued.size()==1,"Reentry retains one issue")
    var beat: int = game.state.routines.interval
    await walk(2,1.4)
    await frames(315)
    check(shift.phase=="Overrun" and game.local_condition.strain==32 and not shift.equipped,"Failure applies condition")
    check(game.state.routines.interval>beat and game.population.rejected==0,"Accepted clock intervals during encounter")
    checkpoint("overrun")
    await frames(210)
    check(pawn.fall_time==0 and pawn.movement_enabled,"Recover mobility after overrun")
    await restore("overrun")
    check(game.spaces.shift.phase=="Overrun" and game.spaces.shift.worker.position.z < -6,"Witness still inside")
    check(game.local_condition.strain==32 and not game.spaces.shift.rail.broken,"Persistent condition and intact seal")
    await key(KEY_E)
    check(game.state.shift.phase=="Overrun","No fresh shift after failure")
    await key(KEY_X)
    check(game.yard.companion==neri and neri.mounted and neri.position==waited_at,"Return to Neri")
    await key(KEY_C)
    check(neri.mode()=="Following" and game.state.companion.layout.resident==7,"Rejoin by order")
    await walk(2,47.5)
    check(neri.position.distance_to(waited_at)>1.8,"Neri follows under collision")
    checkpoint("departure")
    await finish()

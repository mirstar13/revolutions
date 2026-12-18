extends "res://seamless_smoke.gd"
## Carry the actual workshop stock out of the service yard and into intake.
## The volunteer takes the same route, on her own collision-resolved trail.

var together := false
var partner

func intake() -> void:
    await walk(-2.75,24.78,true)
    await face(-2.75,27)
    var door: Dictionary = game.spaces.walk.door_at(actor.position)
    if not door.open: await key(KEY_E)
    await frames(30)
    await walk(-2.75,27.7)
    await walk(-.10,29.10)
    await face(0,30.3)
    await frames(22)
    check(game.state.space=="clinic.intake","Reach the counter inside")
    if together:
        check(game.state.companion.space==game.state.space,"Neri reached intake on foot at "+str(partner.position))

func leave() -> void:
    await walk(-2.75,27.65)
    await walk(-2.75,24.41)

func issue() -> void:
    await walk(0,15.2,true)
    await walk(0,5.25)
    await walk(-6.9,5.2)
    await walk(-6.9,4.6)
    await key(KEY_E)
    await key(KEY_ENTER)
    check(game.state.yard.route=="Console","Quiet service yard route")
    await walk(0,4.85)
    await walk(0,-1.5)
    await key(KEY_E)
    check(game.state.yard.gate_open,"Open gate with the console cleared")
    await walk(0,-4.5)
    await walk(-4.5,-4.5)
    await key(KEY_E)
    await walk(0,-4.5)
    await key(KEY_E)
    await key(KEY_ENTER)
    check(game.state.yard.relay_restored,"Install cartridge")
    await walk(3.8,-4.5)
    await key(KEY_E)
    check(game.state.district.carrying==8 and actor.carrying_parcel,"Collect an actual parcel")
    if together:
        await frames(85)
        await key(KEY_H)
        check(game.state.companion.carrying and partner.parcel.visible and not actor.carrying_parcel,"Neri takes custody at "+str(partner.position))
    await walk(0,-4.5)
    await walk(0,16.3)

func aftercare() -> void:
    await walk(5.38,24.3)
    await walk(5.38,35.87,true)
    await walk(4.85,47.51,true)
    await walk(17.65,47.51,true)
    await walk(33,47.51,true)
    await walk(33,42.45)
    await key(KEY_E)
    await frames(30)
    await walk(33,35.6)
    await key(KEY_E)
    await walk(33,29.52)
    var shift = game.spaces.shift
    for i in 235:
        if shift.warning: break
        await physics_frame
    check(shift.phase=="Begin" and shift.warning,"Marshal is winding up")
    measured=false
    await key(KEY_TAB)
    var dir := OS.get_environment("REVOLUTIONS_SEAMLESS_DIR")
    var path := dir.path_join("save-warning-"+view+".db") if not dir.is_empty() else ProjectSettings.globalize_path("user://warning-%d.db"%OS.get_process_id())
    var target: Vector3 = shift.warned_at
    var clock: float = shift.alert
    var guard: Vector3 = shift.guard.position
    check(game.save_to(path),"Save active warning "+game.status.text)
    check(game.load_from(path),"Load active warning "+game.status.text)
    shift = game.spaces.shift
    check(shift.warning and shift.warning_mark.visible and shift.alert==clock and shift.warned_at==target and shift.guard.position==guard,"Same alert, target and marshal")
    if dir.is_empty(): DirAccess.remove_absolute(path)
    await key(KEY_TAB)
    await frames(8)
    spaces.clear()
    begin_measurement()
    await frames(312)
    check(shift.phase=="Overrun" and game.local_condition.strain==32,"The warning still resolved")
    await walk(33,42.61)
    await walk(33,47.51,true)
    await walk(17.65,47.51,true)
    await walk(4.85,47.51,true)
    await walk(5.38,35.87,true)
    await walk(5.38,24.3,true)
    await intake()
    await key(KEY_B)
    check(game.local_condition.strain==16 and game.state.district.clinic_stock==7,"Treat actual injury and consume one supply "+game.status.text)
    await leave()

func _run() -> void:
    await start()
    together = OS.get_cmdline_user_args().has("--together")
    partner = game.yard.companion
    await walk(0,16.7)
    if together:
        await walk(-5.9,21.14,true)
        await key(KEY_E)
        check(partner.mode()=="Following","Invite Neri")
    await intake()
    await key(KEY_E)
    check(game.state.district.briefed,"Mira learns of supply shortage inside")
    if together:
        await key(KEY_C)
        check(partner.mode()=="Waiting","Neri can wait inside")
        var stay: Vector3 = partner.position
        await leave()
        await key(KEY_C)
        check(partner.mode()=="Waiting" and partner.position.distance_to(stay)<.015,"No call across a wall")
        await intake()
        await key(KEY_C)
        check(partner.mode()=="Following","Resume at waiting position")
    await leave()
    await issue()
    await intake()
    if together:
        await key(KEY_F)
        check(game.yard.notice_text.contains("got the parcel"),"Neri can speak indoors")
        await key(KEY_H)
        check(actor.carrying_parcel and not partner.parcel.visible,"Return parcel at intake")
        await key(KEY_H)
        check(partner.parcel.visible and game.yard.companion_at_intake(game.spaces.room.to_global(game.yard.block.intake)),"Both in reach of counter at "+str(partner.position))
    await key(KEY_E)
    check(game.state.district.relief=="HandDelivery" and game.state.district.clinic_stock==8 and not game.state.companion.carrying,"Single delivery "+game.status.text)
    await key(KEY_E)
    check(game.state.district.clinic_stock==8,"No double credit")
    if together:
        await key(KEY_F)
        check(game.yard.notice_text.contains("together"),"Shared delivery remembered")
    await key(KEY_B)
    check(game.status.text.contains("already at limit") and game.state.district.clinic_stock==8,"Healthy applicant wastes no supplies")
    await leave()
    if together:
        await walk(-2.75,22.58)
        await frames(31)
        await key(KEY_R)
        check(partner.mode()=="AtPost" and not partner.footsteps.is_empty(),"Dismissal starts a walk")
        await frames(180)
        check(partner.position.distance_to(partner.point(partner.model.layout.post))<.24,"Neri physically returned to her post "+str(partner.position))
        check(lagged and followed==4,"Independent round trips")
    if OS.get_cmdline_user_args().has("--aftercare"):
        await aftercare()
        await finish("aftercare")
    else:
        await finish("shared-delivery" if together else "delivery")

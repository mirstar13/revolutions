extends "res://workshop_smoke.gd"
## Continuous physical route. Headless checks also exercise load and medical contacts.
var game
var actor
var path := ProjectSettings.globalize_path("user://court-%s.db"%OS.get_process_id())

func face(x: float,z: float) -> void:
    var angle := atan2(actor.position.x-x,actor.position.z-z)
    for i in 23:
        var turn := angle_difference(actor.rotation.y,angle)
        actor.look_motion(Vector2(-turn/(23-i)/actor.sensitivity,0))
        await physics_frame

func walk(x: float,z: float) -> void:
    await face(x,z)
    Input.action_press(&"yard_forward")
    for frame in 420:
        if Vector2(actor.position.x-x,actor.position.z-z).length()<.24: break
        await physics_frame
    Input.action_release(&"yard_forward")
    await frames(8)
    check(Vector2(actor.position.x-x,actor.position.z-z).length()<.38,"Route to %s from %s"%[Vector2(x,z),actor.position])

func cross(space: String) -> void:
    await frames(10)
    await key(KEY_X)
    check(game.state.space==space,"Arrival "+space+" at "+str(actor.position))
    await frames(15)

func restore_here() -> void:
    if not Engine.get_write_movie_path().is_empty(): return
    var before: Dictionary = game.state
    check(JSON.parse_string(game.bridge.save_campaign(path)).ok,"Indoor save")
    check(game._receive(game.bridge.load_campaign(path),false,true),"Reload")
    check(game.state==before and actor.body_mesh.appearance==before.appearances["1"],"Same state and Mira")
    await frames(6)

func _run() -> void:
    game=preload("res://main.tscn").instantiate()
    root.add_child(game)
    await frames(10)
    actor=game.yard.pawn
    var bridge = game.bridge
    await walk(0,12)
    await walk(4.2,10.15)
    await face(4.2,8)
    await cross("workshop.office")
    await walk(6.6,12.58)
    await key(KEY_E)
    check(game.state.workshop.status=="PackBatch","Reserve indoors")
    await walk(8.9,17.55)
    await key(KEY_E)
    check(game.state.workshop.status=="ReturnToDesk","Pack indoors")
    await walk(6.6,12.58)
    await key(KEY_E)
    check(game.state.workshop.status=="ClosedToday","Paid indoors")
    await walk(6.6,14.1)
    await cross("clinic.street")
    await face(-2.75,24.8)
    await key(KEY_V)
    await walk(-2.75,24.8)
    await key(KEY_V)
    await cross("clinic.intake")
    if Engine.get_write_movie_path().is_empty():
        await walk(-2.7,27.23)
        await key(KEY_E)
        check(game.yard.furniture[&"clinic.waiting.bench"].broken,"Slat damage indoors")
        await walk(0,27.75)
        await cross("clinic.street")
        check(not game.yard.furniture.has(&"clinic.waiting.bench"),"Fixture unloaded")
        await cross("clinic.intake")
        check(game.yard.furniture[&"clinic.waiting.bench"].broken,"Damage survived remount")
    await restore_here()
    await walk(0,25.9)
    await key(KEY_E)
    check(game.state.district.briefed,"Clinic briefing")
    await frames(30)
    if Engine.get_write_movie_path().is_empty():
        await medical_service()
        await walk(0,25.9)
    await walk(0,27.75)
    await cross("clinic.street")
    await walk(-6.3,24.8)
    await walk(-6.3,34.4)
    await walk(-4.5,35.6)
    await walk(-4.5,47.7)
    await key(KEY_V)
    await walk(-27.2,47.7)
    await key(KEY_V)
    if Engine.get_write_movie_path().is_empty():
        await walk(-26.8,49.88)
        await key(KEY_E)
        check(game.state.inventory.carried!=null,"Carry tool home")
    await walk(-27.2,45.4)
    await cross("court.1")
    await restore_here()
    await walk(-28.2,44.08)
    await walk(-25.5,44.08)
    if Engine.get_write_movie_path().is_empty():
        await walk(-24.4,42.22)
        await walk(-21.6,42.22)
        await key(KEY_E)
        check(game.state.inventory.carried==null and game.state.inventory.containers[1].items.size()==1,"Stored in the same home locker")
        await key(KEY_E)
        check(game.state.inventory.carried!=null and game.state.inventory.carried.id==1,"Retrieved original case indoors")
        await walk(-24.4,42.22)
        await walk(-25.5,44.08)
    await face(-21.8,44.3)
    await frames(20)
    await walk(-28.2,44.08)
    await walk(-28.2,41.55)
    await walk(-28.2,38)
    check(actor.position.y>43.1,"Climbed flight")
    await cross("court.2")
    await restore_here()
    await walk(-28.2,41.6)
    await walk(-27.2,43.04)
    await walk(-24.4,43.04)
    await walk(-23.56,42.4)
    await face(-23.56,39)
    await key(KEY_E)
    await frames(35)
    check(game.spaces.room.doors[0].open,"Opened apartment")
    await walk(-23.56,39.15)
    await face(-20,38.5)
    await frames(24)
    await walk(-23.56,42.4)
    await key(KEY_E)
    await frames(30)
    check(not game.spaces.room.doors[0].open,"Closed apartment")
    if Engine.get_write_movie_path().is_empty():
        await walk(-24.4,43.04)
        await walk(-27.2,43.04)
        await walk(-28.2,41.6)
        await walk(-28.2,38)
        await key(KEY_V)
        await cross("court.1")
        await walk(-28.2,45)
        check(absf(actor.position.y-40)<.2,"Descended to ground level")
        await cross("clinic.street")
        check(actor.third_person and actor.position.y<.15,"Returned with chase camera")
    check(game.bridge==bridge,"One campaign session")
    if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
    if not failures: print("Connected Velin passed")
    game.queue_free()
    await frames(3)
    quit(1 if failures else 0)

func medical_service() -> void:
    # Temporarily advance a saved checkpoint past courier arrival.
    check(JSON.parse_string(game.bridge.save_campaign(path)).ok,"Checkpoint before treatment")
    check(game._receive(game.bridge.report_activity("landing",800,0,2590)),"Indoor strain")
    var strain: int = game.local_condition.strain
    await key(KEY_B)
    check(game.local_condition.strain==strain and game.state.district.clinic_stock==0,"Shortage rejects aid")
    check(game._receive(game.bridge.advance_days(4)),"Courier arrival")
    check(game._receive(game.bridge.report_activity("landing",800,0,2590)),"Indoor contact after resupply")
    strain=game.local_condition.strain
    var stock: int = game.state.district.clinic_stock
    await key(KEY_B)
    check(game.local_condition.strain==strain/2 and game.state.district.clinic_stock==stock-1,"Aid treats strain and consumes stock")
    check(game._receive(game.bridge.load_campaign(path),false,true),"Resume the original route")
    await frames(6)

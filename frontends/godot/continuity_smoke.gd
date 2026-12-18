extends "res://workshop_smoke.gd"
## Physical <-> abstract ownership, physical blockage and reconstruction.
var game
var slot := ProjectSettings.globalize_path("user://residents-%s.db"%OS.get_process_id())

func row(id: int) -> Dictionary:
    var info: Dictionary = JSON.parse_string(game.bridge.inspect_residents()).value
    for resident in info.agents:
        if resident.id == id: return resident
    check(false,"Missing persistent resident")
    return {}

func step_to(index: int) -> void:
    for i in 13000:
        if game.state.routines.interval >= index or game.population.halted: break
        await physics_frame
    check(game.state.routines.interval==index and not game.population.halted,"Reached district interval "+str(index))

func reload_floor() -> void:
    var before: Dictionary = JSON.parse_string(game.bridge.inspect_residents()).value
    var items: Dictionary = game.state.inventory
    var bridge = game.bridge
    var saved: Dictionary = JSON.parse_string(bridge.save_campaign(slot))
    check(saved.ok,"SQLite save")
    game.queue_free()
    await process_frame
    game = preload("main.tscn").instantiate()
    root.add_child(game)
    await frames(4)
    check(game.bridge==bridge and game.state==saved.value,"Scene replacement")
    check(game._receive(bridge.load_campaign(slot),false,true),"SQLite load")
    await frames(5)
    check(JSON.parse_string(bridge.inspect_residents()).value==before and game.state.inventory==items,"No reset or extra transfer")
    check(absf(game.district_elapsed-before.interval*3)<.3, "Local clock restored")
    for body in game.population.bodies.values():
        check(body.rig.appearance==body.row.appearance,"Same fitted resident")
        check(not game.yard.block.street_residents.has(body.id),"Only one representation")

func store_borrowed_case(path: String) -> void:
    check(game._receive(game.bridge.load_campaign(path), false, true),"Load borrowed case")
    check(game._receive(game.bridge.cross_connection("court.entry","court.1",-2720,4540)),"Enter the court")
    check(game._receive(game.bridge.cross_connection("court.stairs","court.2",-2820,3800)),"Reach locker floor")
    game.yard.pawn.reset_at(Vector3(-29.15,40,39.2))
    for frame in 2200:
        var worker = game.population.bodies.get(2)
        if worker and worker.row.performing and worker.row.place=="Locker": break
        await physics_frame
    var before = game.population.bodies.get(2)
    if not before or before.row.place!="Locker" or not before.row.performing:
        check(false,"Physical arrival at the authorized locker")
        return
    check(before.actions.held != null and before.actions.held.instance_id==&"item/1","Holding the original case")
    await reload_floor()
    await frames(70)
    var restored = game.population.bodies[2]
    check(restored.actions.held != null and restored.actions.hands.grip==restored.actions.held,"Case and hand alignment restored")
    await frames(310)
    check(row(2).activity.last==["Locker","Completed"] and restored.actions.held==null,"Released the case after storing it")
    check(game.state.inventory.containers[2].items.is_empty(),"Mira cannot inspect someone else's locker")
    check(JSON.parse_string(game.bridge.save_campaign(path+".after.db")).ok, "Save settled case for replay")

func change_officer(path: String) -> void:
    check(game._receive(game.bridge.load_campaign(path), false, true),"Load clinic handover")
    await frames(6)
    var bodies: Dictionary = game.population.bodies
    check(bodies.has(3) and bodies[3].row.place=="Arcade" and not bodies.has(9),"Outgoing officer clears reception")
    await step_to(21)
    check(not bodies.has(3) and bodies.has(9) and bodies[9].row.performing and bodies[9].row.place=="Reception","Rin takes the actual post")
    check(row(9).activity.failures==0 and row(3).activity.position.space=="clinic.street","No conflict at the desk")
    await reload_floor()
    check(game.population.bodies.has(9) and game.population.bodies[9].row.performing,"New officer persists")

func _run() -> void:
    game=preload("main.tscn").instantiate()
    root.add_child(game)
    await frames(12)
    var bridge = game.bridge
    if game.resident_inspector:
        var unchanged: Dictionary = JSON.parse_string(bridge.inspect_residents())
        await key(KEY_F1)
        await key(KEY_F2)
        check(game.resident_inspector.visible and game.resident_inspector.label.text.contains("Tier"),"Developer selection")
        check(JSON.parse_string(bridge.inspect_residents())==unchanged,"Read-only overlay")
        await key(KEY_F1)
    check(not game.state.routines.has("agents") and not game.state.campaign.has("routines"),"No private activity plan in ordinary view")
    check(not game.population.bodies.has(2) and row(2).activity.position.space=="court.2","Abstract upstairs")
    await step_to(11)
    check(game.population.bodies.has(2) and row(2).activity.travel>0,"En route")
    await reload_floor()
    # Only the observer changes floor. Oren continues independently.
    game.yard.pawn.reset_at(Vector3(4.2,0,10.1))
    await key(KEY_X)
    await frames(5)
    check(not game.population.bodies.has(2) and row(2).activity.task.place=="Packing","Unmount while travelling")
    await step_to(13)
    var away: Dictionary = row(2).activity
    check(away.offstage_travel==2, "Two intervals of abstract walking")
    await reload_floor()
    await key(KEY_X)
    await frames(6)
    var worker = game.population.bodies[2]
    var checkpoint: Vector3 = game.population.navigation.point(away.position.at)
    check(worker.visible and worker.position.distance_to(checkpoint)>4.0, "Restored along the clear route, not back at the checkpoint")
    await key(KEY_X)
    game.yard.pawn.reset_at(Vector3(5,40,14))
    await step_to(25)
    check(game.population.bodies.has(2) and row(2).activity.performing,"Joined workshop")
    await reload_floor()
    for i in 2:
        await key(KEY_X)
        check(not game.population.bodies.has(2),"Demoted in workshop")
        await frames(185)
        await key(KEY_X)
        await frames(8)
        check(game.population.bodies.has(2),"Promoted again")
    for i in 2000:
        if game.population.bodies[2].row.place=="Break":break
        await physics_frame
    check(row(2).activity.suspended!=null,"Rest retains the unfinished job")
    await reload_floor()
    await key(KEY_X)
    await step_to(39)
    check(row(2).activity.resumptions==1 and not game.population.bodies.has(2),"Resumed while off stage")
    await reload_floor()
    check(game._receive(bridge.advance_days(1)), "Abstract settlement")
    check(row(2).activity.completions>=4 and row(2).activity.resumptions==1,"No duplicate completion")
    # A movable body enters Lev's already planned approach. The unobstructed
    # side of the desk remains reachable through a second local path.
    check(game._receive(bridge.initialize_district_v7(42),false,true),"Restart for detour")
    game.yard.pawn.reset_at(Vector3(4.2,0,10.1))
    await key(KEY_X)
    game.yard.pawn.reset_at(Vector3(5,40,15))
    var crate := RigidBody3D.new()
    crate.freeze = true
    crate.collision_layer = 4
    var shape := BoxShape3D.new()
    shape.size = Vector3(.85,1.8,.85)
    var box := CollisionShape3D.new()
    box.shape = shape
    crate.add_child(box)
    crate.position = Vector3(4.5,40.9,18.9)
    game.add_child(crate)
    await step_to(3)
    await frames(4)
    var clerk = game.population.bodies[6]
    check(clerk.status=="Walking","Clerk has a route")
    crate.position = Vector3(5.55,40.9,12.6)
    await step_to(7)
    check(clerk.attempts in [1,2] and clerk.row.performing and row(6).activity.failures==0,"Walked around a moved crate")
    crate.queue_free()
    # Now cut off the entire corridor. No indefinite planning or wall walking.
    check(game._receive(bridge.initialize_district_v7(42),false,true),"Restart")
    game.yard.pawn.reset_at(Vector3(4.2,0,10.1))
    await key(KEY_X)
    game.yard.pawn.reset_at(Vector3(5,40,15))
    await frames(30)
    var previous_requests: int = game.population.navigation.requests
    var blocker := StaticBody3D.new()
    game.add_child(blocker)
    game.yard._collision_box(blocker, Vector3(6.6,41,12.7),Vector3(7,2,.56))
    await step_to(13)
    var agent: Dictionary = row(6).activity
    check(agent.failures==2 and agent.task==null and agent.reason=="Blocked","Bounded recovery, released desk")
    check(game.population.navigation.requests-previous_requests<=6 and game.population.rejected==0,"No per-frame retries")
    blocker.queue_free()
    check(game._receive(bridge.advance_days(1)), "Reset at next day")
    check(row(6).activity.task.place=="Desk","New shift can claim desk")
    # Strategic freight reopens treatment without a scripted player delivery.
    check(game._receive(bridge.initialize_district_v7(42),false,true),"Restart at clinic")
    game.yard.pawn.reset_at(Vector3(-2.75,0,24.9))
    await key(KEY_X)
    # Mira remains at the threshold. Arrivals must be able to pass on either side.
    await step_to(11)
    check(row(3).activity.performing and row(5).activity.performing and row(5).activity.failures==0,"Pass an occupied entrance")
    game.yard.pawn.reset_at(Vector3(-2,40,28))
    for day in 7:
        if row(5).activity.task.place=="Treatment": break
        check(game._receive(bridge.advance_days(1)), "Wait for supplies")
    var door: Dictionary = game.spaces.room.doors[0]
    check(not door.open and row(5).activity.task.place=="Treatment", "Restocked on the far side of the door")
    await step_to(16)
    var ada = game.population.bodies[5]
    check(ada.door_actions==1 and door.open and ada.actions.file.visible,"Ada opens treatment and handles the file")
    check(ada.row.performing and ada.row.place=="Treatment" and row(5).activity.failures==0, "Physical treatment duty")
    await step_to(46)
    check(row(5).activity.attended, "Treatment completed")
    # Save the boundary between the last observation and strategic settlement.
    # Another frontend can hand the game this exact state.
    await step_to(79)
    var before_day: int = game.state.tick
    game.population.step(game)
    var accepted: int = game.population.accepted
    check(game.state.routines.interval==80 and JSON.parse_string(bridge.save_campaign(slot)).ok,"Save the final batch")
    check(game._receive(bridge.load_campaign(slot),false,true),"Reload pending settlement")
    await frames(5)
    check(game.state.tick==before_day+1 and game.state.routines.interval==0 and game.population.accepted==accepted and game.population.rejected==0,"Settle without another contact")
    var case_save := OS.get_environment("REVOLUTION_RESIDENT_CASE_SAVE")
    if not case_save.is_empty(): await store_borrowed_case(case_save)
    var office_save := OS.get_environment("REVOLUTION_RESIDENT_OFFICE_SAVE")
    if not office_save.is_empty(): await change_officer(office_save)
    game.queue_free()
    await process_frame
    if FileAccess.file_exists(slot): DirAccess.remove_absolute(slot)
    if not failures: print("Resident continuity passed")
    quit(1 if failures else 0)

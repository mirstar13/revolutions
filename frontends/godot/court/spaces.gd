extends RefCounted

const Rooms = preload("rooms.gd")
const Street = preload("street.gd")
const Passages = preload("passages.gd")
var walk: Passages
var room: Rooms
var street: Street
var shift: Node3D
var approach: Node3D
var incoming := {}
var exits := []
var last_mount_us := 0

func point(site: Dictionary) -> Vector3:
    return Vector3(site.at.x*.01,site.get("height",0),site.at.z*.01)

func local_point(world: Vector3) -> Vector3:
    return room.to_local(world) if walk and room else world

func mount(game: Node3D, restored: bool, resume := false) -> void:
    var start := Time.get_ticks_usec()
    var yard = game.yard
    var state: Dictionary = game.state
    var connected: bool = state.get("spatial",{}).has("geometry")
    if connected and walk and not restored:
        room = walk.rooms.get(state.space)
        yard.interior = room != null
        return
    if walk:
        walk.clear()
        walk = null
        room = null
    if yard.connected != connected:
        yard.connected = connected
        yard.note.text = yard.WALK_CONTROLS if connected else yard.YARD_CONTROLS
        game.get_viewport().use_occlusion_culling = connected
        if street: street.free()
        if approach: approach.free()
        street = null
        approach = null
        yard.shift_notice = null
        if yard.block:
            yard.block.free()
            yard.block = yard.ClinicBlock.new()
            yard.add_child(yard.block)
            yard.block.build(yard,state.district)
        if yard.inventory: yard.inventory.free()
        yard.inventory = null
        yard.sync_furniture([])
    shift = null
    if room:
        for camera in [yard.pawn.eyes,yard.pawn.chase]:
            camera.environment = null
        game.remove_child(room)
        room.queue_free()
        room = null
    if not street and state.has("spatial"):
        street = Street.new()
        game.add_child(street)
        street.build(yard)
        yard.atmosphere.sunlight.shadow_enabled = true
        yard.atmosphere.sunlight.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
        # Cover the full width of the street and near facades. More distant
        # blocks stay visible without resubmitting them to the shadow map.
        yard.atmosphere.sunlight.directional_shadow_max_distance = 22
    if approach and not state.has("shift"):
        game.remove_child(approach)
        approach.queue_free()
        approach = null
    if state.has("shift") and not approach:
        for link in state.spatial.connections:
            if link.id == "quay.slip":
                approach = load("res://salt_house/approach.gd").new()
                game.add_child(approach)
                approach.build(yard,state.shift,point(link.ends[0]))
    exits.clear()
    if restored and not resume: yard.reset_position()
    yard.walk = null
    yard.interior = false
    if connected:
        walk = Passages.new()
        walk.build(game)
        room = walk.rooms.get(state.space)
        yard.walk = walk
        yard.interior = room != null
        street.visible = true
        yard.block.visible = true
        yard.block.process_mode = Node.PROCESS_MODE_INHERIT
        yard.set_physics_process(true)
        yard.atmosphere.sunlight.visible = true
        for camera in [yard.pawn.eyes,yard.pawn.chase]: camera.far = 125
        if room and not resume:
            var arrival := {"clinic.intake":Vector3(2.75,.02,27.8),"court.1":Vector3(-28.2,.02,44.55),
                "court.2":Vector3(-28.2,.02,38),"workshop.office":Vector3(4.25,.02,10.45),
                "salt.house":Vector3(0,.02,11.8)}
            yard.pawn.reset_at(room.to_global(arrival[state.space]))
    else:
        _mount_archive(game,yard,state)
    last_mount_us = Time.get_ticks_usec()-start

# Frozen v3–v7 paired points, visibility and cameras for old saves and replays.
func _mount_archive(game: Node3D, yard: Node3D, state: Dictionary) -> void:
    if state.has("spatial"):
        var layout: Dictionary = state.spatial
        for link in layout.connections:
            for i in 2:
                if link.ends[i].space != state.space: continue
                var source: Dictionary = link.ends[i].duplicate()
                source.height = Rooms.LANDING_HEIGHTS.get(link.id,{}).get(state.space,0.0)
                exits.append({"id":link.id,"from":source,"to":link.ends[1-i]})
        if state.space != layout.exterior:
            var definition: Dictionary = layout.rooms.filter(func(r): return r.id==state.space)[0]
            room = Rooms.new()
            game.add_child(room)
            room.furnish(yard,definition,state)
        if room or not incoming.is_empty():
            var spawn := point(exits[0].from)
            for link in exits:
                if link.id==incoming.get("id",""): spawn=point(link.from)
            if room: spawn.y+=room.base
            yard.pawn.reset_at(spawn)
    incoming = {}
    if approach: approach.visible = not room
    if street: street.visible = not room and state.has("spatial")
    # Freeze all street residents, including the steward, along with distant
    # exterior fixtures. The pawn, carried items and follower belong to yard.
    if yard.block:
        yard.block.visible = not room
        yard.block.process_mode = Node.PROCESS_MODE_DISABLED if room else Node.PROCESS_MODE_INHERIT
    yard.set_physics_process(not room)
    yard.pending_action = ""
    yard.atmosphere.sunlight.visible = not room
    for camera in [yard.pawn.eyes,yard.pawn.chase]:
        camera.far = 18.0 if room else 125.0
    yard.pawn.chase_arm.spring_length = 1.86 if room else 3.2

func on_shift() -> bool:
    return shift != null and room != null and room.plan.builder=="shift"

func primary_action(yard: Node3D) -> void:
    if not walk:
        if on_shift(): shift.fire()
        elif not room: yard.pending_action = "pulse"
        return
    # A mounted issue still belongs to Mira on the quay. Never turn a
    # refused trigger pull into a separate action in the Service Yard.
    if on_shift() or shift.equipped or shift.handling.held:
        shift.use_issue()
    elif not room:
        if yard.on_service_floor():
            yard.pending_action = "pulse"
        elif shift.stowed or yard.block.quay.contains(yard.pawn.position):
            shift.use_issue()

func project(game: Node3D) -> void:
    if approach:
        approach.refresh(game.state.shift.phase)
    if walk and game.state.has("shift"):
        walk.access(game)
        if not shift:
            shift = approach.mount_shift()
            walk.rooms["salt.house"].add_child(shift)
            shift.enter(game)
        else:
            shift.project()
    elif game.state.get("shift",{}).has("local"):
        if not shift:
            var start := Time.get_ticks_usec()
            shift = approach.mount_shift()
            room.add_child(shift)
            shift.enter(game)
            last_mount_us += Time.get_ticks_usec()-start
        else:
            shift.project()

func contact(pawn: Node3D) -> Dictionary:
    if walk: return {}
    for link in exits:
        var anchor := point(link.from)
        if room: anchor.y+=room.base
        if pawn.position.distance_to(anchor)<=1.44: return link
    return {}

func cross(game: Node3D) -> void:
    var pawn = game.yard.pawn
    incoming = contact(pawn)
    if incoming.is_empty() or not pawn.movement_enabled: return
    var at: Vector3 = pawn.position*100
    var peer = game.yard.companion
    if game.state.campaign.version >= 5 and peer and peer.mode() == "Following":
        if incoming.to.space == "salt.house":
            incoming = {}
            game.yard.flash_notice("Ask Neri to wait here with C before entering.")
            return
        var point_cm: Vector3 = peer.position * 100
        if absf(peer.position.y - pawn.position.y) > 1.0 or not game._receive(game.bridge.cross_together(
                incoming.id, incoming.to.space, roundi(at.x), roundi(at.z), roundi(point_cm.x), roundi(point_cm.z))):
            incoming = {}
            game.yard.flash_notice("Wait for your companion on the landing.")
        return
    if not game._receive(game.bridge.cross_connection(incoming.id,incoming.to.space,roundi(at.x),roundi(at.z))):
        incoming = {}

func interact(game: Node3D, key := 0) -> String:
    var yard = game.yard
    var pawn = yard.pawn
    var state: Dictionary = game.state
    var at: Vector3 = pawn.position
    if on_shift(): return shift.interact(key)
    if walk and yard.companion and state.companion.space == state.space and yard._near_companion():
        if key == KEY_F:
            game._yard_action("TalkToCompanion",at)
            return ""
        if key == KEY_C:
            game._yard_action("Follow" if yard.companion.mode()=="Waiting" else "Wait",at)
            return ""
        if key == KEY_H and (state.companion.carrying or state.district.carrying>0):
            game._yard_action("TakeParcelBack" if state.companion.carrying else "HandParcel",at)
            return ""
    if walk:
        var hint := walk.handle_door(game,key)
        if hint != "": return hint
    var door := {} if walk else room.door_at(at-room.position)
    if not door.is_empty():
        if key==KEY_E:
            var occupants: Array = game.population.bodies.values()
            if yard.companion and yard.companion.mounted: occupants.append(yard.companion)
            room.toggle(door,occupants)
        return "E   Close door" if door.open else "E   Slide open"
    var fixture: Dictionary = yard.fixture_contact()
    if not fixture.is_empty():
        if key==KEY_E: game._yard_action("ServiceFixture",at)
        return "E   Replace bench slats" if fixture.broken else "E   Test bench slats"
    if room.locker:
        var use: Dictionary = yard.inventory.interaction(yard,room.locker)
        if key==KEY_E and use.has("transfer"):
            game._receive(game.bridge.inventory_action(JSON.stringify(use.transfer),roundi(local_point(at).x*100),roundi(local_point(at).z*100)))
        return use.get("hint","")
    var action := ""
    if room.sites.has("shift.desk"):
        var shift = yard.block.workshop
        if state.campaign.version>=4 or state.workshop.status!="PackBatch":
            action=shift.contact(yard)
        if shift.can_cancel(yard):
            if key==KEY_G: game._yard_action("CancelShift",at)
            if action=="": return "G   Cancel shift"
    var intake: Vector3 = room.to_global(yard.block.intake)
    if room.sites.has("intake") and yard._near(intake, state.district.use_cm*.01) and (not walk or yard._visible_target(intake)):
        var aid: bool = yard._near(intake,state.exertion_stations.contact.radius_cm*.01)
        if key==KEY_B and aid:
            game._physical_sample("aid",0)
        var hint := ""
        if walk and yard.companion_at_intake(intake) and state.companion.space == state.space:
            action="DeliverTogether"
            hint="E   Deliver together"
        elif state.district.carrying>0:
            action="DeliverParcel"
            hint="E   Deliver parcel"
        elif not state.district.briefed and state.district.relief==null:
            action="AskClinic"
            hint="E   Talk to intake"
        if key==KEY_E and action!="": game._yard_action(action,at)
        return hint+("    B   First aid" if aid else "")
    if key==KEY_E and action!="": game._yard_action(action,at)
    return {"ClaimShift":"E   Take paid shift","PackBatch":"E   Pack supplies","CompleteShift":"E   Complete shift"}.get(action,"")

func update(game: Node3D, delta: float) -> void:
    var yard = game.yard
    var link := contact(yard.pawn)
    if walk:
        var pulse: bool = not room and not shift.equipped and yard.on_service_floor()
        yard.note.text = yard.YARD_CONTROLS if pulse else yard.WALK_CONTROLS
    if room:
        var detail := ""
        if on_shift():
            detail = "Loading slip  /  East Quay"
            if shift.handling.held: detail = "Tool case   ·   F  Set down"
            elif shift.stowed: detail = "Kestrel stowed   ·   G at the issue desk"
            elif shift.equipped: detail = "Kestrel   ·   Click to fire   ·   " + game.state.shift.local.definition.task
        if room.sites.has("shift.desk"): detail=yard.block.workshop.desk_status.text
        if room.sites.has("intake"): detail=yard.block.status_sign.text
        yard.hud.text = "%s   /   Day %d\n%s" % [room.title,game.state.tick,detail]
        yard.notice_time=maxf(0,yard.notice_time-delta)
        yard.prompt.text = yard.notice_text if yard.notice_time>0 else interact(game)
        if walk and yard.companion and yard.notice_time<=0 and game.state.companion.space==game.state.space and yard._near_companion():
            var hint := "C  Follow" if yard.companion.mode()=="Waiting" else "C  Wait"
            if game.state.companion.carrying: hint += "   H  Take parcel"
            elif game.state.district.carrying>0: hint += "   H  Hand over parcel"
            yard.prompt.text += ("\n" if yard.prompt.text else "") + hint+"   F  Talk to Neri"
    elif walk and yard.notice_time <= 0:
        var hint := walk.handle_door(game)
        if hint != "": yard.prompt.text = hint
    if not link.is_empty():
        yard.prompt.text = (yard.prompt.text+"    " if (not room or on_shift()) and yard.prompt.text!="" else "")+"X   "+("Street" if link.to.space==game.state.spatial.exterior else Rooms.PLANS[link.to.space].title)

extends "shift_action.gd"
## Mounted under the active floor. The district owns the pawn, clock,
## journal, movement input and every accepted projection.

var game: Node3D
var previous: Dictionary
var line := ""
var connected := false
var stowed := false

func enter(host: Node3D) -> void:
    game = host
    bridge = game.bridge
    pawn = game.yard.pawn
    state = game.state
    connected = state.shift.has("scenery")
    definition = state.shift.scenery if connected else state.shift.local.definition
    previous = {
        "layer":pawn.collision_layer, "mask":pawn.collision_mask,
        "arm":pawn.chase_arm.transform, "head":pawn.head.position,
        "footsteps":pawn.foot_contacts_enabled, "note":game.yard.note.text,
    }
    room.district = true
    room.connected = connected
    add_child(room)
    add_child(audio)
    add_child(burst)
    if not connected:
        for camera in [pawn.eyes,pawn.chase]:
            camera.environment = room.shift_sky
            camera.far = 35
        pawn.collision_layer = 2
    pawn.collision_mask = 5
    pawn.foot_contacts_enabled = true
    pawn.foot_contact.connect(footstep)
    if not connected:
        pawn.chase_arm.position = Vector3(.43,.035,0)
        pawn.chase_arm.rotation.x = -.074
        pawn.chase_arm.spring_length = 2.45
        pawn.head.position.z = -.07
    setup_action(state.appearances)
    var slip := point(definition.desk)
    room.box(slip + Vector3(0,.01,0), Vector3(2.6,.02,.16), room.paint("#cc9955"))
    # The longer district chase arm passes over the desk. Hang the board
    # above its sightline and keep both hangers on the same pipe.
    var sign_at := slip + Vector3(0,3.68 if connected else 2.75,1.3)
    var metal := room.paint("#375955")
    for x in [-1.25,1.25]:
        room.pipe(sign_at+Vector3(x,.23,0),Vector3(sign_at.x+x,4.55,sign_at.z),.035,metal)
    room.box(sign_at,Vector3(3.0,.48,.1),metal,connected)
    var exit_sign := room.lettering("EAST QUAY   ↓" if connected else "EAST QUAY   /   X",sign_at+Vector3.FORWARD*.06,.004,Color("#f8ecd5"))
    exit_sign.rotation.y = PI
    if connected:
        exit_sign.double_sided = false
        room.lettering("ISSUE   /   41   ↓",sign_at+Vector3.BACK*.06,.004,Color("#f8ecd5")).double_sided = false
    var locker := slip+Vector3(-1.6,0,-.8)
    room.prop("industrial/models/steel_locker",locker,.58)
    game.yard._collision_box(room,locker+Vector3.UP*.41,Vector3(1,.82,.64))
    project()
    restore_cast()
    if connected: return
    game.yard._position_prompt(true,-110)
    game.yard.note.text = "V  View   ·   Click  Kestrel   ·   F  Lift / set down   ·   E  Use   ·   X  Leave at slip   ·   Tab  Journal"
    game.yard.notice_time = 0

func footstep(surface: StringName, strength: float) -> void:
    audio.play_contact(pawn.global_position,surface,strength)

func _exit_tree() -> void:
    if not is_instance_valid(pawn): return
    pawn.foot_contact.disconnect(footstep)
    pawn.foot_contacts_enabled = previous.footsteps
    pawn.collision_layer = previous.layer
    pawn.collision_mask = previous.mask
    pawn.chase_arm.transform = previous.arm
    pawn.head.position = previous.head
    for camera in [pawn.eyes,pawn.chase]:
        camera.environment = null
    equipped = false
    handling.release()
    if is_instance_valid(held):
        update_grip()
        held.free()
    if connected: return
    game.yard._position_prompt(false)
    game.yard.note.text = previous.note

func project() -> void:
    state = game.state
    phase = state.shift.phase
    if state.shift.has("local"): definition = state.shift.local.definition
    guard.get_child(0).inductor_equipped = phase == "Begin"
    equipped = not stowed and phase in ["Begin","Repelled"] and state.shift.hands_free and \
        state.inventory.get("issued",[]).any(func(item): return connected or item.id == definition.inductors[0])
    if not equipped: handling.release()
    update_grip()
    pause_open = game.journal.visible

func receive(encoded: String) -> bool:
    return game._receive(encoded)

func act(action: String) -> bool:
    var at := to_local(pawn.global_position) * 100
    return receive(bridge.shift_contact(definition.id,action,Vector2i(roundi(at.x),roundi(at.z))))

func on_overrun() -> void:
    # The ordinary fall and recovery keep running. Mira can leave for care.
    update_grip()

func say(text: String, seconds := 4.0) -> void:
    line = text
    message_time = seconds

func update_caption() -> void:
    if message_time <= 0: line = ""

func use_issue() -> void:
    if handling.held:
        game.yard.flash_notice("Tool case in hand · F to set it down")
    elif stowed:
        game.yard.flash_notice("Kestrel stowed · G at the Salt House issue desk to draw")
    elif equipped and not game.spaces.on_shift():
        game.yard.flash_notice("Kestrel unavailable outside Salt House · Return through the slip")
    elif equipped:
        fire()
    elif phase == null or phase == "Discover":
        game.yard.flash_notice("No Kestrel issued · E at the Salt House desk")
    else:
        game.yard.flash_notice("Kestrel unavailable · Check the shift at Salt House")

func interact(key: int) -> String:
    if pause_open or pawn.fall_time > 0: return ""
    var needs_issue: bool = phase == null or phase in ["Discover","Begin"] or (phase == "Repelled" and not rail.broken)
    if needs_issue and not state.shift.hands_free:
        return "Free your hands in Velin before using the slip equipment."
    if key == KEY_F and equipped: handle_case()
    if handling.held: return "F   Set down the tool case"
    var here := to_local(pawn.global_position)
    var at_desk: bool = here.distance_to(point(definition.desk)) <= definition.contact.radius_cm*.01
    if connected and at_desk and phase in ["Begin","Repelled"]:
        if key == KEY_G:
            stowed = not stowed
            project()
        return "G   Draw issued Kestrel" if stowed else "G   Stow Kestrel and step away · shift stays open"
    if phase == null or phase == "Discover":
        if at_desk:
            if key == KEY_E and act("Begin"):
                say("Mara   /   I'm behind the intake rail. Watch Orra's signal.")
            return "E   Accept Kestrel and help Mara"
        return "Mara   /   Orra sealed me in. The slip locker has a Kestrel."
    if phase == "Repelled" and rail.broken and here.distance_to(point(definition.station)) <= definition.contact.radius_cm*.01:
        if key == KEY_E: release_worker()
        return "E   Call Mara through"
    if line: return line
    if phase == "Begin":
        return "Move clear of the amber mark!" if warning else "Interrupt Orra's charge or dodge the marked area."
    if phase == "Repelled": return "Call Mara at the intake." if rail.broken else "Break the intake seal."
    if phase == "Escaped": return "Mara is clear. Return to East Quay at the slip."
    return "Curfew holds. Return via the slip for clinic care."

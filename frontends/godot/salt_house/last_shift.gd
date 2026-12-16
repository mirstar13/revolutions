extends "shift_action.gd"
## Isolated reference launch and development controls.

const SAVE := "user://salt-house.sqlite"
var dot := Label.new()
var caption := Label.new()
var menu := VBoxContainer.new()
var diagnostics := Label.new()
var large_captions := false
var settings := ConfigFile.new()
const SETTINGS := "user://salt-house-settings.cfg"

func _ready() -> void:
    pawn = Pawn.new()
    add_child(room)
    add_child(audio)
    add_child(burst)
    _interface()
    if settings.load(SETTINGS) == OK:
        reduced = settings.get_value("access","reduced",false)
        large_captions = settings.get_value("access","large_captions",false)
    apply_accessibility()
    if not ClassDB.class_exists(&"FoundryBridge"):
        say("Native simulation unavailable. Build the Godot extension.",60)
        return
    bridge = ClassDB.instantiate(&"FoundryBridge")
    if not receive(bridge.start_salt_house()): return
    pawn.full_body_first_person = true
    pawn.foot_contacts_enabled = true
    pawn.contacts.plant_feet = true
    pawn.collision_layer = 2
    pawn.collision_mask = 5
    pawn.body_mesh.presentation = preload("res://assets/characters/RenV2.glb")
    add_child(pawn)
    pawn.chase_arm.position = Vector3(0.43,0.035,0)
    pawn.chase_arm.rotation.x = -0.074
    pawn.chase_arm.spring_length = 2.45
    pawn.reset_at(Vector3(0,0.02,7.5))
    pawn.foot_contact.connect(func(surface:StringName, strength:float): audio.play_contact(pawn.position,surface,strength))
    pawn.head.position.z = -0.07
    pawn.eyes.position.z = -0.022
    setup_action({})
    camera_mode(false)
    if phase == null: act("Begin")
    project_state()
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    say("Mara   /   They sealed us in. I'm behind the intake rail.",7)

func camera_mode(third: bool) -> void:
    pawn.set_third_person(third)
    # Hide the player's animated upper body from the near lens only.
    for mesh in pawn.body_mesh.figure.find_children("*","MeshInstance3D",true,false):
        mesh.set_layer_mask_value(1,mesh.name in [&"TrousersAndBoots",&"Footwear"] or mesh.name.begins_with("Hand") or mesh.name.begins_with("Sleeve"))
        mesh.set_layer_mask_value(2,true)

func _interface() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    layer.add_child(dot)
    dot.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    dot.position -= Vector2(4,12)
    dot.text = "·"
    layer.add_child(caption)
    caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
    caption.offset_left = 28
    caption.offset_top = -76
    for label in [dot,caption,diagnostics]:
        label.add_theme_constant_override("outline_size",5)
    layer.add_child(menu)
    menu.position = Vector2(28,38)
    for spec in [["Return to shift",toggle_menu],["Save shift",save_shift],["Load shift",load_shift],["Reduced effects",toggle_effects],["Large captions",toggle_captions],["Reset shift",restart]]:
        var b := Button.new()
        b.text = spec[0]
        b.pressed.connect(spec[1])
        menu.add_child(b)
    var guide := Label.new()
    guide.text = "Slip carbine\nF  Lift / set down case     Click  Fire     V  View     E  Call through\nWASD  Move     Shift  Run     Ctrl  Crouch"
    guide.add_theme_constant_override("outline_size",5)
    menu.add_child(guide)
    menu.hide()
    layer.add_child(diagnostics)
    diagnostics.position = Vector2(28,8)
    diagnostics.hide()

func say(line:String,seconds:=4.0) -> void:
    caption.text = line
    message_time = seconds

func toggle_effects() -> void:
    reduced = not reduced
    persist_accessibility()

func toggle_captions() -> void:
    large_captions = not large_captions
    persist_accessibility()

func persist_accessibility() -> void:
    apply_accessibility()
    settings.set_value("access","reduced",reduced)
    settings.set_value("access","large_captions",large_captions)
    if settings.save(SETTINGS) != OK: say("Could not save display preferences.")

func apply_accessibility() -> void:
    caption.add_theme_font_size_override("font_size",28 if large_captions else 21)
    menu.get_child(4).text = "Large captions: " + ("on" if large_captions else "off")
    burst.reduced = reduced
    menu.get_child(3).text = "Reduced effects: " + ("on" if reduced else "off")

func toggle_menu() -> void:
    pause_open = not pause_open
    menu.visible = pause_open
    pawn.movement_enabled = not pause_open and phase != "Overrun"
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if pause_open else Input.MOUSE_MODE_CAPTURED

func restart() -> void:
    get_tree().reload_current_scene()

func receive(encoded:String) -> bool:
    var result:Dictionary = JSON.parse_string(encoded)
    if not result.get("ok",false):
        say(str(result.get("error","Simulation rejected the action")))
        return false
    state = result.value
    for incident in state.encounters:
        if incident.definition.id == 41:
            definition = incident.definition
            phase = incident.phase
            return true
    say("Shift definition unavailable.")
    return false

func act(action:String) -> bool:
    return receive(bridge.use_encounter(definition.id,action,roundi(pawn.position.x*100),roundi(pawn.position.z*100)))

func save_shift() -> void:
    if receive(bridge.save_shift(ProjectSettings.globalize_path(SAVE))): say("Shift saved.")

func load_shift() -> void:
    if not FileAccess.file_exists(SAVE):
        say("No shift saved.")
        return
    if receive(bridge.load_shift(ProjectSettings.globalize_path(SAVE))):
        project_state()
        say("Shift restored.")

func project_state() -> void:
    restore_cast()
    pawn.reset_at(Vector3(0,0.02,7.5) if phase != "Escaped" else Vector3(0,0.02,-3.4))
    pawn.movement_factor = float(state.mobility) / 100
    pawn.movement_enabled = not pause_open and phase != "Overrun"

func _unhandled_input(e:InputEvent) -> void:
    if not is_instance_valid(guard): return
    if e is InputEventKey and e.pressed and not e.echo:
        match e.keycode:
            KEY_BRACKETLEFT, KEY_BRACKETRIGHT, KEY_PAGEUP, KEY_PAGEDOWN:
                if not pause_open and pawn.third_person:
                    var arm := pawn.chase_arm
                    match e.keycode:
                        KEY_BRACKETLEFT: arm.spring_length = maxf(1.3,arm.spring_length-0.25)
                        KEY_BRACKETRIGHT: arm.spring_length = minf(4.0,arm.spring_length+0.25)
                        KEY_PAGEUP: arm.position.y = minf(0.45,arm.position.y+0.075)
                        KEY_PAGEDOWN: arm.position.y = maxf(-0.25,arm.position.y-0.075)
            KEY_ESCAPE: toggle_menu()
            KEY_F1:
                diagnostics.visible = not diagnostics.visible
                if diagnostics.visible:
                    var replay: Dictionary = JSON.parse_string(bridge.verify_replay())
                    diagnostics.text = "Shift %s   ·   %s commands   ·   Replay %s" % [phase,state.commands,replay.ok]
            KEY_F:
                if not pause_open: handle_case()
            KEY_V:
                if not pause_open: camera_mode(not pawn.third_person)
            KEY_E:
                if not pause_open: release_worker()
    if pause_open: return
    if e is InputEventMouseMotion: pawn.look_motion(e.relative)
    if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: fire()

func update_caption() -> void:
    if message_time <= 0:
        caption.text = ""
        if phase == "Repelled" and rail.broken and pawn.position.distance_to(rail.position)<2.35:
            caption.text = "E   •   Call Mara through"
        elif phase == "Overrun": caption.text = "The intake is under curfew.   Esc   •   Shift menu"

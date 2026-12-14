extends Node3D

const Pawn = preload("res://yard_pawn.gd")
const Figure = preload("res://district_figure.gd")
const SlipCarbine = preload("res://assets/characters/SlipCarbine.glb")
const WatchCarbine = preload("res://assets/characters/WatchCarbine.glb")
const Room = preload("pump_house.gd")
const SAVE := "user://salt-house.sqlite"
var bridge: Object
var state: Dictionary
var phase: Variant
var pawn := Pawn.new()
var room := Room.new()
var rail := preload("res://foundry/load_fixture.gd").new()
var audio := preload("res://foundry/contact_audio.gd").new()
var burst := preload("res://foundry/resonance_burst.gd").new()
var guard: CharacterBody3D
var worker: CharacterBody3D
var held := SlipCarbine.instantiate() as Node3D
var guard_grip := preload("res://workwear_contacts.gd").new()
var marshal_fork := WatchCarbine.instantiate() as Node3D
var handling := preload("res://foundry/physical_interactions.gd").new()
var dot := Label.new()
var caption := Label.new()
var menu := VBoxContainer.new()
var diagnostics := Label.new()
var alert := 0.0
var warning := false
var warned_at := Vector3.ZERO
var warning_mark: MeshInstance3D
var recovery := 0.0
var stagger := 0
var heat := 0.0
var message_time := 0.0
var reduced := false
var walking_out := false
var patrol_clock := 0.0
var pause_open := false
var large_captions := false
var settings := ConfigFile.new()
var debris_cases: Array[RigidBody3D] = []
const SETTINGS := "user://salt-house-settings.cfg"

func _ready() -> void:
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
    pawn.head.add_child(held)
    held.position = Vector3(0.09,-0.15,-0.29)
    held.rotation.y = 0.045
    pawn.body_mesh.inductor_equipped = true
    handling.pawn = pawn
    add_child(handling)
    handling.add_child(handling.audio)
    camera_mode(false)
    guard = character(preload("res://assets/characters/Orra.glb"),Vector3(0.8,0,-2.5))
    worker = character(preload("res://assets/characters/Mara.glb"),Vector3(-0.74,0,-7.2))
    guard.set_meta("person_id",state.encounters[0].definition.helper)
    worker.set_meta("person_id",state.encounters[0].definition.witness)
    var guard_figure: Figure = guard.get_child(0)
    mount(guard_figure,marshal_fork)
    guard_figure.skeleton.add_child(guard_grip)
    guard_grip.grip = marshal_fork
    guard_grip.asymmetric_grip = true
    guard_grip.support_hand_only = true
    for i in 2:
        var case_body := preload("res://foundry/physical_prop.gd").new()
        case_body.configure(StringName("shift.case.%d" % i),preload("res://foundry/props.json").data.definitions[1],preload("res://assets/industrial/models/repair_tool_case.glb"))
        add_child(case_body)
        case_body.position = Vector3(1.0+i*0.48,0.2,-4.98)
        case_body.impact.connect(audio.play_contact)
        debris_cases.append(case_body)
    rail.configure_fixture(state.furniture[0])
    add_child(rail)
    rail.position = Vector3(0,rail.bounds.y*0.5,-5.4)
    rail.impact.connect(audio.play_contact)
    warning_mark = room.box(Vector3.ZERO,Vector3(1.7,0.025,1.7),room.paint("#b88a49"))
    warning_mark.hide()
    if phase == null: act("Begin")
    project_state()
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    say("Mara   /   They sealed us in. I'm behind the intake rail.",7)

func character(model:PackedScene,at:Vector3) -> CharacterBody3D:
    var npc := CharacterBody3D.new()
    npc.collision_layer = 4
    npc.collision_mask = 1
    var figure := Figure.new()
    figure.presentation = model
    npc.add_child(figure)
    var c := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.height = 1.68
    capsule.radius = 0.31
    c.shape = capsule
    c.position.y = 0.84
    npc.add_child(c)
    add_child(npc)
    npc.position = at
    npc.rotation.y = PI
    figure.regular_head.set_layer_mask_value(1,true)
    return npc

func mount(figure: Figure, gun: Node3D) -> void:
    var joint := BoneAttachment3D.new()
    figure.skeleton.add_child(joint)
    joint.bone_name = "Forearm.R"
    joint.add_child(gun)
    gun.position.y = 0.21
    gun.rotation.x = PI * 0.62
    figure.inductor_equipped = true
    figure.set_grasp(0.88)

func camera_mode(third: bool) -> void:
    pawn.set_third_person(third)
    # Hide the player's animated upper body from the near lens only.
    for mesh in pawn.body_mesh.figure.find_children("*","MeshInstance3D",true,false):
        mesh.set_layer_mask_value(1,mesh.name in [&"TrousersAndBoots",&"Footwear"] or mesh.name.begins_with("Hand") or mesh.name.begins_with("Sleeve"))
        mesh.set_layer_mask_value(2,true)

func update_grip() -> void:
    var on_weapon := handling.held == null
    held.visible = on_weapon and pawn.fall_time == 0
    pawn.body_mesh.inductor_equipped = on_weapon
    pawn.body_mesh.set_grasp(0.9 if on_weapon else 0.62)
    pawn.contacts.asymmetric_grip = on_weapon
    pawn.contacts.grip = held if on_weapon else handling.held

func handle_case() -> void:
    if pawn.fall_time > 0 or not pawn.movement_enabled: return
    if handling.held != null:
        handling.release()
    else:
        var target := handling.target()
        if target in debris_cases:
            if handling.grab(target):
                handling.hold_distance = 0.56
    update_grip()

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
    phase = state.encounters[0].phase
    return true

func act(action:String) -> bool:
    return receive(bridge.use_encounter(state.encounters[0].definition.id,action,roundi(pawn.position.x*100),roundi(pawn.position.z*100)))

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
    handling.release()
    update_grip()
    rail.set_broken(state.furniture[0].broken,false)
    rail.clear_fragments()
    walking_out = false
    warning = false
    recovery = 0
    stagger = 0
    alert = 0
    heat = 0
    warning_mark.hide()
    var figure:Figure = guard.get_child(0)
    if figure.fall_time > 0: figure.stop_fall()
    guard.position = Vector3(0.8,0,-2.5) if phase == "Begin" or phase == "Overrun" else Vector3(3.2,0,-3.9)
    guard.rotation.y = PI
    figure.inductor_equipped = phase == "Begin"
    figure.pose(0,true,false,phase in ["Repelled","Escaped"])
    worker.position = Vector3(-1,0,4.4) if phase == "Escaped" else Vector3(-0.74,0,-7.2)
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

func ray(a:Vector3,b:Vector3,exclude:Array[RID]) -> Dictionary:
    return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,7,exclude))

func flash_line(a:Vector3,b:Vector3,color:String) -> void:
    if reduced or a.distance_squared_to(b)<0.001: return
    var line := room.pipe(a,b,0.009,room.paint(color))
    var tween := create_tween()
    tween.tween_interval(0.09)
    tween.tween_callback(line.queue_free)

func play_cue(at:Vector3,clip:AudioStream,db:float) -> void:
    if AudioServer.get_driver_name() == "Dummy" and Engine.get_write_movie_path().is_empty(): return
    var voice := AudioStreamPlayer3D.new()
    voice.stream = clip
    voice.volume_db = db
    voice.unit_size = 3
    add_child(voice)
    voice.position = at
    voice.finished.connect(voice.queue_free)
    voice.play()

func collapse(at:Vector3) -> void:
    if reduced: return
    for i in 15:
        var angle := i*2.4
        var outward := Vector3(cos(angle),0.38+0.2*(i%4),sin(angle))
        var chip := room.box(at,Vector3(0.06,0.11,0.08),room.paint("#d2b185" if i%3 else "#6c6053"))
        var t := create_tween().set_parallel(true)
        t.tween_property(chip,"position",at+outward*(0.6+0.19*(i%6)),0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
        t.tween_property(chip,"rotation",outward*3,0.36)
        t.chain().tween_property(chip,"scale",Vector3.ONE*0.06,0.28)
        t.chain().tween_callback(chip.queue_free)

func fire() -> void:
    if handling.held != null or pawn.fall_time > 0 or pause_open or recovery > 0 or phase in ["Escaped","Overrun"]: return
    var cam := get_viewport().get_camera_3d()
    var a := cam.global_position
    var end := a-cam.global_basis.z*30
    var aim := ray(a,end,[pawn.get_rid()])
    var muzzle := pawn.head.global_position + pawn.global_basis.x*0.22
    end = aim.get("position",end)
    var hit := ray(muzzle,end+(end-muzzle).normalized()*0.06,[pawn.get_rid()])
    end = hit.get("position",end)
    flash_line(held.to_global(Vector3(0,0.01,-0.34)),end,"#f8ceb1")
    recovery = 0.33
    pawn.body_mesh.animate_signal()
    play_cue(muzzle,preload("induction.wav"),-10)
    if hit.get("collider") == guard and phase == "Begin":
        stagger += 1
        heat = 0.42
        alert = maxf(0,alert-0.8)
        if stagger >= 2 and act("Repelled"):
            guard.get_child(0).start_fall(guard,Vector3(0.35,0,-0.7))
            say("Mara   /   The rail! Break the seal.")
    elif hit.get("collider") == rail and not rail.broken:
        var origin := Vector2i(roundi(pawn.position.x*100),roundi(pawn.position.z*100))
        var contact := Vector2i(roundi(end.x*100),roundi(end.z*100))
        if receive(bridge.discharge_seal(rail.instance_id,state.encounters[0].definition.inductors[0],origin,contact)):
            rail.set_broken(true,true)
            burst.discharge(end,rail.fragments+debris_cases,cam)
            collapse(end)
            play_cue(end,preload("collapse.wav"),-4)
            audio.play_contact(end,&"metal",1.0,0.45)
            say("The intake rail has given way.")

func release_worker() -> void:
    if phase == "Repelled" and rail.broken and act("Escaped"):
        walking_out = true
        say("Mara   /   I'll tell the morning shift who opened that door.",7)

func _process(_delta:float) -> void:
    if not is_instance_valid(guard): return
    # Keep the bore on the sight line while the common rig carries the grip.
    if pawn.fall_time > 0 and handling.held != null: handling.release()
    update_grip()
    held.rotation.x = 0.12*recovery/0.33
    if phase == "Begin":
        marshal_fork.global_basis = guard.global_basis
    guard_grip.active = phase == "Begin" and guard.get_child(0).fall_time == 0
    marshal_fork.visible = phase in ["Begin","Overrun"]

func _physics_process(dt:float) -> void:
    if not is_instance_valid(guard) or pause_open: return
    message_time -= dt
    if message_time <= 0:
        caption.text = ""
        if phase == "Repelled" and rail.broken and pawn.position.distance_to(rail.position)<2.35:
            caption.text = "E   •   Call Mara through"
        elif phase == "Overrun": caption.text = "The intake is under curfew.   Esc   •   Shift menu"
    recovery = maxf(0,recovery-dt)
    heat = maxf(0,heat-dt)
    held.position.z = -0.29 + 0.045*pow(recovery/0.33,2)
    var figure:Figure = guard.get_child(0)
    if phase == "Begin":
        patrol_clock += dt
        var next := Vector3(1.8*sin(patrol_clock*0.67),0,-2.5)
        guard.position = guard.position.move_toward(next,dt*(0.1 if heat>0 else 1.45))
        var facing := pawn.position
        facing.y = guard.position.y
        if guard.position.distance_squared_to(facing)>0.001: guard.look_at(facing)
        figure.pose(0.48 if heat==0 else 0.0,true,false,heat>0)
        var eye := guard.position+Vector3.UP*1.35
        var visible_target: bool = ray(eye,pawn.position+Vector3.UP,[guard.get_rid()]).get("collider") == pawn
        if warning or (visible_target and pawn.position.z < 4.0): alert += dt
        if alert >= 2.8 and not warning:
            warning = true
            warned_at = pawn.position
            warning_mark.position = Vector3(warned_at.x,0.025,warned_at.z)
            warning_mark.show()
            figure.animate_signal()
            audio.play_contact(eye,&"metal",0.9,1.7)
            say("The marshal's arc is winding up.",1.2)
        if alert >= 4.3:
            flash_line(eye,warned_at+Vector3.UP*0.2,"#f5ab70")
            burst.discharge(warned_at+Vector3.UP*0.22,[],get_viewport().get_camera_3d())
            if visible_target and pawn.position.distance_to(warned_at)<1.25 and act("Overrun"):
                pawn.begin_fall()
                pawn.movement_enabled = false
                say("The intake is under curfew. Mara remains inside.")
            alert = 0
            warning = false
            warning_mark.hide()
    else:
        warning_mark.hide()
        if phase in ["Repelled","Escaped"] and figure.fall_time == 0:
            figure.inductor_equipped = false
            figure.pose(0,true,false,true)
    if phase == "Begin":
        var crouch_in_cover := heat>0 or warning
        worker.get_child(0).pose(0,true,false,crouch_in_cover)
    if walking_out:
        var target := Vector3(0,0,-5.85) if worker.position.z < -5.86 else Vector3(-1.0,0,4.4)
        var direction := Vector3(target.x-worker.position.x,0,target.z-worker.position.z)
        worker.velocity = direction.limit_length(1.8*dt)/dt
        worker.move_and_slide()
        if direction.length_squared()>0.001:
            worker.rotation.y = lerp_angle(worker.rotation.y,atan2(-direction.x,-direction.z),minf(dt*8,1))
        walking_out = worker.position.distance_to(Vector3(-1,0,4.4)) > 0.03
        worker.get_child(0).pose(1.8 if walking_out else 0.0)

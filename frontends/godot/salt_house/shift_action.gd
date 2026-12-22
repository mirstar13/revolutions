@abstract
extends Node3D
## Shared physical shift. The owner supplies a pawn, an actor view and
## command handlers. Only the reference launch owns a development session.

const Pawn = preload("res://yard_pawn.gd")
const Figure = preload("res://district_figure.gd")
const SlipCarbine = preload("res://assets/characters/SlipCarbine.glb")
const WatchCarbine = preload("res://assets/characters/WatchCarbine.glb")
const Room = preload("pump_house.gd")
var bridge: Object
var state: Dictionary
var phase: Variant
var pawn: Pawn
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
var lane := 0.0
var patrol_clock := 0.0
var pause_open := false
var debris_cases: Array[RigidBody3D] = []

var definition: Dictionary
var equipped := true
var patrol: Vector3
var retreat: Vector3
var intake: Vector3
var threshold: Vector3
var safe: Vector3

@abstract func receive(encoded: String) -> bool
@abstract func act(action: String) -> bool
@abstract func say(line: String, seconds := 4.0) -> void
@abstract func update_caption() -> void

func point(cm: Dictionary) -> Vector3:
    return Vector3(cm.x * .01, 0, cm.z * .01)

func fixture() -> Dictionary:
    if state.get("shift",{}).has("scenery"): return state.shift.scenery.rail
    for entry in state.furniture:
        if entry.id == definition.exit_fixture: return entry
    return {}

func setup_action(looks: Dictionary) -> void:
    # Historical standalone content predates the authored patrol anchors.
    var sites: Dictionary = definition.get("shift",{})
    patrol = point(sites.patrol) if sites else Vector3(0.8,0,-2.5)
    retreat = point(sites.retreat) if sites else Vector3(3.2,0,-3.9)
    intake = point(sites.intake) if sites else Vector3(-0.74,0,-7.2)
    threshold = point(sites.threshold) if sites else Vector3(0,0,-5.85)
    safe = point(sites.safe) if sites else Vector3(-1,0,4.4)
    pawn.head.add_child(held)
    held.position = Vector3(0.09,-0.15,-0.29)
    held.rotation.y = 0.045
    pawn.body_mesh.inductor_equipped = true
    handling.pawn = pawn
    add_child(handling)
    handling.add_child(handling.audio)
    guard = character("res://assets/characters/Orra.glb",patrol, looks.get(str(int(definition.helper)),{}))
    worker = character("res://assets/characters/Mara.glb",intake, looks.get(str(int(definition.witness)),{}))
    guard.set_meta("person_id",definition.helper)
    worker.set_meta("person_id",definition.witness)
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
    rail.configure_fixture(fixture())
    add_child(rail)
    rail.position = point(definition.station)+Vector3.UP*rail.bounds.y*0.5
    rail.impact.connect(audio.play_contact)
    warning_mark = room.box(Vector3.ZERO,Vector3(1.7,0.025,1.7),room.paint("#b88a49"))
    warning_mark.hide()

func character(reference:String,at:Vector3,look:Dictionary) -> CharacterBody3D:
    var npc := CharacterBody3D.new()
    npc.collision_layer = 4
    npc.collision_mask = 1
    var figure := Figure.new()
    if look: figure.dress(look)
    else: figure.presentation = load(reference)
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
    if figure.regular_head: figure.regular_head.set_layer_mask_value(1,true)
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

func update_grip() -> void:
    if not equipped:
        held.hide()
        pawn.body_mesh.inductor_equipped = false
        pawn.contacts.asymmetric_grip = false
        if pawn.contacts.grip == held:
            pawn.contacts.grip = null
            pawn.body_mesh.set_grasp(0)
        return
    var on_weapon := handling.held == null
    held.visible = on_weapon and pawn.fall_time == 0
    pawn.body_mesh.inductor_equipped = on_weapon
    if pawn.body_mesh.mira:
        pawn.body_mesh.set_grasp(1.0, not on_weapon)
    else:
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

func restore_cast() -> void:
    handling.release()
    update_grip()
    rail.set_broken(fixture().broken,false)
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
    guard.position = retreat if phase in ["Repelled","Escaped"] else patrol
    guard.rotation.y = PI
    figure.inductor_equipped = phase == "Begin"
    figure.pose(0,true,false,phase in ["Repelled","Escaped"])
    worker.position = safe if phase == "Escaped" else intake

func ray(a:Vector3,b:Vector3,exclude:Array[RID]) -> Dictionary:
    return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,7,exclude))

func flash_line(a:Vector3,b:Vector3,color:String) -> void:
    if reduced or a.distance_squared_to(b)<0.001: return
    var line := room.pipe(room.to_local(a),room.to_local(b),0.009,room.paint(color))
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
    voice.global_position = at
    voice.finished.connect(voice.queue_free)
    voice.play()

func collapse(at:Vector3) -> void:
    if reduced: return
    for i in 15:
        var angle := i*2.4
        var outward := Vector3(cos(angle),0.38+0.2*(i%4),sin(angle))
        var chip := room.box(room.to_local(at),Vector3(0.06,0.11,0.08),room.paint("#d2b185" if i%3 else "#6c6053"))
        var t := create_tween().set_parallel(true)
        t.tween_property(chip,"position",room.to_local(at)+outward*(0.6+0.19*(i%6)),0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
        t.tween_property(chip,"rotation",outward*3,0.36)
        t.chain().tween_property(chip,"scale",Vector3.ONE*0.06,0.28)
        t.chain().tween_callback(chip.queue_free)

func fire() -> void:
    if not equipped or handling.held != null or pawn.fall_time > 0 or pause_open or recovery > 0 or phase in ["Escaped","Overrun"]: return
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
            say("Mara   /   Is it safe to come through?" if rail.broken else "Mara   /   The rail! Break the seal.")
    elif hit.get("collider") == rail and not rail.broken:
        var local_origin := to_local(pawn.global_position)
        var local_hit := to_local(end)
        var origin := Vector2i(roundi(local_origin.x*100),roundi(local_origin.z*100))
        var contact := Vector2i(roundi(local_hit.x*100),roundi(local_hit.z*100))
        if receive(bridge.discharge_seal(rail.instance_id,definition.inductors[0],origin,contact)):
            rail.set_broken(true,true)
            burst.discharge(end,rail.fragments+debris_cases,cam)
            collapse(end)
            play_cue(end,preload("collapse.wav"),-4)
            audio.play_contact(end,&"metal",1.0,0.45)
            say("The intake rail has given way.")

func release_worker() -> void:
    if phase == "Repelled" and rail.broken and act("Escaped"):
        walking_out = true
        if definition.has("shift"):
            # Pick the free half of the two-metre opening once, so Mara
            # doesn't push the caller down the pump floor or weave on turns.
            lane = .78 if to_local(pawn.global_position).x < threshold.x else -.78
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
    update_caption()
    recovery = maxf(0,recovery-dt)
    heat = maxf(0,heat-dt)
    held.position.z = -0.29 + 0.045*pow(recovery/0.33,2)
    var figure:Figure = guard.get_child(0)
    if phase == "Begin":
        patrol_clock += dt
        var next := Vector3(1.8*sin(patrol_clock*0.67),0,patrol.z)
        guard.position = guard.position.move_toward(next,dt*(0.1 if heat>0 else 1.45))
        var facing := to_local(pawn.global_position)
        facing.y = guard.position.y
        if guard.position.distance_squared_to(facing)>0.001: guard.look_at(to_global(facing))
        figure.pose(0.48 if heat==0 else 0.0,true,false,heat>0)
        var eye := guard.global_position+Vector3.UP*1.35
        var visible_target: bool = ray(eye,pawn.global_position+Vector3.UP,[guard.get_rid()]).get("collider") == pawn
        if warning or (visible_target and facing.z < 4.0): alert += dt
        if alert >= 2.8 and not warning:
            warning = true
            warned_at = pawn.global_position
            warning_mark.position = Vector3(facing.x,0.025,facing.z)
            warning_mark.show()
            figure.animate_signal()
            audio.play_contact(eye,&"metal",0.9,1.7)
            say("The marshal's arc is winding up.",1.2)
        if alert >= 4.3:
            flash_line(eye,warned_at+Vector3.UP*0.2,"#f5ab70")
            burst.discharge(warned_at+Vector3.UP*0.22,[],get_viewport().get_camera_3d())
            if visible_target and pawn.global_position.distance_to(warned_at)<1.25 and act("Overrun"):
                pawn.begin_fall()
                on_overrun()
                say("The intake is under curfew. Mara remains inside.")
            alert = 0
            warning = false
            warning_mark.hide()
    else:
        warning_mark.hide()
        if phase in ["Repelled","Escaped"]:
            # The assigned marshal regains footing and withdraws to the same
            # authored post used on remount. A fallen body is not a standing wall.
            if definition.has("shift"):
                guard.collision_layer = 0 if figure.fall_time > 0 else 4
                var away := retreat - guard.position
                away.y = 0
                guard.velocity = away.limit_length(1.35*dt)/dt if figure.fall_time == 0 else Vector3.ZERO
                guard.velocity.y = -1
                guard.move_and_slide()
            if figure.fall_time == 0:
                figure.inductor_equipped = false
                figure.pose(guard.velocity.slide(Vector3.UP).length(),true,false,true)
    if phase == "Begin":
        var crouch_in_cover := heat>0 or warning
        worker.get_child(0).pose(0,true,false,crouch_in_cover)
    if walking_out:
        var target := safe
        if worker.position.z < threshold.z - .01:
            target = threshold + Vector3.RIGHT * lane
        elif lane != 0 and worker.position.z < rail.position.z + 1.69:
            target = Vector3(threshold.x+lane,0,rail.position.z+1.7)
        var direction := Vector3(target.x-worker.position.x,0,target.z-worker.position.z)
        worker.velocity = direction.limit_length(1.8*dt)/dt
        worker.move_and_slide()
        if direction.length_squared()>0.001:
            worker.rotation.y = lerp_angle(worker.rotation.y,atan2(-direction.x,-direction.z),minf(dt*8,1))
        walking_out = worker.position.distance_to(safe) > 0.03
        worker.get_child(0).pose(1.8 if walking_out else 0.0)


func on_overrun() -> void:
    pawn.movement_enabled = false

extends "res://architecture_smoke.gd"
## One continuous morning on the normal campaign clock. The observer starts
## upstairs. Only Mira receives movement input. No NPC transforms are set.

var camera: Camera3D
var caption: Label
var observed := {}
var last_body: CharacterBody3D
var last_point := Vector3.ZERO
var walked := 0.0
var descent := 0.0
var stage := ""
var overlay: CanvasLayer
var stills := OS.get_environment("RESIDENT_SHOTS")
var captured := {}

func key(code: Key) -> void:
    # A slow draw can group more than three physics ticks before buffered
    # input is delivered. Give the one keypress a bounded chance to arrive.
    # The caller still checks the exact order or destination.
    var origin: String = game.state.space
    await super.key(code)
    for i in Engine.max_physics_steps_per_frame + 1:
        var crossing: bool = code == KEY_X and game.state.space == origin
        var joining: bool = code == KEY_E and game.state.companion.order != "Following"
        if not crossing and not joining: return
        await physics_frame

func until(seconds: float) -> void:
    for frame in 9000:
        if game.district_elapsed >= seconds or game.population.halted: break
        await physics_frame

func note(label: String) -> void:
    stage = label
    print("t=%.2f  %s  %s" % [game.district_elapsed,game.state.space,label])

func _run() -> void:
    game=preload("res://main.tscn").instantiate()
    root.add_child(game)
    actor=game.yard.pawn
    # Setup an authorized upstairs checkpoint before observation starts.
    check(game._receive(game.bridge.cross_connection("court.entry","court.1",-2720,4540)),"Enter the court")
    check(game._receive(game.bridge.cross_connection("court.stairs","court.2",-2820,3800)),"Enter Oren's floor")
    if OS.get_cmdline_user_args().has("--play-morning"):
        # Begin beside the table with the sliding door and chair in view.
        # Only Mira gets a starting viewpoint. All movement is live from here.
        actor.reset_at(Vector3(-25.2,game.spaces.room.base,44.88))
        actor.rotation.y = -.72
        actor.head.rotation.x = -.20
        return
    camera = Camera3D.new()
    caption = Label.new()
    overlay = CanvasLayer.new()
    game.yard.hud.get_parent().visible = false
    root.add_child(camera)
    camera.fov = 63
    # Keep nearby action prompts on the gameplay cameras, away from the review lens.
    camera.set_cull_mask_value(16, false)
    game.yard.companion.figure.label.layers = 1 << 15
    game.yard.block.workshop.desk_status.layers = 1 << 15
    game.yard.block.workshop.bench_status.layers = 1 << 15
    for resident in game.yard.block.street_residents.values():
        resident.label.layers = 1 << 15
    camera.make_current()
    root.add_child(overlay)
    var plate := PanelContainer.new()
    var paper := StyleBoxFlat.new()
    paper.bg_color = Color("101e21df")
    paper.border_width_left = 4
    paper.border_color = Color("eab977")
    paper.set_content_margin_all(12)
    plate.add_theme_stylebox_override("panel",paper)
    plate.position = Vector2(26,22)
    overlay.add_child(plate)
    plate.add_child(caption)
    caption.add_theme_color_override("font_color",Color("fff1cf"))
    caption.add_theme_font_size_override("font_size",21)
    physics_frame.connect(observe_route)
    note("Workers’ Court    /    Oren Hale")
    await frames(10)
    await walk(-29.15,39.2)
    await until(12.5)
    check(game.spaces.room.doors[0].open,"Oren opened his bedroom door")
    await until(18.5)
    await walk(-28.2,38)
    await cross("court.1")
    note("Morning shift    /    downstairs")
    await until(24.4)
    await walk(-28.2,45)
    await cross("clinic.street")
    note("Crossing the quarter    /    Velin Works")
    await walk(-27.2,47.7)
    await walk(-4.5,47.7)
    await walk(-4.5,35.6)
    await walk(-6.3,34.4)
    await walk(-6.3,21.2)
    await face(-5.9,22.2)
    await key(KEY_E)
    check(game.state.companion.order == "Following","Neri joins Mira")
    note("Canal Clinic    /    Mira and Neri")
    await walk(-2.75,21.2)
    await walk(-2.75,24.9)
    await frames(30)
    await cross("clinic.intake")
    note("Reception    /    Sela Thorn and Ada Kest")
    await walk(0,26.35)
    await frames(215)
    check(game.yard.companion.position.y>39,"Companion followed inside")
    check(game.population.bodies.has(3) and game.population.bodies[3].row.performing, "Officer on duty")
    check(game.population.bodies.has(5) and game.population.bodies[5].row.place=="Waiting", "Ada responds to the shortage")
    await walk(0,27.8)
    await frames(24)
    await cross("clinic.street")
    note("Velin Works    /    approach")
    await walk(-2.75,16)
    await walk(2.42,11.02)
    await frames(28)
    check(game.population.bodies.has(2),"Oren still walking to work after the clinic visit")
    for frame in 1300:
        var arriving = game.population.bodies.get(2)
        if not arriving: break
        await physics_frame
    var entering: Dictionary = JSON.parse_string(game.bridge.inspect_residents()).value.agents[0].activity
    check(entering.position.space=="workshop.office","Oren entered the Works from the street")
    note("Velin Works    /    upstairs to packing")
    await walk(4.2,10.1)
    await frames(20)
    await cross("workshop.office")
    await walk(5.2,14.75)
    check(game.population.bodies.has(6) and game.population.bodies[6].row.performing, "Lev at the shift desk")
    # Let the shot follow actual arrivals, even if an approach takes longer.
    var on_break := false
    var back := false
    var state_before: Dictionary
    for i in 5600:
        if game.district_elapsed > 166: break
        var worker = game.population.bodies.get(2)
        if worker and worker.row.performing:
            if worker.row.place == "Packing" and not on_break and not stage.begins_with("Packing"):
                note("Packing    /    Oren Hale")
            if worker.row.place == "Break" and not on_break:
                note("Rest break    /    batch on hold")
                state_before = JSON.parse_string(game.bridge.inspect_residents()).value.agents[0].activity
                check(state_before.suspended != null and state_before.suspended.progress > 0,"Stored unfinished packing")
                on_break = true
            if on_break and worker.row.place == "Packing" and not back:
                note("Back at the bench    /    finishing the same batch")
                var resumed: Dictionary = JSON.parse_string(game.bridge.inspect_residents()).value.agents[0].activity
                check(resumed.task.progress == state_before.suspended.progress, "Preserved progress through rest")
                back = true
        if back and worker and worker.row.place == "Bed":
            note("Shift finished    /    returning home")
            break
        await physics_frame
    check(on_break and back, "Visible rest and resumed work")
    var inspection: Dictionary=JSON.parse_string(game.bridge.inspect_residents()).value
    var oren: Dictionary=inspection.agents.filter(func(r):return r.id==2)[0].activity
    check(oren.attended and oren.task.place=="Bed","Packing completed before leaving the office")
    check(oren.resumptions==1 and oren.interruptions==1 and oren.failures==0,"One interruption and one resumption")
    await frames(320)
    await walk(6.6,14.1)
    await frames(24)
    await cross("clinic.street")
    await frames(430)
    inspection=JSON.parse_string(game.bridge.inspect_residents()).value
    oren=inspection.agents.filter(func(r):return r.id==2)[0].activity
    check(oren.attended and oren.task.place=="Bed","Work finished, returning to his residence")
    await walk(-2.75,16)
    await walk(-6.3,21.2)
    await walk(-6.3,34.4)
    await walk(-4.5,35.6)
    await walk(-4.5,47.7)
    await walk(-27.2,47.7)
    await walk(-26.36,45.63)
    for frame in 2000:
        var returning = game.population.bodies.get(2)
        if not returning: break
        await physics_frame
    note("Workers’ Court    /    homeward")
    await cross("court.1")
    await frames(425)
    await walk(-28.2,38)
    await frames(24)
    await cross("court.2")
    check(game.yard.companion.position.y>39,"Neri reaches the second floor")
    for frame in 1300:
        var resting = game.population.bodies.get(2)
        if resting and resting.row.performing and resting.row.place=="Bed": break
        await physics_frame
    note("Home    /    rest after work")
    await frames(310)
    print("Oren walked ",walked," m, descent ",descent," m, observed ",observed)
    check(observed.has("Bed"),"Returned to his own upstairs bed")
    check(observed.has("Breakfast") and observed.has("Break") and observed.has("Packing") and walked>95 and descent>2.6,"Full physical movement and contextual activity")
    check(game.population.rejected==0 and game.population.accepted>=43,"Bounded district commands")
    check(game.state.actor==1,"Mira remains controlled")
    var save := OS.get_environment("REVOLUTION_INHABITANTS_SMOKE_SAVE")
    if not save.is_empty():
        check(JSON.parse_string(game.bridge.save_campaign(save)).ok, "Save physical route for independent CLI replay")
    physics_frame.disconnect(observe_route)
    await finish_review()
    game.queue_free()
    await frames(4)
    if not failures: print("Living inhabitants passed")
    quit(1 if failures else 0)

func finish_review() -> void:
    pass

func observe_route() -> void:
    var worker = game.population.bodies.get(2)
    if worker:
        if worker == last_body and worker.visible:
            var delta: float = last_point.distance_to(worker.position)
            walked += delta
            if game.state.space=="court.1":
                descent += maxf(0,last_point.y-worker.position.y)
            if delta>.20:
                check(false,"Discontinuous resident motion t=%.3f %.3f %s -> %s" % [game.district_elapsed,delta,last_point,worker.position])
        last_body = worker if worker.visible else null
        last_point = worker.position
        if worker.row.performing: observed[worker.row.place]=true
    else:
        last_body = null
    if DisplayServer.get_name()=="headless": return
    film(worker)

func shot(from: Vector3, to: Vector3) -> void:
    camera.global_position = from
    camera.look_at(to)
    camera.make_current()

func film(worker) -> void:
    var t: float = game.district_elapsed
    var label := stage
    var lev = game.population.bodies.get(6)
    var at_desk: bool = t >= 73 and t < 79 and lev and lev.row.performing and lev.row.place=="Desk"
    if at_desk: label = "Shift desk    /    Lev Orra"
    if worker and not worker.row.performing:
        if worker.row.place == "Break": label = "Fatigue    /    setting the batch aside"
        if worker.row.place == "Packing" and stage.begins_with("Rest"): label = "Returning to the bench"
    caption.text = "VELIN     /     %02d:%02d       %s" % [int(t)/60,int(t)%60,label]
    var person: Vector3 = worker.position if worker and worker.visible else actor.position
    match game.state.space:
        "court.2":
            if t>150:
                if person.x < -26.92:
                    shot(Vector3(-27.6,41.55,43.72),person+Vector3.UP)
                elif person.x < -23.52:
                    shot(Vector3(-20.46,41.64,40.31),person+Vector3.UP)
                else:
                    shot(Vector3(-25.36,41.55,40.46),person+Vector3.UP)
            elif t<2.1: shot(Vector3(-25.26,41.65,40.5),person+Vector3.UP)
            elif t<3.7: shot(Vector3(-23.56,41.65,44.86),person+Vector3.UP)
            elif t<12.8: shot(Vector3(-25.2,41.56,44.88),person+Vector3.UP*.96)
            elif t<15.2: shot(Vector3(-28.84,41.59,43.25),person+Vector3.UP)
            else: shot(Vector3(-27.36,41.8,42.85),person+Vector3.UP)
        "court.1":
            if t>150:
                if person.z>42: shot(Vector3(-28.78,44.32,39.42),person+Vector3.UP)
                else: shot(Vector3(-27.68,42.52,44.29),person+Vector3.UP)
            else: shot(Vector3(-27.44,42.15,45.55),person+Vector3.UP)
        "clinic.street":
            if t<35 and worker:
                shot(person+Vector3(1.7,1.66,2.4),person+Vector3.UP*1.04)
            elif t<40 and worker:
                shot(person+Vector3(2.35,1.84,1.75),person+Vector3.UP)
            elif t<47:
                shot(actor.position+Vector3(1.8,2.12,-3.15),actor.position+Vector3.UP)
            elif worker and t>110:
                if person.z>44.7:
                    shot(person+Vector3(-.69,1.68,3.06),person+Vector3.UP)
                elif person.x < -12:
                    shot(person+Vector3(2.42,1.71,1.32),person+Vector3.UP)
                elif person.z>25:
                    shot(person+Vector3(-1.81,1.76,2.4),person+Vector3.UP)
                elif person.z>18.8:
                    shot(person+Vector3(1.84,2.68,-2.16),person+Vector3.UP)
                else:
                    shot(person+Vector3(-1.95,1.75,-2.4),person+Vector3.UP)
            elif worker and person.z<13.0:
                shot(Vector3(4.95,2.85,13.64),person+Vector3.UP*1.1)
            elif worker:
                shot(person+Vector3(-1.85,1.84,2.4),person+Vector3.UP)
            else:
                shot(actor.position+Vector3(-1.85,1.84,2.4),actor.position+Vector3.UP)
        "clinic.intake":
            if t < 46.5: shot(Vector3(-1.84,41.75,28.17),Vector3(.32,41.1,24.61))
            elif t < 49: shot(Vector3(-1.47,41.73,25.86),Vector3(-.12,41.3,23.85))
            else: shot(Vector3(3.92,41.63,27.76),Vector3(1.32,41.03,25.3))
        "workshop.office":
            if at_desk:
                shot(Vector3(8.23,41.74,11.67),Vector3(6.51,41.28,10.67))
            elif worker:
                if worker.row.place == "Break":
                    shot(Vector3(6.7,41.43,17.36),person+Vector3.UP*.98)
                elif worker.row.place=="Bed":
                    shot(Vector3(7.98,41.66,11.86),person+Vector3.UP)
                elif worker.row.performing and ((t>=88 and t<94) or (t>=123 and t<132)):
                    shot(Vector3(7.74,41.69,19.5),Vector3(8.61,41.295,18.16))
                else:
                    var close := .5 + .5 * cos(t * .29)
                    shot(Vector3(6.54+close*.59,41.66,19.43),person+Vector3(0,1.15,.28))
            else:
                shot(Vector3(8.9,41.67,16.3),Vector3(6.6,40.65,14))
    if stills.is_empty(): return
    for moment in [1,3,8,14,21,23,31,34,37,42,46,48,49,54,58,60,62,63,64,65,66,68,71,74,76,77,80,83,87,89,93,97,100,107,115,120,128,135,143,149,153,156,158,160,165,170,175,180,185,190,195,199,203,205,207,209,211,212,214,217,220,222,225,228]:
        if t>=moment and not captured.has(moment):
            captured[moment]=true
            photo.call_deferred(str(moment))

func photo(label: String) -> void:
    await RenderingServer.frame_post_draw
    check(root.get_texture().get_image().save_jpg(stills+label+".jpg",.95)==OK,"Save "+label)

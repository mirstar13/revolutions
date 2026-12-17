extends "res://incident_smoke.gd"
## Matched stills with the campaign HUD and pawn, including a real V7 pending save.
var directory := OS.get_environment("SHOTS")
var source := OS.get_environment("VELIN_AFTERMATH_DIR")

func photo(label: String) -> void:
    await frames(5)
    await RenderingServer.frame_post_draw
    check(root.get_texture().get_image().save_jpg(directory.path_join(label+".jpg"),.95)==OK,label)
    print(label, " ", game.state.space, " ", pawn.position)

func view(label: String, at: Vector3, target: Vector3) -> void:
    pawn.reset_at(at)
    await frames(4)
    await aim(target)
    await photo(label)

func enter(at: Vector3, space: String) -> void:
    pawn.reset_at(at)
    await frames(5)
    await key(KEY_X)
    check(game.state.space==space, "Cross to "+space)
    await frames(41)

func _run() -> void:
    game = launch.instantiate()
    root.add_child(game)
    await frames(10)
    pawn = game.yard.pawn
    session = game.bridge
    print("Capture ",root.size," ",RenderingServer.get_video_adapter_name()," ",AudioServer.get_driver_name())
    check(DirAccess.make_dir_recursive_absolute(directory)==OK, "Set SHOTS to an absolute directory")
    if OS.get_cmdline_user_args().has("--hall"):
        await hall()
        await finish()
        return
    if OS.get_cmdline_user_args().has("--services"):
        await services()
        await finish()
        return
    await view("exit", Vector3(0,0,3.8), Vector3(0,2.1,13))
    await view("street",Vector3(-1,0,11.3),Vector3(-.6,2.7,26))
    await view("clinic",Vector3(-2,0,18.6),Vector3(-1,2.6,26))
    await enter(Vector3(-2.75,0,24.9),"clinic.intake")
    await photo("reception")
    await key(KEY_X)
    await frames(43)
    await view("works",Vector3(1,0,16.9),Vector3(6,2.7,8))
    await enter(Vector3(4.2,0,10.1),"workshop.office")
    await photo("counter")
    await view("packing",Vector3(7.5,40,15.87),Vector3(8.6,41.49,18.8))
    await enter(Vector3(6.6,40,14.1),"clinic.street")
    await view("plaza",Vector3(-3.3,0,38.8),Vector3(0,2.7,50))
    await frames(41)
    await view("court",Vector3(-20,0,50.2),Vector3(-27,2.95,44))
    await enter(Vector3(-27.2,0,45.4),"court.1")
    await photo("stairs")
    await view("kitchen",Vector3(-26.1,40,42.22),Vector3(-22,41.34,44))
    await enter(Vector3(-28.2,40,44.08),"clinic.street")
    pawn.reset_at(Vector3(20,0,47.5))
    await frames(43)
    await view("quay",Vector3(20,0,47.5),Vector3(33,1.68,44))
    await view("salt",Vector3(30.8,0,47.5),Vector3(33,1.85,41.47))
    await view("canal",Vector3(24.55,0,43.04),Vector3(22.7,.58,37))
    await enter(Vector3(33,0,42.5),"salt.house")
    await photo("slip")
    await key(KEY_V)
    await photo("slip-chase")
    await key(KEY_V)
    await view("out",Vector3(1,40,0),Vector3(0,41.8,9))
    await hall()
    await finish()

func hall() -> void:
    var detailed := OS.get_cmdline_user_args().has("--hall")
    for stage in ["pending","corroborated"]:
        check(game._receive(session.load_campaign(source.path_join("incident-"+stage+".db")),false,true), "Load "+stage)
        await frames(45)
        for third in ([false, true] if detailed else [false]):
            var label: String = stage + ("-third" if third else "")
            if pawn.third_person != third: await key(KEY_V)
            await view(label+"-approach",Vector3(.1,0,44.5),Vector3(0,2.2,49))
            await view(label+"-hall",Vector3(0,0,47.96),Vector3(0,1.78,49))
            await key(KEY_F)
            check(game.yard.console_focused,"Focus "+label)
            await photo(label+"-reader")
            if detailed:
                await key(KEY_DOWN)
                await photo(label+("-account" if stage=="pending" else "-support"))
                await key(KEY_UP)
            if third:
                for i in 4: await key(KEY_EQUAL)
                await photo(label+"-reader-large")
                for i in 4: await key(KEY_MINUS)
            await key(KEY_ESCAPE)
            await key(KEY_TAB)
            await photo(label+"-journal")
            if third:
                for i in 8: await key(KEY_EQUAL)
                await photo(label+"-journal-large")
                for i in 8: await key(KEY_MINUS)
            await key(KEY_TAB)
            check(pawn.third_person==third and pawn.movement_enabled,"Restored "+label)

func use(x: float, z: float) -> void:
    pawn.reset_at(Vector3(x,0,z))
    await frames(6)
    await key(KEY_E)
    await frames(6)

func pump(mode: String) -> void:
    check(game.state.waterfront.mode == mode, "Pump "+mode)
    pawn.reset_at(Vector3(37.3,0,45.55))
    await frames(48 if mode != "Standby" else 190)
    await aim(Vector3(37.3,1.36,48.5))
    await photo(mode.to_lower())

func services() -> void:
    out = ""
    checkpoint("initial")
    await pump("Offline")
    await use(24.4,52.15)
    await use(35.6,52.15)
    await use(37.3,46.7)
    await pump("Standby")
    await restore("initial")
    await use(22.9,44.9)
    check(game.state.waterfront.carrying_spare, "Collected spare")
    await use(37.3,46.7)
    check(game.state.waterfront.mode=="Full","Installed spare")
    checkpoint("running")
    await restore("running")
    await pump("Full")
    await use(6.6,10.1)
    await use(8.9,17.45)
    await use(6.6,10.1)
    await use(-23,51.05)
    await key(KEY_ENTER)
    check(game.state.quarter.own_vote=="WorkshopLamps","Lamp ballot")
    pawn.reset_at(Vector3(-26.6,0,47.25))
    await frames(190)
    await aim(Vector3(-26.6,1.97,52))
    await photo("unfunded")
    check(game._receive(session.advance_days(int(game.state.quarter.closes_day-game.state.tick))),"Settle assembly")
    check(game.yard.block.quarter.lamps.visible,"Installed")
    await photo("funded")

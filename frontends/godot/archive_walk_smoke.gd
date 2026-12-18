extends "res://seamless_smoke.gd"
## Load original content in the same running client, then return to the
## saved walking campaign. No archived interactions are used for v8.

func _run() -> void:
    await start()
    await walk(0,11)
    await walk(-2.75,24.9,true)
    await key(KEY_E)
    await frames(30)
    await walk(-2.75,27.38)
    check(spaces==["clinic.intake"],"Walked into v8")
    measured=false
    await key(KEY_TAB)
    var path := ProjectSettings.globalize_path("user://switch-%d.db"%OS.get_process_id())
    check(game.save_to(path),"Save inside version 8")
    for archive in OS.get_cmdline_user_args():
        if not archive.ends_with(".db"): continue
        check(game.load_from(archive),"Read "+archive+" "+game.status.text)
        if failures: quit(1);return
        check(game.spaces.walk==null and not game.yard.connected,"Loaded the original layout")
        print("ARCHIVE ",archive," version=",game.state.get("campaign",{}).get("version")," floor=",game.state.get("space"))
        await key(KEY_TAB)
        await frames(8)
        check(game.yard.pawn.is_on_floor(),"Archived ground supported")
        await key(KEY_TAB)
        check(game.load_from(path),"Walking save after historical content")
        check(game.state.space=="clinic.intake" and game.spaces.walk!=null and actor.position.y<.1,"Connected intake restored")
        check(game.spaces.walk.rooms["clinic.intake"].doors.front().open,"Open doorway restored")
    await key(KEY_TAB)
    await frames(12)
    DirAccess.remove_absolute(path)
    spaces.clear()
    begin_measurement()
    await walk(-2.75,24.63)
    check(spaces==["clinic.street"],"Seamless return after archive")
    await finish("archives")

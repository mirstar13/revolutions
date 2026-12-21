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
    var mira = actor.body_mesh
    var wardrobe = preload("res://wardrobe.gd")
    check(mira.mira and mira.appearance == game.state.appearances["1"],"Mira uses the original recipe")
    var other: Dictionary = game.state.duplicate()
    other.actor = 2
    check(not game.is_mira(other),"A different actor cannot acquire Mira's cut")
    var control = preload("res://district_figure.gd").new()
    control.local_player = true
    check(control.dress(mira.appearance),"Control with identical clothing")
    root.add_child(control)
    var rig = mira.skeleton
    var previous_count := 100000
    for level in [0,1,2]:
        mira.set_detail(level)
        control.set_detail(level)
        var suffix := "" if level == 0 else "Level"+str(level)
        var count := 0
        for slot in mira.slots:
            var piece: MeshInstance3D = mira.slots[slot]
            var original: MeshInstance3D = control.slots[slot]
            check(original.mesh == wardrobe.parts[slot+suffix][0],"Control mesh "+slot)
            check(original.layers == piece.layers,"Unchanged first-person visibility "+slot)
            var shared: bool = slot in ["HandLBase","HandRBase","FootwearBase"]
            var bank: Dictionary = wardrobe.parts if shared else wardrobe.mira_parts
            check(piece.mesh == bank[slot+suffix][0] and piece.skin == bank[slot+suffix][1],"Mira cut "+slot)
            check(piece.material_override != original.material_override,"Isolated paint "+slot)
            count += piece.mesh.surface_get_array_index_len(0)/3
        check(count<previous_count and count>1000 and mira.skeleton==rig,"Detail on one rig")
        previous_count=count
    mira.set_detail(0)
    mira.set_grasp(.7)
    check(mira.hands.size()==2,"Both hands restored")
    for hand in mira.hands:
        check(is_equal_approx(hand.get_blend_shape_value(hand.find_blend_shape_by_name("Grip")),.7),"Grip restored")
    mira.set_grasp(0)
    control.free()
    var jacket = mira.slots.WillowDockJacket.mesh
    check(game.load_from(path),"Round-trip v8 Mira")
    check(actor.body_mesh.slots.WillowDockJacket.mesh==jacket,"Mira cut survived load")
    for archive in OS.get_cmdline_user_args():
        if not archive.ends_with(".db"): continue
        check(game.load_from(archive),"Read "+archive+" "+game.status.text)
        if failures: quit(1);return
        check(game.spaces.walk==null and not game.yard.connected,"Loaded the original layout")
        check(not actor.body_mesh.mira and actor.body_mesh.slots.WillowDockJacket.mesh == wardrobe.parts["WillowDockJacket"][0],"Historical Mira")
        print("ARCHIVE ",archive," version=",game.state.get("campaign",{}).get("version")," floor=",game.state.get("space"))
        await key(KEY_TAB)
        await frames(8)
        check(game.yard.pawn.is_on_floor(),"Archived ground supported")
        await key(KEY_TAB)
        check(game.load_from(path),"Walking save after historical content")
        check(actor.body_mesh.mira and actor.body_mesh.slots.WillowDockJacket.mesh == jacket,"Mira restored")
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

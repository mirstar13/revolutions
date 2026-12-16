extends "res://workshop_smoke.gd"

const Wardrobe = preload("res://wardrobe.gd")

func check_sections(actor, level: int) -> void:
    var suffix := "" if level == 0 else "Level"+str(level)
    var seen := {}
    for node: MeshInstance3D in actor.slots.values():
        var fittings: PackedStringArray = node.get_meta("fittings")
        var count := 0
        for key in fittings:
            check(not seen.has(key),"Unique fitting")
            seen[key] = true
            var pair: Array = Wardrobe.parts[key+suffix]
            check(pair[1] == node.skin,"Shared bind poses")
            count += pair[0].surface_get_array_index_len(0)
        check(node.mesh == Wardrobe.combined(fittings,suffix),"Reused assembly")
        check(node.mesh.surface_get_array_index_len(0) == count,"All indices preserved")
    check(seen.size() >= 11 and actor.slots.size() <= 5, "Three atlases and two hands")
    if level == 0:
        actor.set_grasp(.61)
        check(actor.hands.size() == 2, "Both grip morphs remain")
        for hand in actor.hands:
            check(is_equal_approx(hand.get_blend_shape_value(0),.61), "Independent grip")

func _run() -> void:
    var scene = preload("res://main.tscn").instantiate()
    root.add_child(scene)
    await frames(6)
    var pawn = scene.yard.pawn
    var mira = pawn.body_mesh
    var specs: Dictionary = scene.state.appearances
    var block = scene.yard.block
    var neri = scene.yard.companion.figure.figure
    var sela = scene.population.bodies[3].actions
    var ada = scene.population.bodies[5].actions
    check(sela.file.mesh == ada.file.mesh and sela.package.mesh == ada.package.mesh, "Shared work props")
    check(sela.file != ada.file and sela.package != ada.package, "Independent prop motion")
    check(sela.file.mesh.get_surface_count()==1 and sela.file.mesh.get_faces().size()==5*36, "One complete file")
    check(sela.package.mesh.get_surface_count()==1 and sela.package.mesh.get_faces().size()==3*36, "One complete carton")
    check(sela.file.mesh.surface_get_material(0) == sela.package.mesh.surface_get_material(0), "Shared coloured material")
    check(mira.appearance == specs["1"] and mira.appearance.hair=="Bob","Mira at startup")
    check(neri.appearance == specs["7"] and neri.appearance.outer=="Smock","Neri at her post")
    var bad: Dictionary = specs["7"].duplicate()
    bad.accessory = "Waist"
    check(not neri.dress(bad) and neri.appearance==specs["7"],"No concealed belt under smock")
    bad = specs["4"].duplicate()
    bad.lower = "Denim"
    check(not mira.dress(bad) and mira.appearance==specs["1"],"Mismatched bib rejected atomically")
    var rig = mira.skeleton
    check(mira.slots.WillowDockJacket.layers == 1, "Closed torso in first person")
    check(pawn.eyes.is_current() and mira.visible and mira.slots.Heart.layers == 2,"First person body and mask")
    await key(KEY_V)
    check(pawn.chase.is_current() and mira.skeleton==rig and mira.appearance==specs["1"],"Mira perspective continuity")
    for id in block.street_residents:
        var actor = block.street_residents[id].figure
        var skeleton = actor.skeleton
        var count := 100000
        for level in 3:
            actor.set_detail(level)
            check_sections(actor,level)
            var triangles := 0
            for node: MeshInstance3D in actor.slots.values():
                check(node.skin!=null and node.material_override.albedo_texture!=null,"Bound slot")
                triangles += node.mesh.surface_get_array_index_len(0)/3
            check(triangles<count and triangles>1000,"Decreasing detail")
            count = triangles
            check(skeleton==actor.skeleton and actor.appearance==specs[str(id)] and skeleton.get_bone_count()==21,"LOD preserves identity")
            for action in ["Idle","Walk","Run","Sidestep","Carry","Crouch","RiseProne"]:
                actor.animator.play(action)
                actor.animator.advance(.2)
                check(skeleton.get_bone_global_pose(skeleton.find_bone("Head")).is_finite(),"Valid pose")
        actor.update_distance(12)
        check(actor.detail==2,"Far hysteresis")
        actor.update_distance(10)
        actor.update_distance(5)
        check(actor.detail==1,"Near hysteresis")
    block.update_neighborhood({})
    await process_frame
    check(block.street_residents.is_empty(),"Representations released")
    block.update_neighborhood(scene.state.neighborhood,specs)
    check(block.street_residents[4].figure.appearance==specs["4"],"Ivo restored")
    pawn.begin_fall()
    await frames(200)
    check(pawn.fall_time==0 and mira.skeleton==rig and mira.appearance==specs["1"],"Recovery on fitted body")
    scene.queue_free()
    await process_frame
    if not failures: print("Population passed")
    quit(1 if failures else 0)

extends "res://workshop_smoke.gd"
## Freeze the street to compare shadow ranges and section costs on the same frame.
## Independent diagnostics only. The architecture workload remains unchanged.

var game

func draw(label: String) -> void:
    for frame in 4: await RenderingServer.frame_post_draw
    print(label, " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
        " primitives=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))

func _run() -> void:
    game = preload("res://main.tscn").instantiate()
    root.add_child(game)
    await frames(24)
    var yard = game.yard
    yard.hud.get_parent().visible = false
    var pawn = yard.pawn
    pawn.reset_at(Vector3(-2,0,15))
    pawn.rotation.y = PI
    pawn.eyes.make_current()
    await key(KEY_V)
    await frames(125)
    game.process_mode = Node.PROCESS_MODE_DISABLED
    await draw("default")
    var sun = yard.atmosphere.sunlight
    var shots := OS.get_environment("SHOTS")
    for range_m in [28,24,22,18,14]:
        sun.directional_shadow_max_distance = range_m
        await draw("shadow range "+str(range_m))
        if not shots.is_empty():
            var name := shots.path_join("shadow-%d.jpg" % range_m)
            check(root.get_texture().get_image().save_jpg(name,.96)==OK,name)
    sun.directional_shadow_max_distance = 24
    sun.shadow_enabled = false
    await draw("no shadow")
    sun.shadow_enabled = true
    await draw("24 m section baseline")
    var block = yard.block
    for item in [game.spaces.street,yard.industrial,block,block.quay,block.quarter,block.plaza,block.workshop,yard.encounter]:
        if item == null or not item.visible: continue
        item.visible = false
        await draw("minus "+str(item.get_script().resource_path))
        item.visible = true
    for item in block.street_residents.values(): item.visible = false
    await draw("minus street walkers")
    game.queue_free()
    await process_frame
    quit(1 if failures else 0)

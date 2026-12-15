extends "res://workshop_smoke.gd"
## Fixed-step camera review of the ordinary campaign. No special characters.
var output := OS.get_environment("PEOPLE")

func shot(label: String) -> void:
    await RenderingServer.frame_post_draw
    check(root.get_texture().get_image().save_png(output+label+".png")==OK,label)

func _run() -> void:
    var scene = preload("res://main.tscn").instantiate()
    root.add_child(scene)
    await frames(4)
    var pawn = scene.yard.pawn
    pawn.rotation.y = PI
    pawn.set_third_person(true)
    await frames(24)
    await move_axis_facing(pawn,13.8)
    await shot("third")
    for frame in 38:
        pawn.rotation.y+=.038
        await physics_frame
    await frames(15)
    await shot("workshop")
    for frame in 45:
        pawn.rotation.y-=.039
        await physics_frame
    pawn.set_third_person(false)
    for frame in 20:
        pawn.head.rotation.x-=.06
        await physics_frame
    await shot("first")
    for frame in 20:
        pawn.head.rotation.x+=.06
        await physics_frame
    pawn.rotation.y=PI
    await move_axis_facing(pawn,19.5)
    for frame in 39:
        pawn.rotation.y-=.03
        await physics_frame
    Input.action_press("yard_forward")
    await frames(47)
    Input.action_release("yard_forward")
    await frames(12)
    await shot("clinic")
    var path := ProjectSettings.globalize_path("user://population-%s.db"%OS.get_process_id())
    var saved: Dictionary = JSON.parse_string(scene.bridge.save_campaign(path))
    check(saved.ok,"Save district")
    var view := Camera3D.new()
    scene.add_child(view)
    view.position = Vector3(-5.65,1.53,20.86)
    view.fov = 49
    view.look_at(Vector3(-5.9,1.33,22.20))
    view.make_current()
    await frames(8)
    await shot("neri")
    check(scene._receive(scene.bridge.load_campaign(path),false,true),"Reload district")
    view.make_current()
    await frames(10)
    await shot("reload")
    DirAccess.remove_absolute(path)
    scene.queue_free()
    await process_frame
    quit(1 if failures else 0)

func move_axis_facing(pawn: CharacterBody3D, target: float) -> void:
    Input.action_press("yard_forward")
    for frame in 150:
        if pawn.position.z>=target-.18: break
        await physics_frame
    Input.action_release("yard_forward")
    await frames(8)
    check(absf(pawn.position.z-target)<.4,"Street walk")

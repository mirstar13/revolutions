extends SceneTree
## Exercise the same pawn at standing and crouched clearance and through a fall.
const Pawn = preload("res://yard_pawn.gd")
var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func frames(count: int) -> void:
    for frame in count:
        await physics_frame

func check(result: bool, message: String) -> void:
    if not result:
        failures += 1
        push_error(message)

func slab(parent: Node3D, at: Vector3, size: Vector3) -> void:
    var body := StaticBody3D.new()
    var box := BoxShape3D.new()
    box.size = size
    var collision := CollisionShape3D.new()
    collision.shape = box
    body.add_child(collision)
    parent.add_child(body)
    body.position = at

func capture(pawn: Pawn, name: String) -> void:
    var prefix := OS.get_environment("REVOLUTION_MOTION_CAPTURE_PREFIX")
    if prefix.is_empty() or DisplayServer.get_name() == "headless":
        return
    var camera := Camera3D.new()
    pawn.get_parent().add_child(camera)
    camera.global_position = pawn.position + Vector3(2.2, 1.60, -2.5)
    camera.look_at(pawn.position + Vector3.UP * 0.8)
    camera.make_current()
    await RenderingServer.frame_post_draw
    check(root.get_texture().get_image().save_png(prefix + "-" + name + ".png") == OK, "Save motion evidence")
    camera.queue_free()
    pawn.set_third_person(pawn.third_person)

func _run() -> void:
    var world := Node3D.new()
    root.add_child(world)
    if DisplayServer.get_name() != "headless":
        var facility := preload("res://foundry/facility.gd").new()
        world.add_child(facility)
        facility.build()
        facility.batch_static_geometry()
    slab(world, Vector3.DOWN * 0.25, Vector3(30, 0.5, 30))
    slab(world, Vector3(3, 1.53, 0), Vector3(2, 0.20, 2))
    var pawn := Pawn.new()
    pawn.full_body_first_person = true
    world.add_child(pawn)
    await frames(6)
    Input.action_press(&"yard_crouch")
    await frames(12)
    check(pawn.crouched and pawn.body_mesh.motion == &"Crouch", "Shared pawn crouches and plays its low pose")
    await capture(pawn, "crouch")
    pawn.reset_at(Vector3(3, 0.01, 0))
    Input.action_release(&"yard_crouch")
    await frames(10)
    check(pawn.crouched, "Low ceiling prevents standing")
    pawn.set_third_person(true)
    pawn.reset_at(Vector3(0, 0.01, 0))
    await frames(12)
    check(not pawn.crouched and pawn.head.position.y > 1.55, "Clear ceiling restores standing height")
    Input.action_press(&"yard_forward")
    Input.action_press(&"yard_run")
    await frames(26)
    check(pawn.body_mesh.motion == &"Run", "Sprint selects the distinct run clip")
    await capture(pawn, "run")
    Input.action_release(&"yard_forward")
    Input.action_release(&"yard_run")
    var rig := pawn.body_mesh.skeleton
    pawn.reset_at(Vector3(0, 4.0, 0))
    await frames(55)
    check(pawn.fall_time > 0.0 and pawn.body_mesh.simulator.is_simulating_physics(), "Hard landing starts physical bones")
    await frames(30)
    var head_bone := pawn.body_mesh.simulator.get_node("Physical_Head") as PhysicalBone3D
    check(head_bone.get_bone_id() == rig.find_bone("Head") and head_bone.global_position.y < 1.15, "Physical head joint drops toward the floor")
    await capture(pawn, "fall")
    await frames(100)
    check(pawn.fall_time == 0.0 and not pawn.body_mesh.simulator.is_simulating_physics() and rig == pawn.body_mesh.skeleton, "Recovery preserves the original rig")
    pawn.body_mesh.set_appearance(1)
    await capture(pawn, "service-cap")
    if OS.has_environment("REVOLUTION_MOTION_BENCHMARK") and DisplayServer.get_name() != "headless":
        for frame in 40:
            await RenderingServer.frame_post_draw
        var started := Time.get_ticks_usec()
        for frame in 120:
            await RenderingServer.frame_post_draw
        print("Standing third person at hall entrance: %.2f ms per draw, %d draw calls" % [
            (Time.get_ticks_usec() - started) / 120000.0,
            Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
        ])
    print("Physical motion suite finished with %d failures" % failures)
    quit(1 if failures else 0)

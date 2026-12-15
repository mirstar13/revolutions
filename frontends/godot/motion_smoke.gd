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
    if name in ["induction-hoop", "prism"]:
        camera.global_position = pawn.position + Vector3(1.05, 1.48, -1.05)
        camera.look_at(pawn.position + Vector3.UP * 1.28)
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
    var saw_rise := false
    for frame in 190:
        await physics_frame
        saw_rise = saw_rise or pawn.body_mesh.motion in [&"RiseProne", &"RiseSupine"]
    check(saw_rise, "Ground recovery blends an authored rising pose into the same rig")
    check(pawn.fall_time == 0.0 and not pawn.body_mesh.simulator.is_simulating_physics() and rig == pawn.body_mesh.skeleton, "Recovery preserves the original rig")
    var falls: Array[StringName] = []
    for push: Vector3 in [Vector3.BACK, Vector3.FORWARD]:
        pawn.reset_at(Vector3(-3.0, 0.02, 6.5))
        await frames(25)
        pawn.begin_fall(push)
        var finished := false
        for tick in 230:
            await physics_frame
            if pawn.body_mesh.recovering and not finished:
                var physical := pawn.body_mesh.simulator
                check(physical.chest.get_child(0).shape is BoxShape3D and physical.head.get_child(0).shape is CapsuleShape3D, "Torso and head have anatomical colliders")
                check(physical.get_node("Physical_Shin_L").joint_type == PhysicalBone3D.JOINT_TYPE_HINGE, "Knees have limited hinge joints")
                check(pawn.body_mesh.rise_clip == physical.recovery_pose(), "Recovery choice matches measured chest orientation")
                falls.append(pawn.body_mesh.rise_clip)
                await capture(pawn, str(pawn.body_mesh.rise_clip))
                finished = true
            if pawn.fall_time == 0:
                break
        check(finished and pawn.fall_time == 0 and pawn.body_mesh.skeleton == rig, "Both landings recover on the original skeleton")
    check(falls.has(&"RiseProne") and falls.has(&"RiseSupine"), "Opposite falls exercise prone and supine recoveries")
    pawn.body_mesh.set_appearance(1)
    await capture(pawn, "service-cap")
    var feedback := preload("res://foundry/arcade_feedback.gd").new()
    world.add_child(feedback)
    pawn.body_mesh.set_appearance(2)
    feedback.equip(pawn)
    feedback.mount_receiver(pawn)
    await frames(8)
    check(feedback.hand.get_parent() == rig and feedback.receiver.get_parent() == rig and pawn.body_mesh.motion == &"SignalReady", "Signal equipment attaches to the existing posed rig")
    pawn.set_third_person(false)
    await frames(12)
    var loop := feedback.hand.get_child(0).find_child("Loop housing", true, false) as Node3D
    check(loop != null and pawn.eyes.is_position_in_frustum(loop.global_position), "First-person eye can see the same equipped hoop")
    var prefix := OS.get_environment("REVOLUTION_MOTION_CAPTURE_PREFIX")
    if not prefix.is_empty() and DisplayServer.get_name() != "headless":
        await RenderingServer.frame_post_draw
        check(root.get_texture().get_image().save_png(prefix + "-hoop-first-person.png") == OK, "Save first-person hoop")
    pawn.set_third_person(true)
    var origin := feedback.hand.global_position
    var endpoint := pawn.to_global(Vector3(0.7, 1.15, -0.75))
    feedback.pulse(origin, endpoint)
    await frames(3)
    check(pawn.body_mesh.motion == &"SignalPulse" and feedback.ring.visible and feedback.caption.visible, "Signal gesture, traveling ring and caption accompany a pulse")
    await capture(pawn, "induction-hoop")
    feedback.set_pattern(&"Prism")
    feedback.cell_status(2, 3)
    check(feedback.hand.get_parent() == rig and feedback.cell_label.text == "2/3" and feedback.ring.mesh is PrismMesh, "Prism paddle and numbered cells use the shared rig")
    feedback.set_reduced_effects(true)
    feedback.pulse(origin, endpoint, true)
    check(not feedback.ring.visible and feedback.caption.text == "Returned", "Reduced effects keep the outcome caption without moving rings")
    await capture(pawn, "prism")
    feedback.unequip()
    await frames(60)
    check(not feedback.caption.visible and not pawn.body_mesh.signal_equipped, "Equipment and timed captions clear")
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

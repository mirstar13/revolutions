extends SceneTree
## Render-only performance harness. All presets share camera, resolution and warmup.
const Facility = preload("res://foundry/facility.gd")
const Foundry = preload("res://foundry/foundry_01.gd")
const Figure = preload("res://district_figure.gd")
const DRAWS := 120
const WARMUP := 40

func _initialize() -> void:
    call_deferred("_run")

func distribution(values: Array[float]) -> Dictionary:
    values.sort()
    var middle := (values[(values.size() - 1) / 2] + values[values.size() / 2]) * 0.5
    return {"median": middle, "p95": values[ceili(0.95 * values.size()) - 1]}

func _run() -> void:
    if DisplayServer.get_name() == "headless":
        push_error("Use a rendered display for the preset benchmark")
        quit(1)
        return
    var names := OS.get_cmdline_user_args()
    if names.is_empty():
        names = PackedStringArray(["empty", "ordinary", "encounter", "crowd24", "crowd64"])
    for preset in names:
        if preset not in ["empty", "ordinary", "encounter", "crowd24", "crowd64"]:
            push_error("Unknown benchmark preset " + preset)
            quit(1)
            return
        await measure(preset)
    quit(0)

func measure(preset: String) -> void:
    var scene := Node3D.new()
    root.add_child(scene)
    var foundry: Foundry
    var population := 0
    if preset == "empty":
        RenderingServer.directional_shadow_atlas_set_size(1024, true)
        var facility := Facility.new()
        scene.add_child(facility)
        facility.build()
        facility.batch_static_geometry()
    else:
        foundry = preload("res://foundry/foundry_01.tscn").instantiate()
        scene.add_child(foundry)
        var incident: Dictionary = foundry.state.encounters[0].definition
        for row: Dictionary in foundry.state.encounters:
            if row.definition.has("signal"):
                incident = row.definition
                break
        foundry.pawn.reset_at(Vector3(incident.desk.x * 0.01, 0.02, incident.desk.z * 0.01))
        if preset == "encounter":
            if not foundry._receive(foundry.bridge.use_encounter(incident.id, "Begin", incident.desk.x, incident.desk.z)):
                push_error("Encounter preset failed to initialize")
                quit(1)
                return
        if preset.begins_with("crowd"):
            population = int(preset.trim_prefix("crowd"))
            for index in population:
                var rig := Figure.new()
                scene.add_child(rig)
                rig.position = Vector3((index % 8 - 3.5) * 1.12, 0.02, 2.8 + floori(index / 8.0) * 0.9)
                rig.set_appearance(index)
                rig.set_workwear(index % 3 == 0, index % 4 == 0)
                rig.pose(1.0 if index % 2 == 0 else 0.0)
    if OS.has_environment("REVOLUTION_BENCH_NO_SUN_SHADOWS"):
        for light in scene.find_children("*", "DirectionalLight3D", true, false):
            light.shadow_enabled = false
    var camera := Camera3D.new()
    scene.add_child(camera)
    camera.position = Vector3(0, 3.1, 15.6)
    camera.look_at(Vector3(0, 1.0, 4.4))
    camera.make_current()
    RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
    for frame in WARMUP:
        await RenderingServer.frame_post_draw
    var render_cpu_ms: Array[float] = []
    var frame_ms: Array[float] = []
    var physics_ms: Array[float] = []
    var gpu_ms: Array[float] = []
    var previous := Time.get_ticks_usec()
    for frame in DRAWS:
        await RenderingServer.frame_post_draw
        var now := Time.get_ticks_usec()
        frame_ms.append((now - previous) / 1000.0)
        previous = now
        physics_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
        var render_cpu := RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
        if render_cpu > 0:
            render_cpu_ms.append(render_cpu)
        var gpu := RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
        if gpu > 0.0:
            gpu_ms.append(gpu)
    var actors := 0
    if foundry != null:
        for worker in foundry.crew.workers.values():
            if is_instance_valid(worker.body):
                actors += 1
    print("RENDER_PRESET ", JSON.stringify({
        "preset": preset, "draws": DRAWS, "warmup": WARMUP, "window": str(DisplayServer.window_get_size()),
        "cpu": OS.get_processor_name(), "renderer": RenderingServer.get_video_adapter_name(),
        "frame_ms": distribution(frame_ms), "physics_ms": distribution(physics_ms),
        "render_cpu_ms": distribution(render_cpu_ms) if not render_cpu_ms.is_empty() else null,
        "sun_shadows": not OS.has_environment("REVOLUTION_BENCH_NO_SUN_SHADOWS"),
        "gpu_ms": distribution(gpu_ms) if not gpu_ms.is_empty() else null,
        "draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
        "active_physics_bodies": Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
        "active_npcs": actors, "extra_animated_rigs": population,
        "static_memory_mib": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
        "video_memory_mib": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
    }))
    var capture_prefix := OS.get_environment("REVOLUTION_BENCH_CAPTURE")
    if not capture_prefix.is_empty():
        root.get_texture().get_image().save_png(capture_prefix + "-" + preset + ".png")
    scene.queue_free()
    await process_frame
    await process_frame

extends Node3D
## Short-lived discharge rings. Four voices bound the visual and audio workload.
const Tone := preload("res://assets/foundry/shield_return.wav")
const LIFE := 0.42
var rings: Array[MeshInstance3D]
var voices: Array[AudioStreamPlayer3D]
var ages: Array[float]
var cursor := 0
var reduced := false
var shake := false
var gain_db := -12.0
var shaking_camera: Camera3D
var motion_left := 0.0

func _ready() -> void:
    var geometry := TorusMesh.new()
    geometry.inner_radius = 0.86
    geometry.outer_radius = 1.0
    geometry.rings = 24
    geometry.ring_segments = 5
    var enamel := StandardMaterial3D.new()
    enamel.albedo_color = Color("#d4a671")
    enamel.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    geometry.material = enamel
    for slot in 4:
        var ring := MeshInstance3D.new()
        ring.mesh = geometry
        ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        ring.hide()
        add_child(ring)
        rings.append(ring)
        var voice := AudioStreamPlayer3D.new()
        voice.stream = Tone
        voice.max_distance = 15
        voice.unit_size = 2
        add_child(voice)
        voices.append(voice)
        ages.append(LIFE)

func discharge(at: Vector3, loose: Array, camera: Camera3D) -> void:
    var index := cursor
    cursor = (cursor + 1) % rings.size()
    ages[index] = 0.0
    var ring := rings[index]
    ring.global_position = at
    ring.scale = Vector3.ONE * 0.18
    ring.visible = not reduced
    voices[index].global_position = at
    voices[index].pitch_scale = 0.65
    voices[index].volume_db = gain_db
    if gain_db > -70 and AudioServer.get_driver_name() != "Dummy":
        voices[index].play()
    if shake and not reduced and camera != null and camera.global_position.distance_to(at) < 4.0:
        _clear_camera()
        shaking_camera = camera
        motion_left = 0.18
    for entry in loose:
        var body := entry as RigidBody3D
        if body == null or body.freeze:
            continue
        var offset := body.global_position - at
        if offset.length() >= 2.4:
            continue
        var ray := PhysicsRayQueryParameters3D.create(at, body.global_position, 1)
        if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
            body.apply_central_impulse((offset.normalized() + Vector3.UP * 0.3) * minf(body.mass, 3.0))

func _clear_camera() -> void:
    if is_instance_valid(shaking_camera):
        shaking_camera.h_offset = 0
    shaking_camera = null

func _exit_tree() -> void:
    _clear_camera()
    for voice in voices:
        voice.stop()
        voice.stream = null

func _process(delta: float) -> void:
    for i in ages.size():
        if ages[i] >= LIFE:
            continue
        ages[i] = minf(LIFE, ages[i] + delta)
        rings[i].scale = Vector3.ONE * lerpf(0.18, 2.35, ages[i] / LIFE)
        rings[i].visible = not reduced and ages[i] < LIFE
    if motion_left > 0.0:
        motion_left = maxf(0, motion_left - delta)
        if motion_left > 0.0 and shake and not reduced and is_instance_valid(shaking_camera):
            shaking_camera.h_offset = sin(motion_left * 58.0) * motion_left * 0.1
        else:
            _clear_camera()

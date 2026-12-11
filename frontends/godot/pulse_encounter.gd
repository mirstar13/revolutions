extends Node3D
## A fictional radial pulse emitter. Contact is reported to the owning location.

const PulseCycle = preload("res://pulse_cycle.gd")
const CHARGE := preload("res://assets/charge.wav")
const DISCHARGE := preload("res://assets/discharge.wav")

var source: MeshInstance3D
var eye: MeshInstance3D
var vanes: Array[MeshInstance3D] = []
var warning: MeshInstance3D
var wave: MeshInstance3D
var sound := AudioStreamPlayer3D.new()
var cycle: PulseCycle
var cooldown := 0.0
var flash := 0.0

func build(geometry: Node3D, radius: float) -> void:
    source = geometry._box(self, Vector3(0, 0.95, 0), Vector3(0.82, 0.78, 0.64), "#a78360")
    geometry._box(source, Vector3(0, 0.45, 0), Vector3(0.48, 0.23, 0.46), "#495659")
    geometry._box(source, Vector3(0, 0.17, 0.34), Vector3(0.69, 0.27, 0.12), "#343f44")
    eye = geometry._box(source, Vector3(0, 0.17, 0.412), Vector3(0.44, 0.095, 0.036), "#ffba76")
    eye.material_override.emission_enabled = true
    for side in [-1, 1]:
        geometry._box(source, Vector3(side * 0.28, -0.41, 0), Vector3(0.17, 0.44, 0.26), "#596565")
        vanes.append(geometry._box(source, Vector3(side * 0.53, 0.22, 0), Vector3(0.52, 0.11, 0.48), "#9aac9e"))
    geometry._box(source, Vector3(0, -0.61, 0), Vector3(1.05, 0.21, 0.95), "#494e4a")
    warning = _ring(0.94, Color(1.0, 0.65, 0.31, 0.83))
    wave = _ring(0.90, Color(1.0, 0.43, 0.20, 0.93))
    sound.position = Vector3.UP
    sound.unit_size = 3.0
    sound.max_distance = 15.0
    add_child(sound)
    reset(radius)

func _ring(inner_radius: float, color: Color) -> MeshInstance3D:
    var ring := MeshInstance3D.new()
    var mesh := TorusMesh.new()
    mesh.inner_radius = inner_radius
    mesh.outer_radius = 1.0
    mesh.rings = 32
    mesh.ring_segments = 6
    ring.mesh = mesh
    ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    ring.position = Vector3.UP * 0.028
    var material := StandardMaterial3D.new()
    material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.albedo_color = color
    ring.material_override = material
    add_child(ring)
    return ring

func reset(radius: float) -> void:
    cycle = PulseCycle.new(radius)
    warning.scale = Vector3(radius, 0.10, radius)
    warning.hide()
    wave.hide()
    sound.stop()
    cooldown = 0.0
    flash = 0.0

func set_online(online: bool) -> void:
    source.visible = online
    if not online:
        warning.hide()
        wave.hide()
        sound.stop()

func begin_attempt() -> void:
    cooldown = 0.65

func accepted_hit(can_interrupt: bool) -> bool:
    flash = 0.20
    if can_interrupt and cycle.interrupt():
        sound.stop()
        return true
    return false

func step(delta: float, actor_at: Vector3, grounded: bool, active: bool) -> bool:
    cooldown = maxf(0.0, cooldown - delta)
    if not active:
        warning.hide()
        wave.hide()
        return false
    var before := cycle.phase
    var offset := actor_at - global_position
    var distance := Vector2(roundf(offset.x * 100.0), roundf(offset.z * 100.0)).length() * 0.01
    var took_hit := cycle.advance(delta, distance, grounded)
    var phase := cycle.phase
    var progress := cycle.progress()
    if phase != before:
        if phase == PulseCycle.Phase.WARNING:
            _play(CHARGE)
        elif phase == PulseCycle.Phase.DISCHARGE:
            _play(DISCHARGE)
    warning.visible = phase == PulseCycle.Phase.WARNING
    wave.visible = phase == PulseCycle.Phase.DISCHARGE
    if wave.visible:
        var radius := maxf(progress * cycle.reach, 0.03)
        wave.scale = Vector3(radius, 0.12, radius)
    var charge := progress if warning.visible else 0.0
    var cooling := phase in [PulseCycle.Phase.RECOVERY, PulseCycle.Phase.INTERRUPTED]
    source.rotation.y += delta * (0.25 if cooling else 0.65 + charge * 4.0)
    for index in vanes.size():
        vanes[index].rotation.z = (-1.0 if index == 0 else 1.0) * (0.15 + charge)
    var eye_color := Color("#ffc087").lerp(Color("#ff684b"), charge)
    if cooling:
        eye_color = Color("#6d99a0")
    if flash > 0.0:
        eye_color = Color("#e6feff")
        flash = maxf(0.0, flash - delta)
    eye.material_override.albedo_color = eye_color
    eye.material_override.emission = eye_color * 0.8
    source.scale.y = 1.0 + charge * 0.32 - (0.23 * (1.0 - progress) if cooling else 0.0)
    return took_hit

func _play(stream: AudioStream) -> void:
    if AudioServer.get_driver_name() != "Dummy":
        sound.stream = stream
        sound.play()

func _exit_tree() -> void:
    sound.stop()
    sound.stream = null

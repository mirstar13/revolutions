extends Node3D
## Shared yard surfaces, fabricated station shells, and the relay enclosure.

const CONCRETE := preload("res://assets/industrial/concrete.png")
const TREAD := preload("res://assets/industrial/tread.png")
const HUM := preload("res://assets/industrial/relay_hum.wav")
const WORKLIGHT := preload("res://assets/industrial/models/relay_worklight.glb")

var relay_status: Label3D
var relay_lights: Array[OmniLight3D] = []
var status_strips: Array[MeshInstance3D] = []
var ambience: AudioStreamPlayer3D
var concrete: StandardMaterial3D
var steel: StandardMaterial3D

func _init() -> void:
    concrete = _surface(CONCRETE, Color("#8b8e82"), 0.42)
    steel = _surface(TREAD, Color("#8e9691"), 0.85)

func _surface(texture: Texture2D, tint: Color, scale_factor: float) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_texture = texture
    material.albedo_color = tint
    material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
    material.uv1_triplanar = true
    material.uv1_world_triplanar = true
    material.uv1_scale = Vector3.ONE * scale_factor
    material.roughness = 0.87
    return material

func build(yard: Node3D, gate_pos: Vector3, relay_pos: Vector3) -> void:
    _panel(yard, gate_pos + Vector3(0, 3.40, 0.15), Vector3(3.55, 0.40, 0.66), steel)
    for side in [-1, 1]:
        var x := float(side)
        _panel(yard, gate_pos + Vector3(x * 1.46, 1.60, 0.15), Vector3(0.30, 3.2, 0.66), steel)
        yard._box(self, gate_pos + Vector3(x * 1.16, 0.013, 0.70), Vector3(0.17, 0.026, 1.9), "#bc985a")
        for z in [-6.25, -3.25, 1.5, 6.2]:
            _panel(yard, Vector3(x * 9.84, 1.67, z), Vector3(0.34, 3.35, 0.48), steel)
        _panel(yard, Vector3(x * 7.65, 0.68, -7.3), Vector3(2.0, 1.35, 0.56), steel)
        for y in [0.35, 0.75, 1.15]:
            yard._box(self, Vector3(x * 7.65, y, -6.99), Vector3(1.65, 0.04, 0.07), "#354046")
    # Open-sided canopy over the protected relay and loading bay.
    _panel(yard, Vector3(0, 3.91, -5.12), Vector3(20.3, 0.20, 5.2), concrete)
    for z in [-3.35, -5.15, -7.10]:
        _panel(yard, Vector3(0.0, 3.71, z), Vector3(20.3, 0.22, 0.22), steel)
        var housing := WORKLIGHT.instantiate() as Node3D
        housing.position = Vector3(0.0, 3.59, z)
        add_child(housing)
        var strip: MeshInstance3D = yard._box(self, Vector3(0.0, 3.48, z), Vector3(1.32, 0.06, 0.14), "#e8b97c")
        status_strips.append(strip)
        var lamp := OmniLight3D.new()
        lamp.position = Vector3(0.0, 3.35, z)
        lamp.omni_range = 6.3
        add_child(lamp)
        relay_lights.append(lamp)
    # Backboard and insulated conductor housing sit beyond the relay interaction point.
    _panel(yard, relay_pos + Vector3(0, 1.35, -1.02), Vector3(2.8, 2.5, 0.30), steel)
    for x in [-0.95, 0.95]:
        yard._box(self, relay_pos + Vector3(x, 1.62, -0.78), Vector3(0.12, 1.86, 0.14), "#9c784f")
    relay_status = yard._sign("", relay_pos + Vector3(0, 2.06, -0.05))
    relay_status.pixel_size = 0.006

    ambience = AudioStreamPlayer3D.new()
    var audio := HUM.duplicate() as AudioStreamWAV
    audio.loop_mode = AudioStreamWAV.LOOP_FORWARD
    audio.loop_end = 22050
    ambience.stream = audio
    ambience.position = relay_pos + Vector3.UP
    ambience.unit_size = 3.0
    ambience.max_distance = 13.0
    add_child(ambience)

func _panel(yard: Node3D, at: Vector3, size: Vector3, material: StandardMaterial3D) -> void:
    var panel: MeshInstance3D = yard._box(self, at, size, "#ffffff")
    panel.material_override = material

func decorate_station(yard: Node3D, at: Vector3) -> void:
    _panel(yard, at + Vector3(0, 0.15, 0.0), Vector3(0.94, 0.25, 0.66), steel)
    yard._box(self, at + Vector3(0.0, 0.58, 0.31), Vector3(0.38, 0.19, 0.06), "#444e50")
    for x in [-0.13, 0, 0.13]:
        yard._box(self, at + Vector3(x, 0.59, 0.348), Vector3(0.04, 0.04, 0.014), "#c7a568")

func set_service(restored: bool) -> void:
    var tone := Color("#9fe4c2") if restored else Color("#ffb67a")
    relay_status.text = "RELAY IN SERVICE" if restored else "RELAY OFFLINE"
    relay_status.modulate = tone
    for strip in status_strips:
        strip.material_override.albedo_color = tone
        strip.material_override.emission_enabled = true
        strip.material_override.emission = tone * 0.65
    for lamp in relay_lights:
        lamp.light_color = tone
        lamp.light_energy = 0.95 if restored else 0.55
    ambience.volume_db = -20.0 if restored else -33.0
    ambience.pitch_scale = 1.0 if restored else 0.72
    if AudioServer.get_driver_name() != "Dummy" and not ambience.playing:
        ambience.play()

func _exit_tree() -> void:
    if ambience != null:
        ambience.stop()
        ambience.stream = null

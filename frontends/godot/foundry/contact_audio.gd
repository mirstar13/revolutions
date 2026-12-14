extends Node3D
## Bounded spatial voice pool shared by feet, manipulated objects and doors.

const STREAMS := {
    &"concrete": preload("res://assets/foundry/concrete_contact.wav"),
    &"wood": preload("res://assets/foundry/wood_contact.wav"),
    &"metal": preload("res://assets/foundry/metal_contact.wav"),
}

var voices: Array[AudioStreamPlayer3D]
var voice_index := 0

func _ready() -> void:
    for index in 6:
        var voice := AudioStreamPlayer3D.new()
        voice.unit_size = 2.0
        voice.max_distance = 15.0
        add_child(voice)
        voices.append(voice)

func play_contact(at: Vector3, profile: StringName, strength: float, pitch := 1.0) -> void:
    if strength < 0.18 or (AudioServer.get_driver_name() == "Dummy" and Engine.get_write_movie_path().is_empty()):
        return
    var voice := voices[voice_index]
    voice_index = (voice_index + 1) % voices.size()
    voice.stop()
    voice.global_position = at
    voice.stream = STREAMS.get(profile, STREAMS.concrete)
    voice.volume_db = lerpf(-31.0, -8.0, clampf(strength, 0.0, 1.0))
    voice.pitch_scale = pitch
    voice.play()

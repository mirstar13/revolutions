extends AudioStreamPlayer3D
## A positional loop with a short fade between service levels.

const SILENCE := -80.0
const FADE_DB_PER_SECOND := 120.0

var target_db := SILENCE

func configure(clip: AudioStreamWAV, falloff: float, reach: float) -> void:
    var loop := clip.duplicate() as AudioStreamWAV
    loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
    loop.loop_end = roundi(clip.get_length() * clip.mix_rate)
    stream = loop
    unit_size = falloff
    max_distance = reach
    volume_db = SILENCE
    set_process(false)

func set_level(level_db: float, speed: float = 1.0) -> void:
    target_db = level_db
    pitch_scale = speed
    if target_db > SILENCE and not playing and (AudioServer.get_driver_name() != "Dummy" or not Engine.get_write_movie_path().is_empty()):
        play()
    set_process(volume_db != target_db)

func _process(delta: float) -> void:
    volume_db = move_toward(volume_db, target_db, FADE_DB_PER_SECOND * delta)
    if volume_db == target_db:
        if target_db == SILENCE:
            stop()
        set_process(false)

func _exit_tree() -> void:
    stop()
    stream = null

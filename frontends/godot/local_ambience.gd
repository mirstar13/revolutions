extends AudioStreamPlayer3D
## Local loops belong to the mounted scene. Each has one service level,
## independent of whether the listener is indoors or reading the journal.

const SILENCE := -80.0
const FADE_DB_PER_SECOND := 120.0

var target_db := SILENCE
var active := true

static func audio_enabled() -> bool:
    return AudioServer.get_driver_name() != "Dummy" or not Engine.get_write_movie_path().is_empty()

static func place(host: Node3D, at: Vector3, clip: AudioStreamWAV, db: float, falloff: float, reach: float) -> void:
    var source := new()
    source.configure(clip, falloff, reach)
    source.position = at
    host.add_child(source)
    source.set_level(db)

static func cue(host: Node3D, at: Vector3, clip: AudioStreamWAV, db: float) -> void:
    if not audio_enabled(): return
    var voice := AudioStreamPlayer3D.new()
    voice.stream = clip
    voice.position = at
    voice.volume_db = db
    voice.unit_size = 2.0
    voice.max_distance = 12.0
    host.add_child(voice)
    voice.add_to_group(&"velin_cues")
    voice.finished.connect(voice.queue_free)
    voice.play()

func _ready() -> void:
    add_to_group(&"velin_loops")

func configure(clip: AudioStreamWAV, falloff: float, reach: float) -> void:
    var loop := clip.duplicate() as AudioStreamWAV
    loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
    loop.loop_end = roundi(clip.get_length() * clip.mix_rate)
    stream = loop
    unit_size = falloff
    max_distance = reach
    volume_db = SILENCE
    set_process(false)

func set_active(enabled: bool, restored: bool) -> void:
    if active == enabled and not restored: return
    active = enabled
    stop()
    set_process(false)
    volume_db = target_db if active and restored else SILENCE
    if active: set_level(target_db, pitch_scale)

func set_level(level_db: float, speed: float = 1.0) -> void:
    target_db = level_db
    pitch_scale = speed
    if not active: return
    if target_db == SILENCE and volume_db == SILENCE:
        stop()
    elif target_db > SILENCE and not playing and audio_enabled():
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

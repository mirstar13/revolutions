extends "res://incident_review.gd"
func _run() -> void:
    out = ""
    game = launch.instantiate()
    root.add_child(game)
    await frames(4)
    pawn = game.yard.pawn
    session = game.bridge
    for pass_index in 2:
        skip_saves = pass_index==0
        checkpoints.clear()
        for mark in ["notice", "issued", "seal", "escape"]:
            checkpoint(mark)
            var file := ProjectSettings.globalize_path("user://").path_join(str(OS.get_process_id())+"-incident-"+mark+".db")
            check(FileAccess.file_exists(file) != skip_saves, "Temporary SQLite write policy")
            check(checkpoints[mark].write_us==0 if skip_saves else checkpoints[mark].write_us>0, "Write timing")
        print("Checkpoint mode skipped=",skip_saves," writes=",saves.size())
    await finish()

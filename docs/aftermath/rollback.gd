extends SceneTree
## Exercise the same native slot replacement used by the journal. Both paths
## are supplied by verify-aftermath.py. Only the second is a disposable copy.
func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var paths := OS.get_cmdline_user_args()
    var game = preload("res://main.tscn").instantiate()
    root.add_child(game)
    await physics_frame
    var session = game.bridge
    var pending: Dictionary = JSON.parse_string(session.load_campaign(paths[0]))
    var before: Dictionary = JSON.parse_string(session.snapshot())
    var rejected: Dictionary = JSON.parse_string(session.load_campaign(paths[1]))
    var after: Dictionary = JSON.parse_string(session.snapshot())
    var valid: bool = pending.ok and before.ok and before.value.tick == 2 and not before.value.civic.notice.has("publication")
    valid = valid and not rejected.ok and rejected.get("error", "") == "report disagrees with evidence" and after == before
    if valid:
        var settled: Dictionary = JSON.parse_string(session.advance_days(1))
        var state: Dictionary = JSON.parse_string(session.snapshot())
        valid = settled.ok and state.ok and state.value.tick == 3 and state.value.civic.notice.publication.change_bp == -12
    game.queue_free()
    await process_frame
    if valid:
        print("Pending review survived a rejected load and settled once")
    else:
        push_error("Rejected load changed the current review or prevented settlement")
    quit(0 if valid else 1)

extends SceneTree
## Exercises scene input, persistent receiver scores, both rigs and cell cycling.
const Stage := preload("res://foundry/foundry_01.tscn")
var failed := false

func _initialize() -> void:
    call_deferred("_run")

func check(value: bool, message: String) -> void:
    if not value:
        failed = true
        push_error(message)

func frames(count: int) -> void:
    for n in count:
        await physics_frame

func key(code: Key) -> void:
    var input := InputEventKey.new()
    input.physical_keycode = code
    input.pressed = true
    Input.parse_input_event(input)
    await frames(2)
    input.pressed = false
    Input.parse_input_event(input)
    await frames(1)

func shot() -> void:
    var input := InputEventMouseButton.new()
    input.button_index = MOUSE_BUTTON_LEFT
    input.pressed = true
    Input.parse_input_event(input)
    await frames(2)
    input.pressed = false
    Input.parse_input_event(input)
    await frames(1)

func capture(label: String) -> void:
    var prefix := OS.get_environment("REVOLUTION_ECHO_CAPTURE_PREFIX")
    if not prefix.is_empty() and DisplayServer.get_name() != "headless":
        await RenderingServer.frame_post_draw
        check(root.get_texture().get_image().save_png(prefix + "-" + label + ".png") == OK, "Save rendered trial capture")

func _run() -> void:
    var scene = Stage.instantiate()
    root.add_child(scene)
    await frames(12)
    var court = scene.echo_court
    var pawn = scene.pawn
    if court == null or court.row.is_empty():
        check(false, "Echo court initialized")
        quit(1)
        return
    var desk: Vector3 = scene.crew.point(court.row.definition.desk)
    pawn.reset_at(desk + Vector3.BACK * 0.6)
    await frames(6)
    await key(KEY_E)
    check(court.active and court.issued.size() == 2, "Issuing desk starts a round with both emitter items")
    if not court.active:
        quit(1)
        return
    var first: int = court.row.score.round
    var identity: int = court.rival().get_instance_id()
    await key(KEY_Q)
    check(court.slot == 1, "Q selects the issued prism")
    pawn.rotation.y = PI
    await shot()
    check(court.cells[1] == 1 and court.row.score.player_hits == 0, "A missed pulse consumes charge without recording a hit")
    await key(KEY_R)
    check(court.cycling > 0.0, "Cell cycle starts")
    await frames(72)
    check(court.cells[1] == 2, "Cell cycle restores prism charge")
    await key(KEY_Q)
    scene._checkpoint()
    for i in 3:
        if i == 1:
            await key(KEY_V)
        var camera := root.get_camera_3d()
        camera.look_at(court.rival().global_position + Vector3.UP * 1.18, Vector3.UP)
        await shot()
        await capture("echo-third" if pawn.third_person else "echo-first")
        check(int(court.row.score.player_hits) == i + 1, "Camera pulse contacts the same receiver in either view")
        await frames(26)
    check(not court.active and court.complete() and identity == court.rival().get_instance_id(), "Rival overload ends round without replacing the resident")
    await capture("echo-round")
    scene._restore()
    check(court.active and court.row.score.player_hits == 0, "A checkpoint restores the active participant score")
    await frames(500)
    check(not court.active and int(court.row.score.rival_hits) == 3, "Autonomous echo contacts overload the stationary player's receiver")
    await frames(95)
    await key(KEY_E)
    check(court.active and int(court.row.score.round) != first and court.row.score.rival_hits == 0, "E reopens a fresh bounded round for the same people")
    await key(KEY_H)
    check(not court.active and court.row.phase == "Abandon", "Player can withdraw voluntarily")
    await key(KEY_G)
    check(court.active and court.row.score.doubles, "G starts a team relay using a separate registered participant")
    var teammate_id: int = court.row.definition.signal.partner.person
    var partner_body: CharacterBody3D = scene.crew.workers[teammate_id].body
    var previous_at := partner_body.global_position
    await frames(190)
    check(partner_body.global_position.distance_to(previous_at) > 1.0, "The assigned resident crosses the yard to support the team")
    for n in 190:
        if court.row.score.partner_hits > 0: break
        await frames(1)
    check(court.row.score.partner_hits > 0 and scene.crew.workers[teammate_id].body == partner_body, "Same resident contributes an independently scored tag")
    await capture("echo-doubles")
    scene._checkpoint()
    var team_digest: String = scene.state.digest
    await key(KEY_H)
    check(not court.active, "Group can withdraw")
    scene._restore()
    check(court.active and court.row.score.doubles and scene.state.digest == team_digest, "Group score and identities restore exactly")
    check(JSON.parse_string(scene.bridge.verify_replay()).ok, "Arcade contacts and repeat rounds replay exactly")
    scene.queue_free()
    await process_frame
    if not failed: print("Echo court passed: two perspectives, equipment, charge, opponent, overload and replay")
    quit(1 if failed else 0)

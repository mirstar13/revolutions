extends "res://incident_smoke.gd"
## Play the ordinary rescue and use the journal and the physical Hall board.
## Keep exports separate from the nine incident checkpoints.
var stills := OS.get_environment("VELIN_AFTERMATH_SHOTS")

func still(label: String) -> void:
    if stills.is_empty() or DisplayServer.get_name() == "headless":
        return
    await RenderingServer.frame_post_draw
    check(root.get_texture().get_image().save_jpg(stills.path_join(label + ".jpg"), 0.94) == OK, "Save " + label)

func wait_day() -> void:
    var day: int = game.state.tick
    await key(KEY_TAB)
    check(game.journal.visible, "Ordinary civic journal")
    game.time_controls.get_child(0).pressed.emit()
    check(game.state.tick == day + 1 and game.state.routines.interval == 0, "One campaign day settled")
    await key(KEY_TAB)

func _run() -> void:
    out = OS.get_environment("VELIN_AFTERMATH_DIR")
    game = launch.instantiate()
    root.add_child(game)
    await frames(10)
    pawn = game.yard.pawn
    session = game.bridge
    check(game.state.campaign.version == 7 and not game.state.civic.has("notice"), "New V7 district")
    await approach()
    if not failures: await rescue()
    if not failures: await return_to_work()
    if not failures: await complete_batch(game.state.own_balance)
    if failures:
        await finish()
        return
    await wait_day()
    check(not game.state.civic.has("notice") and not game.terminal.text.contains("private testimony"), "Private receipt")
    checkpoint("filed")
    await wait_day()
    check(game.terminal.text.contains("Decision pending"), "Docket in the journal")
    var batches: int = game.population.accepted
    await walk(0,5.25)
    await walk(2,47.5)
    await walk(0,0.0)
    await walk(2,47.96)
    look(PI,0.12)
    await frames(5)
    var plaza = game.yard.block.plaza
    check(game.population.accepted>batches and game.population.rejected==0, "District intervals continue")
    check(game.yard.prompt.text.contains("Read Salt House"), "Hall notice in reach")
    await still("hall")
    await key(KEY_F)
    check(game.yard.console_focused and plaza.screen.text.contains("Decision pending"), "Limited open case")
    check(not plaza.screen.text.contains("Exit confirmed"), "No early decision")
    await still("pending")
    var preview: String = game.state.civic.get("account_offer","")
    await key(KEY_DOWN)
    check(preview.contains("called") and plaza.screen.text.contains(preview), "Read my private statement before choosing")
    await still("account")
    await key(KEY_ESCAPE)
    checkpoint("pending")
    await key(KEY_F)
    await key(KEY_DOWN)
    await key(KEY_ENTER)
    check(not game.state.civic.has("account_offer") and not game.yard.console_focused, "Optional filing is accepted once")
    check(game.terminal.text.contains("private testimony") and game.terminal.text.contains(preview), "Private receipt in my journal")
    checkpoint("account")
    await wait_day()
    check(game.state.civic.has("notice") and game.state.civic.notice.has("publication"), "Autonomous publication")
    if failures:
        await finish()
        return
    var notice: Dictionary = game.state.civic.notice.duplicate(true)
    check(notice.publication.change_bp == -12 and notice.publication.current_bp == 1588, "Actual plaza support")
    await key(KEY_F)
    check(game.yard.console_focused and plaza.screen.text.contains("Exit confirmed"), "Read the decision at the Hall")
    check(plaza.screen.text.contains("worker reports") and not plaza.screen.text.contains("Mira"), "Filtered account")
    await still("finding")
    await key(KEY_DOWN)
    check(plaza.screen.text.contains("15.88%") and plaza.screen.text.contains("Aster Directorate"), "Support page")
    await still("support")
    await key(KEY_DOWN)
    check(plaza.screen.text.contains("Closed on day 3"), "Case record")
    await key(KEY_ESCAPE)
    check(not game.yard.console_focused and pawn.movement_enabled, "Return to play")
    await key(KEY_TAB)
    check(game.terminal.text.contains("Exit confirmed") and game.terminal.text.contains("Vera Branik"), "Published journal entry")
    await still("journal")
    await key(KEY_TAB)
    checkpoint("corroborated")
    await restore("pending")
    check(not game.state.civic.notice.has("publication"), "Reload removes later finding")
    await wait_day()
    check(game.state.civic.notice == notice, "Same finding and support without Mira's statement")
    check(not game.terminal.text.contains("private testimony") and not game.state.civic.has("account_offer"), "Silent route after reload")
    checkpoint("published")
    await restore("published")
    check(game.state.civic.notice == notice, "Reload keeps the finding")
    await walk(2,10.1)
    await walk(0,5.25)
    await walk(2,20.9)
    await walk(0,-5.9)
    await key(KEY_F)
    check(game.yard.notice_text.contains("Hall notice") and not game.yard.notice_text.contains("Mira"), "Neri cites the public notice")
    check(game.state.civic.notice == notice and game.population.rejected == 0, "No repeated shift")
    var legacy := OS.get_environment("VELIN_V6_START_SAVE")
    if not legacy.is_empty():
        check(game._receive(session.load_campaign(legacy),false,true), "Load V6 over a published case")
        await frames(4)
        check(game.state.campaign.version == 6 and not game.state.civic.has("notice") and not game.yard.block.plaza.reader, "Old edition clears the board")
        check(JSON.parse_string(session.advance_days(1000)).ok, "Advance original V6 rules")
        check(JSON.parse_string(session.save_campaign(OS.get_environment("VELIN_V6_MILLENNIUM_SAVE"))).ok, "Export native V6 millennium")
    if not failures: print("Civic aftermath passed")
    await finish()

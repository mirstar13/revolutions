extends "res://inhabitants_smoke.gd"
## Capture a real suspension on the guided route without changing a task.
var saved := false

func observe_route() -> void:
    super.observe_route()
    if saved: return
    var oren = game.population.bodies.get(2)
    if not oren or not oren.row.performing or oren.row.place != "Break": return
    var slot := OS.get_environment("RESIDENT_BREAK_SAVE")
    var result: Dictionary = JSON.parse_string(game.bridge.save_campaign(slot))
    check(result.ok, "Save while sitting at the workshop")
    saved = result.ok
    if saved: print("Suspension captured at interval ", game.state.routines.interval)

func finish_review() -> void:
    check(saved, "Observed a physical break")

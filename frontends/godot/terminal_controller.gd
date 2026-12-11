extends RefCounted
## Owns one terminal focus session and dispatches the selected application action.

const Terminal = preload("res://yard_terminal.gd")

var station := ""
var monitor: Terminal

func handle_input(yard: Node3D, event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        match event.physical_keycode:
            KEY_ENTER, KEY_KP_ENTER:
                yard.pending_action = "confirm"
            KEY_ESCAPE:
                yard.close_console()
            KEY_UP:
                yard.pending_action = "previous_page"
            KEY_DOWN:
                yard.pending_action = "next_page"

func close(yard: Node3D) -> void:
    if station.is_empty():
        return
    yard.pawn.set_third_person(yard.pawn.third_person)
    yard.reticle.show()
    yard.note.show()
    yard._position_prompt(false)
    if is_instance_valid(monitor):
        monitor.refresh()
    station = ""
    monitor = null

func step(yard: Node3D, action: String) -> bool:
    var nearby: Terminal = yard._terminal_for(action)
    if not station.is_empty() and (action != station or nearby != monitor):
        yard.close_console()
    if not station.is_empty():
        if yard.pending_action == "previous_page":
            monitor.navigate(-1)
        elif yard.pending_action == "next_page":
            monitor.navigate(1)
        yard.prompt.text = monitor.hint()
        if yard.pending_action == "confirm":
            var request := monitor.command(station)
            if not request.is_empty():
                yard.close_console()
                yard.action_requested.emit(request, yard.pawn.global_position)
        return true
    if yard.pending_action != "interact" or nearby == null:
        return false
    station = action
    monitor = nearby
    yard.pawn.velocity = Vector3.ZERO
    yard.pawn.movement_enabled = false
    yard.pawn.body_mesh.hide()
    yard.reticle.hide()
    yard.note.hide()
    monitor.focus()
    yard._position_prompt(true)
    yard.prompt.text = monitor.hint()
    yard._update_terminals()
    return true

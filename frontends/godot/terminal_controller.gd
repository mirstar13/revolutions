extends RefCounted
## Owns one terminal focus session and dispatches the selected application action.

const Terminal = preload("res://yard_terminal.gd")

var station := ""
var monitor: Terminal
var notice := preload("res://reading_panel.gd").new()

func handle_input(yard: Node3D, event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        if notice.visible and notice.reading_key(event):
            return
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
    if notice.visible:
        notice.hide()
        notice.body.text = ""
        yard.hud.show()
        yard.prompt.show()
    if is_instance_valid(monitor):
        monitor.refresh()
        if station == "CivicNotice":
            monitor.screen.show()
    station = ""
    monitor = null

func _show_page(yard: Node3D) -> void:
    yard.prompt.text = monitor.hint()
    if station != "CivicNotice" or notice.body.text == monitor.screen.text:
        return
    notice.title.text = "%s     ·     %d of %d" % [monitor.pages[monitor.page].tab, monitor.page + 1, monitor.pages.size()]
    notice.body.text = monitor.screen.text
    notice.body.get_v_scroll_bar().value = 0
    notice.help.text = monitor.hint() + "   ·   + / −  Text size"

func step(yard: Node3D, action: String) -> bool:
    var nearby: Terminal = yard._terminal_for(action)
    if not station.is_empty() and (action != station or nearby != monitor):
        yard.close_console()
    if not station.is_empty():
        if yard.pending_action == "previous_page":
            monitor.navigate(-1)
        elif yard.pending_action == "next_page":
            monitor.navigate(1)
        _show_page(yard)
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
    if station == "CivicNotice":
        yard.hud.hide()
        yard.prompt.hide()
        monitor.screen.hide()
        notice.show()
    monitor.focus()
    yard._position_prompt(true)
    _show_page(yard)
    yard._update_terminals()
    return true

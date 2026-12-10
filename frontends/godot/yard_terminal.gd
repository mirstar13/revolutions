extends Camera3D
## A focused station has an action page and a read-only status page.

var screen: Label3D
var status_page := false
var readout := ""
var action_label := ""
var action_ready := false

func focus() -> void:
    status_page = false
    make_current()
    refresh()

func configure(status: String, action: String, allowed: bool) -> void:
    readout = status
    action_label = action
    action_ready = allowed
    refresh()

func navigate() -> void:
    status_page = not status_page
    refresh()

func can_confirm() -> bool:
    return action_ready and not status_page

func hint() -> String:
    if can_confirm():
        return "Enter  %s   ·   ↑/↓  Status   ·   Esc  Back" % action_label
    return "↑/↓  Switch page   ·   Esc  Back"

func refresh() -> void:
    if is_current() and can_confirm():
        screen.text = action_label.to_upper() + "?"
    else:
        screen.text = readout

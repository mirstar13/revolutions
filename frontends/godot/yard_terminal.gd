extends Camera3D
## A physical monitor renders the pages of the application mounted on it.

var screen: Label3D
var idle_readout := ""
var pages: Array[Dictionary] = []
var page := 0

func focus() -> void:
    page = 0
    make_current()
    refresh()

func configure(status: String, action: String, allowed: bool, reference := "") -> void:
    var entries: Array[Dictionary] = [
        {"tab": "Action", "text": status, "action": action if allowed else ""},
        {"tab": "Status", "text": status},
    ]
    if not reference.is_empty():
        entries.append({"tab": "Rules", "text": reference})
    configure_pages(status, entries)

func configure_pages(readout: String, entries: Array[Dictionary]) -> void:
    idle_readout = readout
    pages = entries
    page = mini(page, maxi(pages.size() - 1, 0))
    refresh()

func navigate(direction: int) -> void:
    if pages.size() > 1:
        page = posmod(page + direction, pages.size())
        refresh()

func _entry() -> Dictionary:
    return {} if pages.is_empty() else pages[page]

func can_confirm() -> bool:
    return not str(_entry().get("action", "")).is_empty()

func command(station: String) -> String:
    return str(_entry().get("dispatch", station)) if can_confirm() else ""

func hint() -> String:
    if can_confirm():
        var navigation := "   ·   ↑/↓  Switch page" if pages.size() > 1 else ""
        return "Enter  %s%s   ·   Esc  Back" % [_entry().action, navigation]
    return "↑/↓  Switch page   ·   Esc  Back" if pages.size() > 1 else "Esc  Back"

func refresh() -> void:
    if not is_current():
        screen.text = idle_readout
    elif can_confirm():
        screen.text = str(_entry().get("preview", str(_entry().action).to_upper() + "?"))
    else:
        screen.text = str(_entry().get("text", idle_readout))

extends PanelContainer
## Foundry-only controls. The scene supplies scoped operations.

var metrics := Label.new()
var selection := Label.new()
var status := Label.new()
var pause_button: Button
var step_button: Button
var restore_button: Button
var controls := VBoxContainer.new()

func _ready() -> void:
    var background := StyleBoxFlat.new()
    background.bg_color = Color("#252e29fa")
    background.border_color = Color("#657765")
    background.set_border_width_all(1)
    background.set_corner_radius_all(4)
    add_theme_stylebox_override("panel", background)
    var margin := MarginContainer.new()
    for side in ["top", "bottom", "left", "right"]:
        margin.add_theme_constant_override("margin_" + side, 14)
    add_child(margin)
    var scroll := ScrollContainer.new()
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    scroll.follow_focus = true
    margin.add_child(scroll)
    scroll.add_child(controls)
    controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    controls.add_theme_constant_override("separation", 6)
    var title := Label.new()
    title.text = "Foundry developer controls"
    title.add_theme_font_size_override("font_size", 22)
    controls.add_child(title)
    controls.add_child(metrics)
    controls.add_child(selection)
    controls.add_child(status)
    status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    status.custom_minimum_size.x = 300

func button(label: String, action: Callable) -> Button:
    var entry := Button.new()
    entry.text = label
    controls.add_child(entry)
    entry.pressed.connect(action)
    return entry

func choice(label: String, labels: PackedStringArray, action: Callable) -> OptionButton:
    var name_label := Label.new()
    name_label.text = label
    controls.add_child(name_label)
    var entry := OptionButton.new()
    for option in labels:
        entry.add_item(option)
    controls.add_child(entry)
    entry.item_selected.connect(action)
    return entry

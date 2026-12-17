extends PanelContainer
## Full-resolution text and fixed keyboard controls for campaign reading.

var column := VBoxContainer.new()
var title := Label.new()
var body := RichTextLabel.new()
var help := Label.new()

func _init() -> void:
    var housing := StyleBoxFlat.new()
    housing.bg_color = Color("#102323")
    housing.border_color = Color("#dfaf69")
    housing.border_width_top = 5
    housing.set_content_margin_all(24)
    add_theme_stylebox_override("panel", housing)
    column.add_theme_constant_override("separation", 13)
    add_child(column)
    title.add_theme_font_size_override("font_size", 26)
    title.add_theme_color_override("font_color", Color("#f1c381"))
    column.add_child(title)
    hide()

func add_text(font_size: int) -> void:
    column.add_child(HSeparator.new())
    body.size_flags_vertical = Control.SIZE_EXPAND_FILL
    body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    body.add_theme_font_size_override("normal_font_size", font_size)
    body.add_theme_color_override("default_color", Color("#e0f2e7"))
    body.add_theme_constant_override("line_separation", 5)
    column.add_child(body)
    column.add_child(HSeparator.new())
    help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    help.add_theme_font_size_override("font_size", 18)
    help.add_theme_color_override("font_color", Color("#a5d6c6"))
    column.add_child(help)

func reading_key(event: InputEventKey) -> bool:
    var size := body.get_theme_font_size("normal_font_size")
    var scroll := body.get_v_scroll_bar()
    match event.keycode if event.keycode else event.physical_keycode:
        KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
            body.add_theme_font_size_override("normal_font_size", mini(size + 1, 28))
        KEY_MINUS, KEY_KP_SUBTRACT:
            body.add_theme_font_size_override("normal_font_size", maxi(size - 1, 13))
        KEY_PAGEUP:
            scroll.value -= scroll.page * 0.85
        KEY_PAGEDOWN:
            scroll.value += scroll.page * 0.85
        KEY_HOME:
            scroll.value = 0
        KEY_END:
            scroll.value = scroll.max_value
        _:
            return false
    return true

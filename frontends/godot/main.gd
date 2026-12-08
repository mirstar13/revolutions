extends Node3D
## Presentation only. Every persistent transition goes through SimBridge.

var bridge
var state: Dictionary
var terminal: RichTextLabel
var status: Label
var clinic_material: StandardMaterial3D
var controller_banner: MeshInstance3D
var support_marker: MeshInstance3D
const Yard = preload("res://service_yard.gd")

var yard: Yard
var journal: PanelContainer
var observe := false
var observe_elapsed := 0.0

func _ready() -> void:
    bridge = ClassDB.instantiate("SimBridge")
    if bridge == null:
        push_error("SimBridge unavailable. Build and register the native extension first.")
        return
    var response: Dictionary = JSON.parse_string(bridge.initialize(42))
    if not response.ok:
        push_error(str(response.error))
        return
    yard = Yard.new()
    yard.model = response.value.yard
    add_child(yard)
    yard.action_requested.connect(_yard_action)
    _build_terminal()
    _build_district_indicators()
    _receive(JSON.stringify(response))
    _set_journal(false)

func _build_district_indicators() -> void:
    controller_banner = yard._box(yard, Vector3(8.8, 2.4, -2.0), Vector3(0.65, 1.4, 0.18), "#5b737f")
    support_marker = yard._box(yard, Vector3(8.8, 3.28, -2.0), Vector3(1.0, 0.16, 0.18), "#8faaa0")
    var indicator := yard._box(yard, Vector3(-8.8, 2.4, -2.0), Vector3(0.65, 1.1, 0.18), "#53645b")
    clinic_material = indicator.material_override as StandardMaterial3D

func _build_terminal() -> void:
    var canvas := CanvasLayer.new()
    canvas.layer = 2
    add_child(canvas)
    var panel := PanelContainer.new()
    panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
    panel.offset_left = 18
    panel.offset_right = 488
    panel.offset_top = 18
    panel.offset_bottom = -18
    canvas.add_child(panel)
    journal = panel
    var margin := MarginContainer.new()
    for side in ["left", "right", "top", "bottom"]:
        margin.add_theme_constant_override("margin_" + side, 14)
    panel.add_child(margin)
    var column := VBoxContainer.new()
    margin.add_child(column)
    var title := Label.new()
    title.text = "Velin civic journal"
    title.add_theme_font_size_override("font_size", 22)
    column.add_child(title)
    var buttons := HBoxContainer.new()
    column.add_child(buttons)
    _button(buttons, "Step day", func(): _receive(bridge.advance_days(1)))
    _button(buttons, "30 days", func(): _receive(bridge.advance_days(30)))
    _button(buttons, "Observe / pause", func(): observe = not observe)
    _button(column, "Apply / join Lantern Assembly", func(): _receive(bridge.join_organization(2)))
    var saves := HBoxContainer.new()
    column.add_child(saves)
    _button(saves, "Save yard", _save)
    _button(saves, "Load yard", _load)
    _button(saves, "Close", func(): _set_journal(false))
    status = Label.new()
    status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    column.add_child(status)
    terminal = RichTextLabel.new()
    terminal.custom_minimum_size = Vector2(440, 0)
    terminal.size_flags_vertical = Control.SIZE_EXPAND_FILL
    terminal.add_theme_font_size_override("normal_font_size", 17)
    column.add_child(terminal)
    var help := Label.new()
    help.text = "Tab Close journal  ·  + / − Text size"
    column.add_child(help)

func _button(parent: Node, title: String, action: Callable) -> void:
    var button := Button.new()
    button.text = title
    button.pressed.connect(action)
    parent.add_child(button)

func _receive(encoded: String) -> bool:
    var response: Dictionary = JSON.parse_string(encoded)
    if not response.get("ok", false):
        status.text = str(response.get("error", "Invalid native response"))
        yard.prompt.text = status.text
        return false
    state = response.value
    status.text = "Day %d · actor: Mira Venn · Observe: %s" % [state.tick, observe]
    yard.update_model(state.yard)
    _refresh_presentation()
    var lines := PackedStringArray()
    lines.append("CHARACTERS / public affiliations")
    for person in state.people:
        lines.append("%d  %s  memberships: %s" % [person.id, person.name, str(person.memberships)])
    lines.append("\nINSTITUTIONS / local inventory")
    for institution in state.institutions:
        lines.append("%s · stock %d · officer %d" % [institution.name, institution.stock, institution.officer])
    lines.append("\nCOMMUNITY / basis points [Directorate, Assembly, Civic, neutral]")
    for location in state.locations:
        lines.append("%s: control %d, support %s, welfare %d" % [location.name, location.controller, str(location.support), location.welfare])
    lines.append("\nREPORTS / no objective truth markers")
    for report in state.reports:
        lines.append("Day %d · source %d · confidence %d%%\n%s" % [report.tick, report.source, report.confidence, report.assertion])
    lines.append("\n" + str(state.opportunity))
    terminal.text = "\n".join(lines)
    return true

func _refresh_presentation() -> void:
    var district: Dictionary = state.locations[0]
    var clinic: Dictionary = state.locations[1]
    var banner_material := controller_banner.material_override as StandardMaterial3D
    banner_material.albedo_color = Color(0.34, 0.45, 0.55) if district.controller == 1 else Color(0.62, 0.47, 0.29)
    # Welfare changes brightness independently from controller colors.
    clinic_material.albedo_color = Color(0.32, 0.36, 0.34).lerp(Color(0.66, 0.68, 0.56), float(clinic.welfare) / 100.0)
    # Community support remains independent from the current controller.
    support_marker.scale.x = 0.5 + float(district.support[1]) / 5000.0

func _set_journal(open: bool) -> void:
    journal.visible = open
    yard.set_paused(open)
    if DisplayServer.get_name() != "headless":
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED

func _save() -> void:
    if _receive(bridge.save_campaign(ProjectSettings.globalize_path("user://service-yard.db"))):
        status.text = "Yard saved"

func _load() -> void:
    if _receive(bridge.load_campaign(ProjectSettings.globalize_path("user://service-yard.db"))):
        yard.reset_position()
        status.text = "Yard loaded · entrance checkpoint"

func _yard_action(action: String, at: Vector3) -> void:
    if _receive(bridge.yard_action(action, roundi(at.x * 100), roundi(at.z * 100))):
        if action == "ReturnToEntrance":
            yard.reset_position()

func _process(delta: float) -> void:
    if bridge != null and observe and journal.visible:
        observe_elapsed += delta
        if observe_elapsed >= 1.0:
            observe_elapsed = 0.0
            _receive(bridge.advance_days(1))

func _input(event: InputEvent) -> void:
    if yard == null:
        return
    if event is InputEventKey and event.pressed and not event.echo:
        if event.physical_keycode in [KEY_TAB, KEY_ESCAPE]:
            _set_journal(not journal.visible)
            get_viewport().set_input_as_handled()
            return
        if journal.visible:
            var size := terminal.get_theme_font_size("normal_font_size")
            if event.keycode in [KEY_EQUAL, KEY_PLUS]:
                terminal.add_theme_font_size_override("normal_font_size", mini(size + 1, 28))
            elif event.keycode == KEY_MINUS:
                terminal.add_theme_font_size_override("normal_font_size", maxi(size - 1, 13))
        elif event.physical_keycode == KEY_V:
            yard.pawn.set_third_person(not yard.pawn.third_person)
        elif event.physical_keycode == KEY_E:
            yard.pending_action = "interact"
    if not journal.visible:
        if event is InputEventMouseMotion:
            yard.pawn.look_motion(event.relative)
        if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
            yard.pending_action = "pulse"

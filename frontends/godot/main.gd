extends Node3D
## Presentation only. Every persistent transition goes through SimBridge.

var bridge
var state: Dictionary
var terminal: RichTextLabel
var status: Label
var district_material: StandardMaterial3D
var clinic_material: StandardMaterial3D
var controller_banner: MeshInstance3D
var support_marker: MeshInstance3D
var camera: Camera3D
var observe := false
var observe_elapsed := 0.0
var orbit := 0.0

func _ready() -> void:
    bridge = ClassDB.instantiate("SimBridge")
    if bridge == null:
        push_error("SimBridge unavailable. Build and register the native extension first.")
        return
    _build_neighborhood()
    _build_terminal()
    _receive(bridge.initialize(42))

func _material(color: Color) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = 0.95
    return material

func _box(position_value: Vector3, size: Vector3, material: StandardMaterial3D) -> MeshInstance3D:
    var mesh_instance := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = size
    mesh_instance.mesh = box
    mesh_instance.position = position_value
    mesh_instance.material_override = material
    add_child(mesh_instance)
    return mesh_instance

func _build_neighborhood() -> void:
    district_material = _material(Color(0.23, 0.25, 0.25))
    clinic_material = _material(Color(0.42, 0.43, 0.38))
    _box(Vector3(0, -0.2, 0), Vector3(24, 0.4, 18), district_material)
    _box(Vector3(-5, 1.5, 0), Vector3(5, 3, 5), clinic_material)
    _box(Vector3(4, 2, -2), Vector3(7, 4, 6), _material(Color(0.34, 0.31, 0.28)))
    _box(Vector3(0, 0.01, 4), Vector3(22, 0.05, 2), _material(Color(0.14, 0.15, 0.16)))
    controller_banner = _box(Vector3(0, 3, 0), Vector3(0.2, 6, 0.2), _material(Color.GRAY))
    support_marker = _box(Vector3(0, 4, 0), Vector3(2, 0.6, 0.2), _material(Color.GRAY))
    # Stable entity IDs map to markers; these nodes do not own persistent people.
    for id in range(1, 13):
        var marker := _box(Vector3(-8 + (id % 6) * 2.2, 0.45, 6 + (id / 6) * 1.4), Vector3(0.45, 0.9, 0.45), _material(Color(0.58, 0.57, 0.48)))
        marker.set_meta("person_id", id)
        var label := Label3D.new()
        label.text = str(id)
        label.position = Vector3(0, 1, 0)
        label.font_size = 30
        marker.add_child(label)
    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-55, -25, 0)
    light.light_energy = 1.1
    add_child(light)
    var environment_node := WorldEnvironment.new()
    var environment := Environment.new()
    environment.background_mode = Environment.BG_COLOR
    environment.background_color = Color(0.13, 0.16, 0.18)
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color(0.6, 0.63, 0.65)
    environment.ambient_light_energy = 0.6
    environment_node.environment = environment
    add_child(environment_node)
    camera = Camera3D.new()
    camera.position = Vector3(17, 16, 23)
    add_child(camera)
    camera.look_at(Vector3.ZERO)
    camera.current = true

func _build_terminal() -> void:
    var canvas := CanvasLayer.new()
    add_child(canvas)
    var panel := PanelContainer.new()
    panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
    panel.offset_left = 18
    panel.offset_right = 488
    panel.offset_top = 18
    panel.offset_bottom = -18
    canvas.add_child(panel)
    var margin := MarginContainer.new()
    for side in ["left", "right", "top", "bottom"]:
        margin.add_theme_constant_override("margin_" + side, 14)
    panel.add_child(margin)
    var column := VBoxContainer.new()
    margin.add_child(column)
    var title := Label.new()
    title.text = "VELIN / CIVIC TERMINAL\nM0 native integration · actor 1"
    title.add_theme_font_size_override("font_size", 22)
    column.add_child(title)
    var buttons := HBoxContainer.new()
    column.add_child(buttons)
    _button(buttons, "Step day", func(): _receive(bridge.advance_days(1)))
    _button(buttons, "30 days", func(): _receive(bridge.advance_days(30)))
    _button(buttons, "Observe / pause", func(): observe = not observe)
    _button(column, "Apply / join Lantern Assembly", func(): _receive(bridge.join_organization(2)))
    status = Label.new()
    status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    column.add_child(status)
    terminal = RichTextLabel.new()
    terminal.custom_minimum_size = Vector2(440, 0)
    terminal.size_flags_vertical = Control.SIZE_EXPAND_FILL
    terminal.add_theme_font_size_override("normal_font_size", 17)
    column.add_child(terminal)
    var help := Label.new()
    help.text = "← / → orbit · Wheel zoom · + / − text size\nPublic information only. Reports are claims."
    column.add_child(help)

func _button(parent: Node, title: String, action: Callable) -> void:
    var button := Button.new()
    button.text = title
    button.pressed.connect(action)
    parent.add_child(button)

func _receive(encoded: String) -> void:
    var response: Dictionary = JSON.parse_string(encoded)
    if not response.get("ok", false):
        status.text = "Rejected: " + str(response.get("error", "Invalid native response"))
        return
    state = response.value
    status.text = "Day %d · actor: Mira Venn · Observe: %s" % [state.tick, observe]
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

func _refresh_presentation() -> void:
    var district: Dictionary = state.locations[0]
    var clinic: Dictionary = state.locations[1]
    var banner_material := controller_banner.material_override as StandardMaterial3D
    banner_material.albedo_color = Color(0.34, 0.45, 0.55) if district.controller == 1 else Color(0.62, 0.47, 0.29)
    # Welfare changes brightness independently from controller colors.
    clinic_material.albedo_color = Color(0.32, 0.36, 0.34).lerp(Color(0.66, 0.68, 0.56), float(clinic.welfare) / 100.0)
    # Community support remains independent from the current controller.
    support_marker.scale.x = 0.5 + float(district.support[1]) / 5000.0

func _process(delta: float) -> void:
    if bridge == null:
        return
    if observe:
        observe_elapsed += delta
        if observe_elapsed >= 1.0:
            observe_elapsed = 0.0
            _receive(bridge.advance_days(1))
    var direction := float(Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_LEFT))
    if direction != 0.0:
        orbit += direction * delta
        camera.position = Vector3(sin(orbit) * 25, 18, cos(orbit) * 25)
        camera.look_at(Vector3.ZERO)

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventMouseButton and event.pressed:
        if event.button_index == MOUSE_BUTTON_WHEEL_UP:
            camera.position *= 0.94
        elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
            camera.position *= 1.06
    if event is InputEventKey and event.pressed:
        var size := terminal.get_theme_font_size("normal_font_size")
        if event.keycode in [KEY_EQUAL, KEY_PLUS]:
            terminal.add_theme_font_size_override("normal_font_size", mini(size + 1, 28))
        elif event.keycode == KEY_MINUS:
            terminal.add_theme_font_size_override("normal_font_size", maxi(size - 1, 13))

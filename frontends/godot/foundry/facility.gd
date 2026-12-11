extends Node3D
## Geometry and lighting shared by Foundry test sessions.

const CONCRETE := preload("res://assets/industrial/concrete.png")
const TREAD := preload("res://assets/industrial/tread.png")
const BENCH := preload("res://assets/industrial/models/courtyard_bench.glb")
const FRAME := preload("res://assets/industrial/models/rowhouse_doorframe.glb")
const LOCKER := preload("res://assets/industrial/models/steel_locker.glb")
const WORKBENCH := preload("res://assets/industrial/models/workbench.glb")
const MONITOR := preload("res://assets/industrial/models/terminal_monitor.glb")
const LUMINAIRE := preload("res://assets/industrial/models/relay_worklight.glb")
const PRESS := preload("res://assets/foundry/fabrication_press.glb")
const Terminal = preload("res://yard_terminal.gd")

const SPAWN := Vector3(0, 0.03, 12.7)
const TERMINAL_CONTACT := Vector3(6.7, 0.57, -10.0)
const LOCKER_SLOT := Vector3(-13.7, 1.06, -6.8)

var materials: Dictionary
var terminal: Terminal
var environment: Environment
var sun: DirectionalLight3D
var work_lights: Array[OmniLight3D]

func build() -> void:
    _lighting()
    block(Vector3(0, -0.24, 2), Vector3(42, 0.48, 36), "#7b7f78", CONCRETE)
    block(Vector3(0, 0.011, -6.5), Vector3(17.6, 0.022, 14.5), "#676d69", CONCRETE, false)
    block(Vector3(-12, 0.013, -4.5), Vector3(5.8, 0.026, 10.7), "#777367", CONCRETE, false)
    block(Vector3(12, 0.013, -3.2), Vector3(5.8, 0.026, 8.3), "#756759", CONCRETE, false)
    _hall()
    _annexes()
    _courtyard()
    _control_room()

func _material(color: String, texture: Texture2D) -> StandardMaterial3D:
    var key := [color, texture]
    if not materials.has(key):
        var value := StandardMaterial3D.new()
        value.albedo_color = Color(color)
        value.roughness = 0.88
        if texture != null:
            value.albedo_texture = texture
            value.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
            value.uv1_triplanar = true
            value.uv1_scale = Vector3.ONE * 0.55
        materials[key] = value
    return materials[key]

func block(at: Vector3, size: Vector3, color: String, texture: Texture2D = null, solid := true, pitch := 0.0) -> MeshInstance3D:
    var node := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = size
    node.mesh = box
    node.material_override = _material(color, texture)
    add_child(node)
    node.position = at
    node.rotation.x = pitch
    if solid:
        _collision(node, Vector3.ZERO, size, &"metal" if texture == TREAD else &"concrete")
    return node

func _mesh(asset: PackedScene, at: Vector3, yaw := 0.0) -> void:
    var node := asset.instantiate() as Node3D
    add_child(node)
    node.position = at
    node.rotation.y = yaw

func label_at(text: String, at: Vector3, size := 0.009, yaw := 0.0) -> Label3D:
    var label := Label3D.new()
    label.text = text
    label.font_size = 30
    label.pixel_size = size
    label.outline_size = 4
    label.modulate = Color("#e1dec8")
    add_child(label)
    label.position = at
    label.rotation.y = yaw
    return label

func _hall() -> void:
    const WALL := "#8a9187"
    const TRIM := "#47544f"
    block(Vector3(0, 3.15, -14), Vector3(18, 6.3, 0.36), WALL, CONCRETE)
    for x in [-5.98, 5.98]:
        block(Vector3(x, 2.85, 1), Vector3(6.05, 5.7, 0.37), WALL, CONCRETE)
    block(Vector3(0, 4.93, 1), Vector3(18, 1.72, 0.38), WALL, CONCRETE)
    block(Vector3(0, 4.05, 1.29), Vector3(6.34, 0.23, 0.36), TRIM)
    block(Vector3(0, 6.25, -6.5), Vector3(18.5, 0.29, 15.5), "#535d56")
    for x in [-8.98, 8.98]:
        block(Vector3(x, 2.85, -9.93), Vector3(0.35, 5.7, 8.3), WALL, CONCRETE)
        block(Vector3(x, 2.85, -1.11), Vector3(0.35, 5.7, 4.24), WALL, CONCRETE)
        block(Vector3(x, 4.48, -4.37), Vector3(0.34, 2.5, 2.35), WALL, CONCRETE)
        block(Vector3(x, 0.42, 0.04), Vector3(0.50, 0.84, 1.58), TRIM)
    for z in [0.85, -3.7, -8.13, -12.56]:
        for x in [-8.68, 8.68]:
            block(Vector3(x, 2.92, z), Vector3(0.43, 5.85, 0.43), TRIM)
        block(Vector3(0, 5.72, z), Vector3(18, 0.43, 0.43), TRIM)
        block(Vector3(0, 5.98, z - 0.18), Vector3(17.4, 0.15, 0.12), "#8f7353", null, false)
    label_at("FOUNDRY 01", Vector3(0, 4.89, 1.23), 0.015)
    label_at("FABRICATION  /  RECEIVING", Vector3(0, 4.37, 1.24), 0.0065)
    for x in [-5.9, 5.9]:
        _clerestory(Vector3(x, 3.2, 1.215))
    for z in [-2.5, -8.2, -12.6]:
        _lamp(Vector3(-4.2, 5.46, z), Color("#e6bc89"), 1.55)
        _lamp(Vector3(4.0, 5.46, z), Color("#dac29a"), 1.38)
    for z in [-2.1, -3.2, -4.3, -5.4, -6.5]:
        block(Vector3(0, 0.029, z), Vector3(0.13, 0.013, 0.62), "#b0a375", null, false)
    for z in [-7.40, -11.85]:
        _mesh(PRESS, Vector3(-7.59, 0.024, z), PI * 0.5)
        _collision(self, Vector3(-7.59, 1.17, z), Vector3(1.40, 2.34, 3.28), &"metal")
        block(Vector3(-6.64, 0.03, z), Vector3(0.09, 0.014, 3.28), "#b09660", null, false)
    label_at("FABRICATION LINE", Vector3(-8.67, 2.91, -8.92), 0.0075, PI * 0.5)
    for x in [-6.6, -5.31, 0.0]:
        block(Vector3(x, 0.16, -10.18), Vector3(0.94, 0.32, 1.6), "#697361", TREAD)
    block(Vector3(-5.3, 0.126, -8.21), Vector3(2.42, 0.25, 1.35), "#5e6a62", TREAD)
    label_at("STEP DRILL", Vector3(-5.3, 0.84, -8.92), 0.005)

func _clerestory(at: Vector3) -> void:
    block(at, Vector3(4.2, 1.18, 0.16), "#424f4e", null, false)
    for offset in [-1.4, 0.0, 1.4]:
        block(at + Vector3(offset, 0, 0.10), Vector3(1.31, 1.03, 0.035), "#657e79", null, false)
        block(at + Vector3(offset, -0.12, 0.125), Vector3(1.25, 0.07, 0.02), "#91a29a", null, false)

func _annexes() -> void:
    const WALL := "#999087"
    for side in [-1, 1]:
        var x: float = 12.0 * side
        var back := -9.2 if side == -1 else -7.5
        var gate := -12.0 if side == -1 else 12.0
        block(Vector3(x, 1.62, back), Vector3(6.1, 3.24, 0.34), WALL, CONCRETE)
        block(Vector3(15.05 * side, 1.62, (back + 1.0) / 2.0), Vector3(0.33, 3.24, 1.0 - back), WALL, CONCRETE)
        block(Vector3(x, 3.25, (back + 1.0) / 2.0), Vector3(6.30, 0.27, 1.0 - back), "#545e55")
        for span in [-1.99, 1.99]:
            block(Vector3(gate + span, 1.41, 1), Vector3(2.11, 2.82, 0.32), WALL, CONCRETE)
        block(Vector3(gate, 2.97, 1), Vector3(6.23, 0.47, 0.34), WALL, CONCRETE)
        _mesh(FRAME, Vector3(gate, 0, 1.21))
        label_at("WORKSHOP" if side == -1 else "OFFICES", Vector3(gate, 2.77, 1.229), 0.008)
        _lamp(Vector3(gate, 2.9, -2.05), Color("#f1c891"), 0.93)
        _lamp(Vector3(gate, 2.9, back + 1.35), Color("#e6b987"), 0.93)
    _mesh(WORKBENCH, Vector3(-13.7, 0.02, -2.8), PI * 0.5)
    block(Vector3(-13.7, 0.48, -2.8), Vector3(0.72, 0.96, 1.81), "#555e56")
    _mesh(LOCKER, LOCKER_SLOT - Vector3(0, 1.06, 0))
    block(LOCKER_SLOT - Vector3(0, 0.65, 0), Vector3(0.98, 0.79, 0.63), "#505c55")
    label_at("TEMPORARY STORAGE", LOCKER_SLOT + Vector3(0, 0.60, 0.1), 0.0045)
    _mesh(WORKBENCH, Vector3(12.4, 0.02, -5.5))
    block(Vector3(12.4, 0.48, -5.5), Vector3(1.8, 0.96, 0.72), "#6b6852")
    label_at("FIRST AID", Vector3(10.3, 1.15, -5.5), 0.006)
    _mesh(BENCH, Vector3(10.3, 0.02, -5.5), PI * 0.5)
    block(Vector3(10.3, 0.23, -5.5), Vector3(0.44, 0.46, 1.72), "#5a654f")
    _clerestory(Vector3(12, 2.25, -7.29))

func _courtyard() -> void:
    _mesh(preload("res://guard_rail.tscn"), Vector3(15.9, 0.03, 12.6), PI * 0.5)
    block(Vector3(-17, 1.1, 9.5), Vector3(0.36, 2.2, 16.8), "#83897f", CONCRETE)
    block(Vector3(0, 0.81, 17.6), Vector3(34, 1.62, 0.42), "#879083", CONCRETE)
    block(Vector3(17, 1.1, 9.5), Vector3(0.36, 2.2, 16.8), "#83897f", CONCRETE)
    # Back boundary seals the service strip around the building.
    block(Vector3(0, 1.05, -15.85), Vector3(34.4, 2.1, 0.44), "#7b847a", CONCRETE)
    for x in [-17, 17]:
        block(Vector3(x, 1.05, -7.16), Vector3(0.36, 2.1, 16.75), "#83897f", CONCRETE)
    for x in [-1.85, 1.85]:
        block(Vector3(x, 0.023, 8.7), Vector3(0.12, 0.012, 14.6), "#b4a577", null, false)
    for x in [9.5, 15.9]:
        block(Vector3(x, 0.026, 9.65), Vector3(0.12, 0.012, 10.6), "#ad9d70", null, false)
    for z in [4.35, 14.95]:
        block(Vector3(12.7, 0.026, z), Vector3(6.5, 0.012, 0.12), "#a69a6f", null, false)
    block(Vector3(12.7, 1.3, 4.36), Vector3(3.1, 0.58, 0.14), "#48564d")
    label_at("VEHICLE TEST RESERVE", Vector3(12.7, 1.3, 4.45), 0.006)
    label_at("REST BENCH", Vector3(-8.2, 0.85, 3.7), 0.005)
    _mesh(BENCH, Vector3(-8.2, 0.02, 3.7))
    block(Vector3(-8.2, 0.24, 3.7), Vector3(1.72, 0.48, 0.43), "#596451")
    # Short inspection rack. The beam underside is 1.41 m above the floor.
    for x in [-14.4, -12.6]:
        for z in [8.8, 10.1]:
            block(Vector3(x, 0.73, z), Vector3(0.10, 1.46, 0.10), "#52625c")
    block(Vector3(-13.5, 1.47, 9.45), Vector3(1.95, 0.12, 1.45), "#786c4e", TREAD)
    label_at("INSPECTION RACK   /   1.41 m", Vector3(-13.5, 1.50, 10.19), 0.0038)
    for x in [-14.75, 14.76]:
        block(Vector3(x, 0.32, 2.2), Vector3(0.27, 0.64, 0.27), "#b49a66")
        block(Vector3(x, 0.64, 2.2), Vector3(0.28, 0.10, 0.28), "#474b41")
    for x in [-8.8, 8.8]:
        _lamp(Vector3(x, 3.78, 1.42), Color("#e1c59c"), 0.82)

func _control_room() -> void:
    block(Vector3(6.65, 0.28, -10.82), Vector3(4.25, 0.56, 4.1), "#646e63", TREAD)
    block(Vector3(6.65, 0.226, -7.92), Vector3(1.85, 0.14, 1.82), "#788073", TREAD, true, 0.30)
    for x in [4.55, 8.68]:
        block(Vector3(x, 1.51, -11.39), Vector3(0.18, 1.91, 2.98), "#777f72", CONCRETE)
        block(Vector3(x, 2.29, -9.15), Vector3(0.19, 0.17, 1.45), "#566960")
    block(Vector3(6.65, 2.95, -10.7), Vector3(4.44, 0.22, 4.54), "#4d5b53")
    label_at("CONTROL ROOM", Vector3(6.65, 2.65, -8.36), 0.008)
    _lamp(Vector3(6.67, 2.77, -11.25), Color("#e2af7b"), 1.05)
    _mesh(WORKBENCH, Vector3(6.7, 0.56, -11.65))
    block(Vector3(6.7, 1.04, -11.65), Vector3(1.8, 0.96, 0.73), "#646148")
    _mesh(MONITOR, Vector3(6.7, 1.55, -11.65), PI)
    terminal = Terminal.new()
    add_child(terminal)
    terminal.position = Vector3(6.7, 2.09, -9.92)
    terminal.screen = label_at("", Vector3(6.7, 1.873, -11.53), 0.0026)
    terminal.screen.modulate = Color("#b7e9be")
    terminal.look_at(terminal.screen.position)
    var pages: Array[Dictionary] = [
        {"text": "FOUNDRY 01\nFabrication hall ready\nVehicle apron reserved"},
        {"text": "TEST CONTROL\nF1 opens local controls\nTagged loads use marked pads"},
    ]
    terminal.configure_pages("FOUNDRY 01\nTEST CONTROL", pages)

func _lamp(at: Vector3, tint: Color, energy: float) -> void:
    _mesh(LUMINAIRE, at)
    var lens := block(at - Vector3.UP * 0.103, Vector3(1.27, 0.035, 0.11), "#f2cd96", null, false)
    var glow := lens.material_override.duplicate() as StandardMaterial3D
    glow.emission_enabled = true
    glow.emission = tint
    lens.material_override = glow
    var light := OmniLight3D.new()
    add_child(light)
    light.position = at - Vector3.UP * 0.23
    light.light_color = tint
    light.light_energy = energy
    light.omni_range = 7.3
    work_lights.append(light)

func _lighting() -> void:
    var world := WorldEnvironment.new()
    environment = Environment.new()
    environment.background_mode = Environment.BG_COLOR
    environment.background_color = Color("#78827f")
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color("#bac4bb")
    environment.ambient_light_energy = 0.66
    environment.fog_enabled = true
    environment.fog_light_color = Color("#878f85")
    environment.fog_density = 0.007
    environment.fog_sky_affect = 0.0
    world.environment = environment
    add_child(world)
    sun = DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-38, -41, 0)
    sun.light_color = Color("#e2dfc9")
    sun.light_energy = 0.74
    sun.shadow_enabled = true
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
    sun.directional_shadow_max_distance = 26.0
    add_child(sun)

func lights_on(on: bool) -> void:
    for light in work_lights:
        light.visible = on
    sun.light_energy = 0.74 if on else 0.35

func add_tagged_pads(inventory: Dictionary) -> void:
    for container: Dictionary in inventory.containers:
        var at := Vector3(container.at.x * 0.01, 0, container.at.z * 0.01)
        block(at + Vector3.UP * 0.10, Vector3(0.92, 0.20, 0.70), "#b29b68", TREAD)
        label_at(container.name.to_upper(), at + Vector3(0, 0.70, 0.27), 0.0040)

func batch_static_geometry() -> void:
    # Keep batches local so the render frustum can still cull rooms and annexes.
    var batches: Dictionary
    var members: Dictionary
    for node in find_children("*", "MeshInstance3D", true, false):
        var source := node as MeshInstance3D
        var transform_at := global_transform.affine_inverse() * source.global_transform
        var at := transform_at.origin
        var bay := Vector2i(floori((at.x + 8.5) / 17.0), floori((at.z - 1.5) / 15.0))
        for surface in source.mesh.get_surface_count():
            var material := source.get_active_material(surface)
            var key := [bay, material]
            if not batches.has(key):
                var builder := SurfaceTool.new()
                builder.begin(Mesh.PRIMITIVE_TRIANGLES)
                builder.set_material(material)
                batches[key] = builder
            var builder: SurfaceTool = batches[key]
            builder.append_from(source.mesh, surface, transform_at)
        members[source] = true
    for builder: SurfaceTool in batches.values():
        var batch := MeshInstance3D.new()
        batch.mesh = builder.commit()
        add_child(batch)
    for source: MeshInstance3D in members:
        source.mesh = null

func _collision(parent: Node3D, at: Vector3, size: Vector3, surface: StringName) -> void:
    var body := StaticBody3D.new()
    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = size
    collision.shape = shape
    body.add_child(collision)
    parent.add_child(body)
    body.position = at
    body.set_meta(&"surface", surface)

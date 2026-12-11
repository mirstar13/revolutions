extends Node3D
## Repeated rowhouses and an assembly courtyard built around the native quarter view.

const Doorframe := preload("res://assets/industrial/models/rowhouse_doorframe.glb")
const Workbench := preload("res://assets/industrial/models/workbench.glb")
const Worklight := preload("res://assets/industrial/models/relay_worklight.glb")
const YardTerminal = preload("res://yard_terminal.gd")

var model: Dictionary
var home_signs: Array[Label3D]
var terminals: Dictionary[String, YardTerminal]
var lamps := Node3D.new()
var shelves := StaticBody3D.new()
var geometry: Array

func build(yard: Node3D, snapshot: Dictionary) -> void:
    geometry = _plan(snapshot)
    yard._box(self, Vector3(-26.22, -0.25, 47.5), Vector3(18.0, 0.5, 17.0), "#696960", true)
    yard._box(self, Vector3(-26.6, 0.012, 47.0), Vector3(17.6, 0.024, 4.7), "#4e5551")
    yard._box(self, Vector3(-35.06, 1.55, 47.5), Vector3(0.35, 3.1, 17.0), "#62625a", true)
    for edge in [39.1, 55.9]:
        yard._box(self, Vector3(-26.2, 1.55, edge), Vector3(17.8, 3.1, 0.38), "#62625a", true)
    yard._box(self, Vector3(-17.2, 1.55, 41.45), Vector3(0.38, 3.1, 4.7), "#63685d", true)
    yard._box(self, Vector3(-17.2, 1.55, 53.1), Vector3(0.38, 3.1, 5.8), "#63685d", true)

    for home in snapshot.homes:
        var at := _point(home.at)
        _build_home(yard, at)
        home_signs.push_back(yard._sign("", at + Vector3(0, 2.78, 2.72)))
    _build_assembly(yard, _point(snapshot.lamps_station), _point(snapshot.shelves_station))
    yard._sign("CIVIC PLAZA  →", Vector3(-18.75, 2.83, 47.0))
    update_model(snapshot)

func _build_home(yard: Node3D, at: Vector3) -> void:
    const Wall := "#827d6a"
    yard._box(self, at + Vector3(0, 0.016, 0), Vector3(4.44, 0.032, 5.28), "#66675a")
    yard._box(self, at + Vector3(0, 1.53, -2.57), Vector3(4.44, 3.06, 0.32), Wall, true)
    for side in [-1, 1]:
        yard._box(self, at + Vector3(side * 2.08, 1.53, 0), Vector3(0.28, 3.06, 5.20), Wall, true)
        yard._box(self, at + Vector3(side * 1.54, 1.53, 2.56), Vector3(1.36, 3.06, 0.31), Wall, true)
    yard._box(self, at + Vector3(0, 2.83, 2.56), Vector3(1.76, 0.46, 0.31), Wall, true)
    yard._box(self, at + Vector3(0, 3.16, 0), Vector3(4.72, 0.25, 5.55), "#475651", true)
    var frame := Doorframe.instantiate() as Node3D
    frame.position = at + Vector3(0, 0, 2.71)
    add_child(frame)
    yard._box(self, at + Vector3(-1.28, 0.29, -1.17), Vector3(1.12, 0.47, 1.85), "#514e40", true)
    yard._box(self, at + Vector3(-1.28, 0.56, -1.17), Vector3(1.05, 0.16, 1.83), "#9d9681")
    yard._box(self, at + Vector3(-1.28, 0.67, -1.77), Vector3(0.76, 0.10, 0.42), "#c2bb9d")
    yard._box(self, at + Vector3(1.57, 0.42, -1.67), Vector3(0.72, 0.72, 0.94), "#52675e", true)
    yard._box(self, at + Vector3(0, 1.58, -2.39), Vector3(0.83, 0.64, 0.05), "#b3a789")

func _build_assembly(yard: Node3D, lamps_at: Vector3, shelves_at: Vector3) -> void:
    yard._box(self, Vector3(-26.6, 1.59, 55.6), Vector3(14.1, 3.18, 0.32), "#7b806b", true)
    yard._box(self, Vector3(-26.6, 3.31, 52.75), Vector3(14.4, 0.26, 5.8), "#536760", true)
    for x in [-33.7, -19.5]:
        yard._box(self, Vector3(x, 1.63, 50.1), Vector3(0.36, 3.27, 0.38), "#455751", true)
    yard._sign("WORKERS' ASSEMBLY", Vector3(-26.6, 2.95, 50.0))
    for point in [lamps_at, shelves_at]:
        var table := Workbench.instantiate() as Node3D
        table.position = point + Vector3(0, 0, 0.34)
        add_child(table)
        yard._collision_box(self, point + Vector3(0, 0.47, 0.34), Vector3(1.8, 0.94, 0.70))
    _build_terminal(yard, "WorkshopLamps", lamps_at)
    _build_terminal(yard, "MeetingShelves", shelves_at)

    add_child(lamps)
    for x in [-29.4, -23.8]:
        var fixture := Worklight.instantiate() as Node3D
        fixture.position = Vector3(x, 3.14, 53.4)
        lamps.add_child(fixture)
        var tube: MeshInstance3D = yard._box(lamps, fixture.position + Vector3.DOWN * 0.102, Vector3(1.28, 0.045, 0.10), "#f1dfb8")
        var material := tube.material_override as StandardMaterial3D
        material.emission_enabled = true
        material.emission = Color("#eee0bc")
        var light := OmniLight3D.new()
        light.position = fixture.position + Vector3.DOWN * 0.29
        light.light_color = Color("#f1dfb8")
        light.light_energy = 1.05
        light.omni_range = 5.3
        lamps.add_child(light)

    add_child(shelves)
    for level in [0.18, 0.64, 1.10, 1.56]:
        yard._box(shelves, Vector3(-26.8, level, 55.05), Vector3(2.42, 0.08, 0.73), "#b0a381")
    for x in [-27.96, -25.64]:
        yard._box(shelves, Vector3(x, 0.85, 55.05), Vector3(0.10, 1.7, 0.81), "#4f6056")
    yard._collision_box(shelves, Vector3(-26.8, 0.85, 55.05), Vector3(2.50, 1.70, 0.81))

func _build_terminal(yard: Node3D, action: String, at: Vector3) -> void:
    yard._box(self, at + Vector3(0, 1.34, 0.56), Vector3(1.37, 0.67, 0.18), "#293e38")
    var terminal := YardTerminal.new()
    terminal.position = at + Vector3(0, 1.53, -1.02)
    terminal.screen = yard._sign("", at + Vector3(0, 1.34, 0.45))
    terminal.screen.font_size = 27
    terminal.screen.pixel_size = 0.0035
    terminal.screen.modulate = Color("#d0edcd")
    add_child(terminal)
    terminal.look_at(terminal.screen.global_position)
    terminals[action] = terminal

func _point(point: Dictionary) -> Vector3:
    return Vector3(point.x * 0.01, 0.0, point.z * 0.01)

func _plan(snapshot: Dictionary) -> Array:
    return [snapshot.lamps_station, snapshot.shelves_station, snapshot.homes.map(func(home: Dictionary) -> Dictionary: return home.at)]

func same_plan(snapshot: Dictionary) -> bool:
    return geometry == _plan(snapshot)

func update_model(snapshot: Dictionary) -> void:
    model = snapshot
    for index in range(home_signs.size()):
        home_signs[index].text = "YOUR HOME" if model.homes[index].has("resident") else "RESIDENCE %02d" % (index + 1)
    var deadline := "Closes day %d" % model.closes_day if model.resolution == null else "Voting closed"
    if model.resolution == null and not model.can_vote:
        if model.own_vote != null:
            deadline += "\nBallot recorded"
        elif model.homes.any(func(home: Dictionary) -> bool: return home.has("resident")):
            deadline += "\nWorkshop contribution required"
        else:
            deadline += "\nReserved for quarter residents"
    terminals.WorkshopLamps.configure("WORKSHOP LAMPS\n%d votes · %s" % [model.lamps_votes, deadline], "Vote for lamps", model.can_vote)
    terminals.MeetingShelves.configure("MEETING SHELVES\n%d votes · %s" % [model.shelves_votes, deadline], "Vote for shelves", model.can_vote)
    var built: String = model.resolution.get("Built", "") if model.resolution is Dictionary else ""
    lamps.visible = built == "WorkshopLamps"
    shelves.visible = built == "MeetingShelves"
    for node in shelves.get_children():
        if node is CollisionShape3D:
            node.set_deferred("disabled", not shelves.visible)
    for node in lamps.get_children():
        if node is OmniLight3D:
            node.visible = lamps.visible

func contains(at: Vector3) -> bool:
    return at.x < -17.2 and at.z >= 39.0 and at.z <= 56.0

func _at(yard: Node3D, point: Dictionary) -> bool:
    var target := _point(point)
    return yard._near(target, model.use_cm * 0.01) and yard._visible_target(target)

func contact(yard: Node3D) -> String:
    if _at(yard, model.lamps_station):
        return "WorkshopLamps"
    if _at(yard, model.shelves_station):
        return "MeetingShelves"
    for home in model.homes:
        if home.has("resident") and _at(yard, home.at):
            return "ReadQuarterNotice"
    return ""

func status() -> String:
    if model.resolution is Dictionary:
        return "Workshop lamps installed" if model.resolution.Built == "WorkshopLamps" else "Meeting shelves installed"
    if model.resolution == "NoQuorum":
        return "Assembly closed · quorum not reached"
    if model.resolution == "ReserveShort":
        return "Assembly closed · reserve supplies unavailable"
    if model.own_vote != null:
        return "Ballot recorded · closes on day %d" % model.closes_day
    return "Assembly vote closes on day %d" % model.closes_day

func notice() -> String:
    if model.resolution != null or model.own_vote != null:
        return status()
    if model.can_vote:
        return "Workshop contribution credited · choose a project at the assembly"
    return "Complete a paid workshop shift, then vote at the assembly"

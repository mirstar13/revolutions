extends Node3D
## Repeated rowhouses and an assembly courtyard built around the native quarter view.

const Doorframe := preload("res://assets/industrial/models/rowhouse_doorframe.glb")
const Workbench := preload("res://assets/industrial/models/workbench.glb")
const Worklight := preload("res://assets/industrial/models/relay_worklight.glb")
const LampHum := preload("res://assets/industrial/relay_hum.wav")
const Bed := preload("res://assets/industrial/models/rowhouse_bed.glb")
const Bench := preload("res://assets/industrial/models/courtyard_bench.glb")
const Monitor := preload("res://assets/industrial/models/terminal_monitor.glb")
const LocalAmbience = preload("res://local_ambience.gd")
const YardTerminal = preload("res://yard_terminal.gd")

var model: Dictionary
var home_signs: Array[Label3D]
var terminals: Dictionary[String, YardTerminal]
var lamps := Node3D.new()
var shelves := StaticBody3D.new()
var geometry: Array
var lending: Dictionary
var lending_root: Node3D
var cooperative: Dictionary
var cooperative_root: Node3D
var assembly_hum := LocalAmbience.new()

func build(yard: Node3D, snapshot: Dictionary) -> void:
    geometry = _plan(snapshot)
    yard._box(self, Vector3(-26.22, -0.25, 47.5), Vector3(18.0, 0.5, 17.0), "#696960", true)
    yard._box(self, Vector3(-26.6, 0.012, 47.0), Vector3(17.6, 0.024, 4.7), "#4e5551")
    yard._box(self, Vector3(-35.06, 1.55, 47.5), Vector3(0.35, 3.1, 17.0), "#62625a", true)
    for edge in [39.1, 55.9]:
        if edge<40 and yard.connected:
            for x in [-32.5,-18.14]:
                yard._box(self,Vector3(x,1.55,edge),Vector3(5 if x<-30 else 1.8,3.1,.38),"#62625a",true)
            continue
        yard._box(self, Vector3(-26.2, 1.55, edge), Vector3(17.8, 3.1, 0.38), "#62625a", true)
    yard._box(self, Vector3(-17.2, 1.55, 41.45), Vector3(0.38, 3.1, 4.7), "#63685d", true)
    yard._box(self, Vector3(-17.2, 1.55, 53.1), Vector3(0.38, 3.1, 5.8), "#63685d", true)
    var bench := Bench.instantiate() as Node3D
    bench.position = Vector3(-34.35, 0, 47.4)
    bench.rotation.y = PI / 2.0
    add_child(bench)
    yard._collision_box(self, bench.position + Vector3.UP * 0.25, Vector3(0.46, 0.5, 1.76))

    for home in snapshot.homes:
        var at := _point(home.at)
        if yard.connected and home_signs.size() < 2:
            var label := _sign(yard,self,"",Vector3(-24.6,2.4+3.2*home_signs.size(),44.87))
            label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
            label.pixel_size = .004
            home_signs.push_back(label)
        else:
            _build_home(yard, at)
            home_signs.push_back(_sign(yard, self, "", at + Vector3(0, 2.78, 2.97)))
    _build_assembly(yard, _point(snapshot.lamps_station), _point(snapshot.shelves_station))
    if yard.connected:
        # Fixed on the teal beam over the east passage.
        var way := _sign(yard,self,"CIVIC PLAZA   ↑",Vector3(-17.53,4,47))
        way.billboard = BaseMaterial3D.BILLBOARD_DISABLED
        way.double_sided = false
        way.rotation.y = -PI*.5
        way.pixel_size = .009
        way.outline_size = 1
        way.modulate = Color("#fff0c8")
    else:
        _sign(yard, self, "CIVIC PLAZA  →", Vector3(-18.75, 2.83, 47.0))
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
    var bed := Bed.instantiate() as Node3D
    bed.position = at + Vector3(-1.28, 0.016, -1.17)
    add_child(bed)
    yard._collision_box(self, bed.position + Vector3.UP * 0.29, Vector3(1.12, 0.58, 1.85))
    yard._box(self, at + Vector3(1.57, 0.42, -1.67), Vector3(0.72, 0.72, 0.94), "#52675e", true)
    yard._box(self, at + Vector3(0, 1.58, -2.39), Vector3(0.83, 0.64, 0.05), "#b3a789")

func _build_assembly(yard: Node3D, lamps_at: Vector3, shelves_at: Vector3) -> void:
    yard._box(self, Vector3(-26.6, 1.59, 55.6), Vector3(14.1, 3.18, 0.32), "#7b806b", true)
    yard._box(self, Vector3(-26.6, 3.31, 52.75), Vector3(14.4, 0.26, 5.8), "#536760", true)
    for x in [-33.7, -19.5]:
        yard._box(self, Vector3(x, 1.63, 50.1), Vector3(0.36, 3.27, 0.38), "#455751", true)
    if not yard.connected:
        _sign(yard, self, "WORKERS' ASSEMBLY", Vector3(-26.6, 2.95, 50.0))
    for point in [lamps_at, shelves_at]:
        var table := Workbench.instantiate() as Node3D
        table.position = point + Vector3(0, 0, 0.34)
        add_child(table)
        yard._collision_box(self, point + Vector3(0, 0.47, 0.34), Vector3(1.8, 0.94, 0.70))
    _build_terminal(yard, self, "WorkshopLamps", lamps_at)
    _build_terminal(yard, self, "MeetingShelves", shelves_at)

    # Only the permanent rowhouses, desks and their housings exist so far.
    # The elected improvement, lending terminals and signs remain independent.
    var paint := {}
    for node: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
        if node.mesh is BoxMesh and node.material_override is StandardMaterial3D:
            var tint: Color = node.material_override.albedo_color
            if not paint.has(tint): paint[tint] = node.material_override
            node.material_override = paint[tint]
    preload("static_mesh_batches.gd").build(self)
    for node: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
        if not node.mesh: node.free()

    add_child(lamps)
    assembly_hum.position = Vector3(-26.6, 2.6, 53.4)
    assembly_hum.configure(LampHum, 1.8, 8.0)
    lamps.add_child(assembly_hum)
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
        light.light_color = Color("#ffd299")
        light.light_energy = 1.65
        light.omni_range = 5.3
        lamps.add_child(light)
        # The funded circuit also lights the fascia facing the court.
        var enamel: MeshInstance3D = yard._box(lamps, Vector3(x, 3.17, 49.84), Vector3(1.7, .23, .24), "#3c514d")
        var pilot: MeshInstance3D = yard._box(enamel, Vector3(0, -.046, -.128), Vector3(1.44, .092, .04), "#ffd697")
        pilot.material_override.emission_enabled = true
        pilot.material_override.emission = Color("#ffc276")

    add_child(shelves)
    for level in [0.18, 0.64, 1.10, 1.56]:
        yard._box(shelves, Vector3(-26.8, level, 55.05), Vector3(2.42, 0.08, 0.73), "#b0a381")
    for x in [-27.96, -25.64]:
        yard._box(shelves, Vector3(x, 0.85, 55.05), Vector3(0.10, 1.7, 0.81), "#4f6056")
    yard._collision_box(shelves, Vector3(-26.8, 0.85, 55.05), Vector3(2.50, 1.70, 0.81))

func _sign(yard: Node3D, parent: Node3D, text: String, at: Vector3) -> Label3D:
    var sign: Label3D = yard._sign(text, at)
    sign.reparent(parent)
    return sign

func _build_terminal(yard: Node3D, parent: Node3D, action: String, at: Vector3) -> void:
    var housing := Monitor.instantiate() as Node3D
    housing.position = at + Vector3(0, 1.005, 0.56)
    parent.add_child(housing)
    var terminal := YardTerminal.new()
    terminal.position = at + Vector3(0, 1.53, -1.02)
    terminal.screen = _sign(yard, parent, "", at + Vector3(0, 1.34, 0.43))
    terminal.screen.billboard = BaseMaterial3D.BILLBOARD_DISABLED
    terminal.screen.rotation.y = PI
    terminal.screen.font_size = 27
    terminal.screen.pixel_size = 0.0028
    terminal.screen.outline_size = 4
    terminal.screen.modulate = Color("#d0edcd")
    parent.add_child(terminal)
    terminal.look_at(terminal.screen.global_position)
    terminals[action] = terminal

func update_lending(yard: Node3D, view: Dictionary) -> void:
    if lending_root != null and (view.is_empty() or view.station != lending.station or view.deputy_station != lending.deputy_station):
        if yard.focused_action in ["LendingOffice", "LendingDeputy"]:
            yard.close_console()
        terminals.erase("LendingOffice")
        terminals.erase("LendingDeputy")
        remove_child(lending_root)
        lending_root.queue_free()
        lending_root = null
    lending = view
    if view.is_empty():
        return
    if lending_root == null:
        lending_root = Node3D.new()
        add_child(lending_root)
        for action in ["LendingOffice", "LendingDeputy"]:
            var at := _point(view.station if action == "LendingOffice" else view.deputy_station)
            yard._box(lending_root, at + Vector3(0, 0.51, 0.52), Vector3(1.18, 1.02, 0.50), "#52675e", true)
            _build_terminal(yard, lending_root, action, at)
    terminals.LendingOffice.configure("LENDING OFFICE\n" + lending_status(), _lending_label(view.office_action), view.office_action != null)
    var deputy: String = "No lending deputy" if view.deputy_name == null else "Deputy · " + str(view.deputy_name)
    terminals.LendingDeputy.configure("LENDING DELEGATION\n" + deputy, _lending_label(view.deputy_action), view.deputy_action != null)

func _lending_label(action: Variant) -> String:
    if action is String:
        match action:
            "Volunteer":
                return "Volunteer for office"
            "RevokeDelegate":
                return "Revoke delegation"
    if action is Dictionary:
        if action.has("Delegate"):
            return "Delegate to %s" % lending.candidate_name
        if action.has("SetPublic"):
            return "Open visitor lending" if action.SetPublic.open else "Close visitor lending"
    return ""

func lending_status() -> String:
    if lending.holder_name == null:
        return "Vacant\nWorkshop contribution required"
    var access := "Visitors welcome" if lending.public_lending else "Residents only"
    return "%s · until day %d\n%s" % [lending.holder_name, lending.ends, access]

func lending_action(station: String) -> Variant:
    var action: Variant = lending.office_action if station == "LendingOffice" else lending.deputy_action
    if action is Dictionary and action.has("Delegate"):
        return {"Delegate": {"to": int(action.Delegate.to)}}
    return action

func update_cooperative(yard: Node3D, view: Dictionary) -> void:
    if cooperative_root != null and (view.is_empty() or view.station != cooperative.station):
        if yard.focused_action == "CooperativeRegistry":
            yard.close_console()
        terminals.erase("CooperativeRegistry")
        remove_child(cooperative_root)
        cooperative_root.queue_free()
        cooperative_root = null
    cooperative = view
    if view.is_empty():
        return
    if cooperative_root == null:
        cooperative_root = Node3D.new()
        add_child(cooperative_root)
        var at := _point(view.station)
        yard._box(cooperative_root, at + Vector3(0, 0.51, 0.52), Vector3(1.18, 1.02, 0.50), "#697052", true)
        _build_terminal(yard, cooperative_root, "CooperativeRegistry", at)
    var labels := {
        "Found": "Register the co-op",
        "Join": "Join the co-op",
        "Leave": "Close the co-op" if view.members == 1 else "Leave the co-op",
    }
    var readout: String = view.name.to_upper() + "\n" + cooperative_status()
    terminals.CooperativeRegistry.configure(readout, labels.get(view.action, ""), view.action != null,
        "CHARTER\nLocal workshop work\nqualifies residents.\nLast member closes it.")

func cooperative_status() -> String:
    match cooperative.phase:
        "Proposed":
            return "Ready to register" if cooperative.action == "Found" else "Workshop contribution required"
        "Active":
            return "1 member" if cooperative.members == 1 else "%d members" % cooperative.members
        "Dissolved":
            return "Closed · record retained"
    return ""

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
    assembly_hum.set_level(-29.0 if lamps.visible else LocalAmbience.SILENCE)
    shelves.visible = built == "MeetingShelves"
    for node in shelves.get_children():
        if node is CollisionShape3D:
            node.set_deferred("disabled", not shelves.visible)
    for node in lamps.get_children():
        if node is OmniLight3D:
            node.visible = lamps.visible

func contains(at: Vector3) -> bool:
    return at.x < -17.2 and at.z >= 39.0 and at.z <= 56.0

func _at(yard: Node3D, point: Dictionary, radius_cm: float) -> bool:
    var target := _point(point)
    return yard._near(target, radius_cm * 0.01) and yard._visible_target(target)

func contact(yard: Node3D) -> String:
    if _at(yard, model.lamps_station, model.use_cm):
        return "WorkshopLamps"
    if _at(yard, model.shelves_station, model.use_cm):
        return "MeetingShelves"
    if not lending.is_empty():
        if _at(yard, lending.station, lending.use_cm):
            return "LendingOffice"
        if _at(yard, lending.deputy_station, lending.use_cm):
            return "LendingDeputy"
    if not cooperative.is_empty() and _at(yard, cooperative.station, cooperative.use_cm):
        return "CooperativeRegistry"
    for home in model.homes:
        if home.has("resident") and _at(yard, home.at, model.use_cm):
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

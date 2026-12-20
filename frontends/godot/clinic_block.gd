extends Node3D
## Street geometry and clinic presentation shared by both encounter routes.

const StreetResident = preload("res://street_resident.gd")
const WorkshopStations = preload("res://workshop_stations.gd")
const CivicPlaza = preload("res://civic_plaza.gd")
const EastQuay = preload("res://east_quay.gd")
const WorkersQuarter = preload("res://workers_quarter.gd")
const CrateModel := preload("res://assets/industrial/models/supply_crate.glb")
var quay: EastQuay
var plaza: CivicPlaza
var quarter: WorkersQuarter
var back_wall := StaticBody3D.new()
var workshop: WorkshopStations
var street_residents: Dictionary = {}
var street_paused := false
var courtyard := {}
var walkers := {}

var model: Dictionary
var status_sign: Label3D
var status_light: MeshInstance3D
var crate_model: Node3D
var intake: Vector3
var loading_bay: Vector3

func build(yard: Node3D, snapshot: Dictionary) -> void:
    model = snapshot
    intake = _point(model.layout.intake)
    loading_bay = _point(model.layout.loading_bay)
    yard._box(self, Vector3(0, -0.25, 21.3), Vector3(35.0, 0.5, 26.4), "#555b58", true)
    yard._box(self, Vector3(0, 0.006, 17.0), Vector3(34.6, 0.012, 5.3), "#3c4849")
    yard._box(self, Vector3(0, 0.014, 11.6), Vector3(2.4, 0.028, 8.0), "#766f5b")
    for x in [-17.2, 17.2]:
        yard._box(self, Vector3(x, 1.65, 21.2), Vector3(0.45, 3.3, 26.4), "#54615c", true)
    add_child(back_wall)
    yard._box(back_wall, Vector3(0, 1.8, 34.2), Vector3(34.6, 3.6, 0.44), "#596564", true)
    for x in [-13.0, 13.0]:
        yard._box(self, Vector3(x, 2.8, 24), Vector3(6, 5.6, 7.6), "#777a6e", true)
        yard._box(self, Vector3(x, 3.45, 20.15), Vector3(4.5, 0.72, 0.12), "#b0a380")
        yard._box(self, Vector3(x, 0.6, 13), Vector3(3.2, 1.2, 0.85), "#53655c", true)
    if not yard.connected:
        yard._box(self, intake + Vector3(0, 2.05, 4.4), Vector3(9.2, 4.1, 6), "#7b867d", true)
        yard._box(self, intake + Vector3(0, 2.6, 0.6), Vector3(5.8, 0.22, 3.0), "#718b7f")
        yard._box(self, intake + Vector3(0, 0.45, 0.25), Vector3(2.2, 0.9, 0.5), "#51625d", true)
    var panel := Vector3(-.2,1.97,25.64) if yard.connected else intake + Vector3(0,1.97,.51)
    status_light = yard._box(self, panel + Vector3(0,-.32,-.16), Vector3(1.05, 0.33, 0.19), "#dfac68")
    status_sign = yard._sign("", panel)
    status_sign.reparent(self)
    status_sign.billboard = BaseMaterial3D.BILLBOARD_DISABLED
    status_sign.rotation.y = PI
    status_sign.pixel_size = .0046 if yard.connected else .0054
    status_sign.outline_size = 2

    yard._sign("WORKSHOP LOADING BAY", loading_bay + Vector3.UP * 1.85).reparent(self)
    yard._box(self, loading_bay + Vector3.UP * 0.17, Vector3(1.35, 0.34, 1.04), "#666056")
    crate_model = CrateModel.instantiate() as Node3D
    crate_model.position = loading_bay + Vector3.UP * 0.34
    add_child(crate_model)
    update_model(model)

func _point(point: Dictionary) -> Vector3:
    return Vector3(point.x * 0.01, 0.0, point.z * 0.01)

func update_model(snapshot: Dictionary) -> void:
    model = snapshot
    var material := status_light.material_override as StandardMaterial3D
    material.albedo_color = Color("#82dcb1") if model.service_ready else Color("#dcaa65")
    material.emission_enabled = true
    material.emission = material.albedo_color * 0.45
    status_sign.text = "INTAKE OPEN · %d UNITS" % model.clinic_stock if model.service_ready else "LIMITED SERVICE · SUPPLY SHORTAGE"
    crate_model.visible = model.parcel_available

func update_neighborhood(view: Dictionary, looks := {}, staff := {}, entry := {}) -> void:
    var observed := {}
    courtyard.clear()
    walkers.clear()
    for resident in view.get("street", []):
        var id := int(resident.id)
        if staff.has(id):
            if resident.has("talk_cm"): courtyard[id] = resident
            continue
        observed[id] = true
        var node := street_residents.get(id) as StreetResident
        var look: Dictionary = looks.get(str(id),{})
        if node != null and node.figure.appearance != look:
            node.free()
            node = null
        if node == null:
            node = StreetResident.new()
            node.set_meta("person_id", id)
            if looks.has(str(id)): node.set_meta("look",looks[str(id)])
            node.paused = street_paused
            add_child(node)
            street_residents[id] = node
        node.assign(resident,entry)
    for id in street_residents.keys():
        if not observed.has(id):
            var node := street_residents[id] as StreetResident
            remove_child(node)
            node.queue_free()
            street_residents.erase(id)

func set_street_paused(value: bool) -> void:
    street_paused = value
    for node in street_residents.values():
        node.paused = value

func courtyard_contact(yard: Node3D) -> Node3D:
    if quarter == null or not quarter.contains(yard.pawn.position):
        return null
    var closest: Node3D
    var best := INF
    for candidate in street_residents.values()+walkers.values():
        if candidate.talk_radius <= 0.0 or not yard._near(candidate.global_position, candidate.talk_radius):
            continue
        var distance: float = yard.pawn.global_position.distance_squared_to(candidate.global_position)
        if distance < best and yard._visible_target(candidate.global_position):
            closest = candidate
            best = distance
    return closest

func update_workshop(yard: Node3D, view: Dictionary) -> void:
    if workshop != null and (view.is_empty() or workshop.model.layout != view.layout):
        remove_child(workshop)
        workshop.queue_free()
        workshop = null
    if view.is_empty():
        return
    if workshop == null:
        workshop = WorkshopStations.new()
        add_child(workshop)
        workshop.build(yard, view)
    else:
        workshop.update_model(view)

func update_civic(yard: Node3D, view: Dictionary, orgs: Array, memberships: Array) -> void:
    if plaza != null and (view.is_empty() or plaza.model.layout != view.layout):
        remove_child(plaza)
        plaza.queue_free()
        plaza = null
    back_wall.visible = view.is_empty()
    for node in back_wall.get_children():
        if node is CollisionShape3D:
            node.set_deferred("disabled", not view.is_empty())
    if view.is_empty():
        return
    if plaza == null:
        plaza = CivicPlaza.new()
        add_child(plaza)
        plaza.build(yard, view, orgs, memberships)
    else:
        plaza.update_model(view, memberships, orgs)

func update_waterfront(yard: Node3D, view: Dictionary) -> void:
    if quay != null and (view.is_empty() or quay.model.layout != view.layout):
        remove_child(quay)
        quay.queue_free()
        quay = null
    if plaza != null:
        plaza.set_quay_access(not view.is_empty())
    if view.is_empty():
        return
    if quay == null:
        quay = EastQuay.new()
        add_child(quay)
        quay.build(yard, view)
    else:
        quay.update_model(view)

func update_quarter(yard: Node3D, view: Dictionary) -> void:
    if quarter != null and (view.is_empty() or not quarter.same_plan(view)):
        remove_child(quarter)
        quarter.queue_free()
        quarter = null
    if plaza != null:
        plaza.set_quarter_access(not view.is_empty())
    if view.is_empty():
        return
    if quarter == null:
        quarter = WorkersQuarter.new()
        add_child(quarter)
        quarter.build(yard, view)
    else:
        quarter.update_model(view)

func contact(yard: Node3D) -> String:
    if not yard.connected and yard._near(intake, model.use_cm * 0.01) and yard._visible_target(intake):
        if yard.companion_at_intake():
            return "DeliverTogether"
        if model.carrying > 0:
            return "DeliverParcel"
        if model.relief == null and not model.briefed:
            return "AskClinic"
    if model.briefed and model.parcel_available and yard._near(loading_bay, model.use_cm * 0.01) and yard._visible_target(loading_bay):
        return "TakeParcel"
    if quarter != null:
        var action := quarter.contact(yard)
        if not action.is_empty():
            return action
    if quay != null:
        var action := quay.contact(yard)
        if not action.is_empty():
            return action
    return workshop.contact(yard) if workshop != null else ""

func objective(yard_model: Dictionary, companion_model: Dictionary = {}) -> String:
    if companion_model.get("carrying", false):
        return "Meet %s at the clinic intake to deliver together." % companion_model.name
    if model.carrying > 0:
        return "Bring the parcel to Canal Clinic."
    if model.relief == "HandDelivery":
        return "You resupplied Canal Clinic."
    if model.relief == "CivicReserve":
        return "The civic reserve resupplied Canal Clinic."
    if model.relief == "Courier":
        return "The district courier resupplied Canal Clinic."
    if not model.briefed:
        return "Speak to Canal Clinic intake under the red cross."
    if model.parcel_available:
        return "Collect the parcel at the workshop loading bay."
    if yard_model.route == null:
        return "Clear the automaton or use the side console."
    if not yard_model.gate_open:
        return "Open the service gate."
    if yard_model.get("cartridge") == "AtRack":
        return "Collect the relay cartridge from the rack inside the gate."
    if yard_model.get("cartridge") == "Carried":
        return "Install the cartridge at the relay controls."
    return "Restore the relay to release clinic supplies."

extends Node3D
## Physical desks and a civic terminal for the registry, stewardship and clinic reserve.

const FactionAppearance = preload("res://faction_appearance.gd")
const Bench := preload("res://assets/industrial/models/courtyard_bench.glb")
const STATUS := {
    "JoinCircle": "Join the Civic Circle at its desk.",
    "Contribute": "Complete a workshop shift or help deliver the clinic parcel.",
    "Request": "E  Request stewardship",
    "Occupied": "Stewardship is unavailable.",
    "Release": "E  Dispatch clinic reserve",
    "InTransit": "Clinic shipment already in transit.",
    "ClinicSupplied": "Clinic has enough stock for now.",
    "ReserveLow": "Reserve has less than one batch.",
    "CourierUnavailable": "Workshop courier unavailable.",
}

var model: Dictionary
var memberships: Array
var desks: Array[Dictionary]
var terminal: Vector3
var screen: Label3D
const YardTerminal = preload("res://yard_terminal.gd")
var reader: YardTerminal
var control_sign: Label3D
var support_strip: MeshInstance3D
var organizations: Array
var east_gate := StaticBody3D.new()
var quay_sign: Label3D
var west_gate := StaticBody3D.new()
var quarter_sign: Label3D
const Resident = preload("res://street_resident.gd")
var steward: Resident

# A public office projection. Control and scheduled street paths take priority.
func show_steward(look: Dictionary) -> void:
    var id := int(model.steward)
    if steward and (steward.get_meta("person_id") != id or steward.figure.appearance != look):
        steward.free()
        steward = null
    if steward or look.is_empty():
        return
    steward = Resident.new()
    steward.set_meta("person_id",id)
    steward.set_meta("look",look)
    steward.route_motion = false
    steward.position = terminal + Vector3(1.38,0,0.12)
    steward.rotation.y = 0.32
    steward.label.text = model.steward_name
    add_child(steward)

func build(yard: Node3D, snapshot: Dictionary, orgs: Array, member_ids: Array) -> void:
    organizations = orgs
    terminal = _point(snapshot.layout.terminal)

    yard._box(self, Vector3(0, -0.25, 45.9), Vector3(35, 0.5, 24.0), "#656d65", true)
    yard._box(self, Vector3(-17.2, 1.65, 38.85), Vector3(0.45, 3.3, 9.9), "#59645e", true)
    yard._box(self, Vector3(-17.2, 1.65, 54.05), Vector3(0.45, 3.3, 7.7), "#59645e", true)
    add_child(west_gate)
    yard._box(west_gate, Vector3(-17.2, 1.65, 47.0), Vector3(0.45, 3.3, 6.4), "#59645e", true)
    quarter_sign = _sign("←  WORKERS' QUARTER", Vector3(-16.4, 2.85, 47.0), 28)
    quarter_sign.hide()
    yard._box(self, Vector3(17.2, 1.65, 38.45), Vector3(0.45, 3.3, 9.1), "#59645e", true)
    yard._box(self, Vector3(17.2, 1.65, 56.0), Vector3(0.45, 3.3, 3.8), "#59645e", true)
    add_child(east_gate)
    yard._box(east_gate, Vector3(17.2, 1.65, 48.375), Vector3(0.45, 3.3, 10.75), "#59645e", true)
    quay_sign = _sign("EAST QUAY  →", Vector3(15.7, 2.85, 47.15), 28)
    quay_sign.hide()
    yard._box(self, Vector3(0, 1.7, 57.65), Vector3(34.5, 3.4, 0.45), "#59645e", true)
    yard._box(self, terminal + Vector3(0, 2.45, 3.52), Vector3(11.9, 4.9, 6), "#746f60", true)
    yard._box(self, terminal + Vector3(0, 3.43, -0.22), Vector3(10.0, 0.32, 2.4), "#555f56")
    yard._box(self, terminal + Vector3(0, 0.57, 0.45), Vector3(1.7, 1.14, 0.62), "#486a60", true)
    yard._box(self, terminal + Vector3(0, 1.27, 0.31), Vector3(1.62, 0.48, 0.20), "#243f39")
    _build_board(yard)
    control_sign = _sign("", Vector3(0, 3.16, 36.6), 28)
    support_strip = yard._box(self, Vector3(0, 2.56, 36.6), Vector3(3.2, 0.13, 0.08), "#8fcbac")

    for x in [-11.4, 11.4]:
        yard._box(self, Vector3(x, 0.52, 46.0), Vector3(3.4, 1.04, 1.55), "#717366", true)
        yard._box(self, Vector3(x, 1.1, 46.0), Vector3(3.48, 0.2, 1.64), "#5b7a60")
    var bench := Bench.instantiate() as Node3D
    bench.position = Vector3(-11.4, 0.0, 44.65)
    add_child(bench)
    yard._collision_box(self, bench.position + Vector3.UP * 0.25, Vector3(1.76, 0.5, 0.46))
    for desk in snapshot.layout.desks:
        var id := int(desk.organization)
        var at := _point(desk.at)
        yard._box(self, at + Vector3(0, 0.46, 0.26), Vector3(1.7, 0.92, 0.7), "#52625b", true)
        var trim: MeshInstance3D = yard._box(self, at + Vector3(0, 1.02, 0.28), Vector3(1.84, 0.12, 0.80), "#a5aca6")
        var sign := _sign("", at + Vector3.UP * 1.86, 28)
        desks.push_back({"id": id, "at": at, "sign": sign, "trim": trim})
    update_model(snapshot, member_ids, orgs)

func _build_board(yard: Node3D) -> void:
    var center := terminal + Vector3(0,1.96,.21)
    yard._box(self, center, Vector3(2.46,1.37,.29), "#294b49")
    yard._box(self, center + Vector3(0,0,-.165), Vector3(2.23,.99,.06), "#0e2426")
    yard._box(self, center + Vector3(0,.69,-.08), Vector3(2.61,.10,.46), "#ab713b")
    for x in [-1.17,1.17]:
        yard._box(self, center + Vector3(x,0,-.16), Vector3(.068,1.27,.1), "#bec2a3")
    for x in [-.57,-.44,-.31]:
        yard._box(self, center + Vector3(x,-.57,-.16),Vector3(.09,.043,.05),"#ecb96e")
    var nameplate := _sign("PUBLIC   NOTICES", center + Vector3(0,.558,-.184), 42)
    nameplate.pixel_size = .0026
    nameplate.modulate = Color("ffe6ad")
    screen = _sign("", center + Vector3(0,0,-.21), 48)
    screen.pixel_size = .00355
    for label in [nameplate,screen]:
        label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
        label.rotation.y = PI
        label.outline_size = 0

func _point(point: Dictionary) -> Vector3:
    return Vector3(point.x * 0.01, 0, point.z * 0.01)

func _sign(value: String, at: Vector3, size: int) -> Label3D:
    var sign := Label3D.new()
    sign.text = value
    sign.position = at
    sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    sign.font_size = size
    sign.outline_size = 8
    add_child(sign)
    return sign

func update_model(snapshot: Dictionary, member_ids: Array, orgs: Array) -> void:
    model = snapshot
    organizations = orgs
    memberships = member_ids
    screen.text = "Steward   %s\nReserve   %d units" % [model.steward_name, model.treasury_stock]
    if model.has("notice"):
        _show_notice(model.notice)
    elif reader:
        reader.queue_free()
        reader = null
        screen.autowrap_mode = TextServer.AUTOWRAP_OFF
        screen.modulate = Color.WHITE
    var controller := FactionAppearance.find(organizations, int(model.get("controller", 0)))
    control_sign.text = "CANAL CIVIC PLAZA\nControl: %s · Civic support: %d%%" % [FactionAppearance.caption(controller, model.controller_name), roundi(float(model.support_basis_points) / 100)]
    var circle := FactionAppearance.find(organizations, int(model.circle))
    support_strip.material_override.albedo_color = FactionAppearance.tint(circle)
    support_strip.scale.x = maxf(0.03, float(model.support_basis_points) / 10000.0)
    for desk in desks:
        var joined := memberships.has(float(desk.id))
        var organization := FactionAppearance.find(organizations, desk.id)
        desk.trim.material_override.albedo_color = FactionAppearance.tint(organization)
        desk.sign.text = "%s\n%s" % [FactionAppearance.caption(organization, "Public registry"), "MEMBER" if joined else "PUBLIC REGISTRY"]

# The existing Hall board also accepts an optional witnessed account.
func _show_notice(notice: Dictionary) -> void:
    if reader == null:
        reader = YardTerminal.new()
        reader.screen = screen
        reader.position = screen.position + Vector3(0, 0, -2.76)
        reader.rotation.y = PI
        reader.fov = 42
        add_child(reader)
        screen.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        screen.width = 596
        screen.modulate = Color("#c7ffdc")
    var heading := "SALT HOUSE\nReview pending"
    var pages: Array[Dictionary] = []
    var entry := "Opened on day %d\nAssigned to %s" % [notice.opened_day, notice.assigned_to]
    if notice.has("publication"):
        heading = "SALT HOUSE\nFinding posted"
        var record: Dictionary = notice.publication
        pages.append({
            "tab": "Salt House   /   Public finding",
            "text": "Day %d   ·   Signed by %s\n\n%s" % [record.day, notice.assigned_to, record.text],
        })
        pages.append({
            "tab": "Canal Plaza   /   Public support",
            "text": "%s\nChange on publication   %+d basis points\nCurrent share   %.2f%%" % [record.authority, record.change_bp, record.current_bp * 0.01],
        })
        entry += "\nClosed on day %d" % record.day
    else:
        entry += "\nDecision pending"
    pages.append({"tab": "Civic Hall   /   Salt House", "text": entry})
    if model.has("account_offer"):
        pages.append({
            "tab": "Private account   /   Optional",
            "preview": "To %s\n\n%s" % [notice.assigned_to, model.account_offer],
            "action": "File my account", "dispatch": "GiveAccount",
        })
    reader.configure_pages(heading, pages)

func action(yard: Node3D) -> Variant:
    for desk in desks:
        if yard._near(desk.at, model.use_cm * 0.01) and yard._visible_target(desk.at):
            if memberships.has(float(desk.id)):
                if desk.id == int(model.circle) and model.can_return:
                    return null
                return {"Leave": {"organization": desk.id}}
            return {"Join": {"organization": desk.id}}
    if at_terminal(yard):
        if model.status == "Request":
            return "RequestStewardship"
        if model.status == "Release":
            return "ReleaseClinicReserve"
    return null

func at_terminal(yard: Node3D) -> bool:
    return yard._near(terminal, model.use_cm * 0.01) and yard._visible_target(terminal)

func hint(yard: Node3D) -> String:
    if at_terminal(yard):
        var prompt: String = STATUS[model.status]
        if model.has("notice"):
            # Keep actionable office controls alongside the notice. Membership
            # guidance belongs at the registry desks.
            prompt = "F  Read Salt House notice"
            if model.status in ["Request", "Release"]:
                prompt += "\n" + STATUS[model.status]
        if model.can_return:
            prompt += "\nT  Return stewardship"
        return prompt
    var choice: Variant = action(yard)
    if choice is Dictionary:
        if choice.has("Join"):
            return "E  Join %s" % FactionAppearance.find(organizations, choice.Join.organization).name
        if choice.has("Leave"):
            return "E  Leave %s" % FactionAppearance.find(organizations, choice.Leave.organization).name
    return ""

func set_quay_access(open: bool) -> void:
    _set_passage(east_gate, quay_sign, open)

func set_quarter_access(open: bool) -> void:
    _set_passage(west_gate, quarter_sign, open)

func _set_passage(gate: StaticBody3D, sign: Label3D, open: bool) -> void:
    gate.visible = not open
    sign.visible = open
    for node in gate.get_children():
        if node is CollisionShape3D:
            node.set_deferred("disabled", open)

extends Node3D
## Presentation only. Every persistent transition goes through SimBridge.

var office: Node3D
var stair_sign: Label3D
var stairs: Array
var bridge
var activity_sampler := preload("res://activity_sampler.gd").new()
var local_condition: Dictionary
var state: Dictionary
var terminal: RichTextLabel
var status: Label
var clinic_material: StandardMaterial3D
var controller_banner: MeshInstance3D
var support_marker: MeshInstance3D
var controller_caption: Label3D
var support_caption: Label3D
const FactionAppearance = preload("res://faction_appearance.gd")
const Yard = preload("res://service_yard.gd")

@export var district_enabled := true

const DISTRICT_DAY_SECONDS := 60.0
var district_elapsed := 0.0
var yard: Yard
var journal: PanelContainer
var legacy_join: Button
var observe := false
var observe_elapsed := 0.0

func _ready() -> void:
    if OS.get_cmdline_user_args().has("--yard-only"):
        district_enabled = false
    var response: Dictionary
    if district_enabled:
        var session = get_node("/root/CampaignSession")
        response = session.resume()
        bridge = session.bridge
    else:
        bridge = ClassDB.instantiate("SimBridge")
        response = JSON.parse_string(bridge.initialize(42))
    if not response.ok:
        push_error(str(response.error))
        return
    yard = Yard.new()
    yard.player_look = response.value.get("appearances",{}).get(str(int(response.value.actor)),{})
    yard.model = response.value.yard
    yard.district_model = response.value.get("district", {})
    add_child(yard)
    yard.action_requested.connect(_yard_action)
    yard.courtyard_conversation.connect(_courtyard_dialogue)
    _build_terminal()
    _build_district_indicators()
    _receive(JSON.stringify(response))
    _set_journal(false)

func _build_district_indicators() -> void:
    yard._box(yard, Vector3(6.7, 2.25, -2.00), Vector3(3.6, 1.42, 0.10), "#293439")
    controller_banner = yard._box(yard, Vector3(6.7, 2.76, -1.93), Vector3(3.40, 0.12, 0.04), "#a5aca6")
    support_marker = yard._box(yard, Vector3(6.7, 1.78, -1.93), Vector3(2.1, 0.08, 0.04), "#a5aca6")
    controller_caption = yard._sign("", Vector3(6.7, 2.51, -1.86))
    support_caption = yard._sign("", Vector3(6.7, 2.08, -1.86))
    for caption in [controller_caption, support_caption]:
        caption.billboard = BaseMaterial3D.BILLBOARD_DISABLED
        caption.pixel_size = 0.0048
        caption.font_size = 24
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
    _button(buttons, "Wait a day" if district_enabled else "Step day", func(): _receive(bridge.advance_days(1)))
    _button(buttons, "30 days", func(): _receive(bridge.advance_days(30)))
    _button(buttons, "Observe / pause", func(): observe = not observe)
    legacy_join = _button(column, "Apply / join Lantern Assembly", func(): _receive(bridge.join_organization(2)))
    var saves := HBoxContainer.new()
    column.add_child(saves)
    _button(saves, "Save", _save)
    _button(saves, "Load", _load)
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

func _button(parent: Node, title: String, action: Callable) -> Button:
    var button := Button.new()
    button.text = title
    button.pressed.connect(action)
    parent.add_child(button)
    return button

func _receive(encoded: String, scatter := false, restored := false) -> bool:
    var response: Dictionary = JSON.parse_string(encoded)
    if not response.get("ok", false):
        status.text = str(response.get("error", "Invalid native response"))
        yard.prompt.text = status.text
        return false
    var previous: String = state.get("space", "")
    state = response.value
    if previous != state.get("space", "") or restored:
        _show_location(restored)
    var actor: Dictionary = active_person()
    status.text = "Day %d · actor: %s · Observe: %s" % [state.tick, actor.name, observe]
    local_condition = actor.get("condition", {})
    yard.pawn.movement_factor = float(actor.get("mobility_percent", 100)) / 100.0
    yard.pawn.condition_allows_jump = not local_condition.get("impairment", false)
    yard.pawn.condition_allows_sprint = yard.pawn.condition_allows_jump and local_condition.get("fatigue", 0) < 90
    yard.district_model = state.get("district", {})
    var looks: Dictionary = state.get("appearances",{})
    var companion: Dictionary = state.get("companion", {})
    var player_look: Dictionary = looks.get(str(int(state.actor)),{})
    if player_look != yard.player_look:
        yard.player_look = player_look
        yard.pawn.refit(player_look)
    yard.update_companion(companion, {} if companion.is_empty() else looks.get(str(int(companion.layout.resident)),{}))
    yard.update_model(state.yard)
    yard.update_inventory(state.get("inventory", {}))
    yard.sync_furniture(state.get("furniture", []), scatter, restored)
    if yard.block != null:
        yard.block.update_neighborhood(state.get("neighborhood", {}), looks)
        yard.block.update_workshop(yard, state.get("workshop", {}))
        yard.block.update_civic(yard, state.get("civic", {}), state.organizations, actor.memberships)
        if yard.block.plaza:
            var id := int(state.civic.steward)
            var elsewhere := id == int(state.actor) or yard.block.street_residents.has(id)
            yard.block.plaza.show_steward({} if elsewhere else looks.get(str(id),{}))
        yard.block.update_waterfront(yard, state.get("waterfront", {}))
        yard.block.update_quarter(yard, state.get("quarter", {}))
        if yard.block.quarter != null:
            yard.block.quarter.update_lending(yard, state.get("lending_office", {}))
            yard.block.quarter.update_cooperative(yard, state.get("cooperative", {}))
    legacy_join.visible = not state.has("civic")
    _refresh_presentation()
    var lines := PackedStringArray()
    if not local_condition.is_empty():
        lines.append("Energy %d/100 · stress %d · strain %d\nRest briefly to catch your breath. B at clinic intake requests first aid." % [100 - local_condition.fatigue, local_condition.stress, local_condition.strain])
    if state.has("inventory") and state.inventory.carried != null:
        lines.append("Carrying %s" % state.inventory.carried.name)
        lines.append("")
    if actor.has("profile") and actor.profile.has("aspiration"):
        var aspiration: String = {
            "LocalAutonomy": "Local autonomy",
            "WorkerRepresentation": "Worker representation",
            "PublicService": "Public service",
        }.get(actor.profile.aspiration, "")
        lines.append("Fabrication %d/100 · Aspiration: %s\n" % [actor.profile.fabrication, aspiration])
    if state.yard.get("cartridge") == "Carried":
        lines.append("You have the relay cartridge. Install it at the relay controls.")
        lines.append("")
    if district_enabled:
        lines.append("CANAL CLINIC")
        lines.append(yard.block.objective(state.yard, state.get("companion", {})))
        lines.append("Stock: %d units · %s" % [state.district.clinic_stock, "Serving patients" if state.district.service_ready else "Limited service"])
        lines.append("")
    if state.has("waterfront"):
        var water: Dictionary = state.waterfront
        lines.append("EAST QUAY")
        lines.append("Follow the east exit from Civic Plaza to the pump house and market cistern.")
        lines.append("%s · Water served %d/%d · Market stock %d" % [
            yard.block.quay.MODE[water.mode], water.last_served, water.layout.market_demand, water.market_stock,
        ])
        if yard.block.quay.freight != null:
            lines.append("Freight Basin · " + yard.block.quay.freight.status())
        if water.carrying_spare:
            lines.append("You have the spare cartridge. Bring it to the pump controls.")
        lines.append("")
    if state.has("civic"):
        lines.append("CANAL CIVIC PLAZA")
        lines.append("Walk around Canal Clinic to find the registry desks and Civic Hall.")
        lines.append("Steward %s · Reserve %d supply units" % [state.civic.steward_name, state.civic.treasury_stock])
    if state.has("quarter"):
        lines.append("")
        lines.append("WORKERS' QUARTER")
        lines.append("Enter from the west side of Civic Plaza. A workshop contribution qualifies residents to vote.")
        lines.append(yard.block.quarter.status())
        if state.has("lending_office"):
            lines.append("Lending office · " + yard.block.quarter.lending_status())
        if state.has("cooperative"):
            lines.append("%s · %s" % [state.cooperative.name, yard.block.quarter.cooperative_status()])
        if state.has("inventory"):
            for container in state.inventory.containers:
                if container.has("sale") and not container.items.is_empty():
                    lines.append("%s has %s for sale · %d credits" % [container.sale.merchant, container.items[0].name, container.sale.price])
        lines.append("")
    if state.has("companion"):
        var partner: Dictionary = state.companion
        var objective := "Meet %s at the clinic approach." % partner.name
        if partner.order is Dictionary:
            objective = "%s is waiting where you last spoke." % partner.name
        elif partner.order == "Following":
            objective = "%s is following." % partner.name
        if partner.carrying:
            objective += " %s has the clinic parcel." % partner.name
        lines.append(objective)
        lines.append("")
    if state.has("workshop"):
        var job: Dictionary = state.workshop
        lines.append("WORKSHOP")
        lines.append({
            "Available": "A paid shift is posted at the workshop desk.",
            "PackBatch": "Pack the supply batch at the bench.",
            "ReturnToDesk": "Return to the workshop desk to check out.",
            "Busy": "Another worker has this shift.",
            "ClosedToday": "This day's shift is complete.",
            "NoFunds": "The workshop's payroll is exhausted.",
        }.get(job.status, ""))
        lines.append("Shift pay %d credits · Balance %d credits" % [job.layout.wage, state.own_balance])
        lines.append("")
    if state.has("neighborhood"):
        var routines: Dictionary = state.neighborhood.routines
        lines.append("NEIGHBORHOOD")
        lines.append("%d persistent people · %d visible on the street" % [state.people.size(), state.neighborhood.street.size()])
        lines.append("Clinic shift %d · Workshop shift %d" % [routines.get("ClinicShift", 0), routines.get("WorkshopShift", 0)])
        lines.append("Market %d · Canal %d · Home %d" % [routines.get("Market", 0), routines.get("Canal", 0), routines.get("Home", 0)])
        if routines.has("Accompanying"):
            lines.append("Accompanying %d" % routines.Accompanying)
        lines.append("")
    if state.has("memories"):
        lines.append("SHARED MEMORIES")
        for memory in state.memories:
            var detail: String = {
                "WorkshopCrew": "Worked on the same workshop crew",
                "DeliveredClinicSupplies": "Delivered clinic supplies together",
                "AppointedDeputy": "Asked them to help run lending",
                "AskedToDeputize": "They asked you to help run lending",
                "BoughtAtCounter": "Bought tools from their counter",
                "SoldAtCounter": "Sold them tools at your counter",
            }.get(memory.kind, "")
            lines.append("Day %d · %s\n%s" % [memory.day, memory.name, detail])
        lines.append("")
    lines.append("CHARACTERS / public affiliations")
    for person in state.people:
        lines.append("%d  %s  memberships: %s" % [person.id, person.name, str(person.memberships)])
    lines.append("\nINSTITUTIONS / local inventory")
    for institution in state.institutions:
        lines.append("%s · stock %d · officer %d" % [institution.name, institution.stock, institution.officer])
    lines.append("\nCOMMUNITY / support in basis points")
    for location in state.locations:
        lines.append("%s: control %d, support %s, welfare %d" % [location.name, location.controller, str(location.support), location.welfare])
    lines.append("\nREPORTS / no objective truth markers")
    for report in state.reports:
        lines.append("Day %d · source %d · confidence %d%%\n%s" % [report.tick, report.source, report.confidence, report.assertion])
    lines.append("\n" + str(state.opportunity))
    terminal.text = "\n".join(lines)
    return true

func active_person() -> Dictionary:
    for person in state.people:
        if person.id == state.actor:
            return person
    return {}

func _refresh_presentation() -> void:
    var district: Dictionary = state.locations[0]
    var clinic: Dictionary = state.locations[1]
    var controller := FactionAppearance.find(state.organizations, int(district.controller))
    controller_banner.material_override.albedo_color = FactionAppearance.tint(controller)
    controller_caption.text = "CONTROL   " + FactionAppearance.caption(controller, "Unlisted")
    clinic_material.albedo_color = Color(0.32, 0.36, 0.34).lerp(Color(0.66, 0.68, 0.56), float(clinic.welfare) / 100.0)
    # Use the largest public support share. Ordered organization IDs break faction ties.
    var strongest: Dictionary = {}
    var basis_points := int(district.support.neutral)
    for organization in state.organizations:
        var share := int(district.support.factions.get(str(int(organization.id)), 0))
        if share > basis_points:
            strongest = organization
            basis_points = share
    support_marker.material_override.albedo_color = FactionAppearance.tint(strongest)
    support_marker.scale.x = maxf(0.03, basis_points / 10000.0)
    support_caption.text = "SUPPORT   %s   %d%%" % [FactionAppearance.caption(strongest, "Unaffiliated"), roundi(basis_points / 100.0)]

func _set_journal(open: bool) -> void:
    journal.visible = open
    yard.set_paused(open)
    if DisplayServer.get_name() != "headless":
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED

func _save_path() -> String:
    return ProjectSettings.globalize_path("user://clinic-district.db" if district_enabled else "user://service-yard.db")

func _save() -> void:
    if _receive(bridge.save_campaign(_save_path())):
        status.text = "Campaign saved"

func _load() -> void:
    if _receive(bridge.load_campaign(_save_path()), false, true):
        activity_sampler.reset()
        district_elapsed = 0.0
        status.text = "Campaign loaded · " + ("shift office" if office else "entrance checkpoint")

func _show_dialogue(encoded: String) -> void:
    var answer: Dictionary = JSON.parse_string(encoded)
    yard.flash_notice("%s: %s" % [answer.value.speaker, answer.value.text] if answer.ok else str(answer.error), true)

func _courtyard_dialogue(resident: int, at: Vector3, peer: Vector3) -> void:
    _show_dialogue(bridge.courtyard_dialogue(resident, roundi(at.x * 100), roundi(at.z * 100), roundi(peer.x * 100), roundi(peer.z * 100)))

func _yard_action(action: String, at: Vector3) -> void:
    var x_cm := roundi(at.x * 100)
    var z_cm := roundi(at.z * 100)
    if action == "TalkToCompanion":
        var peer: Vector3 = yard.companion.position
        _show_dialogue(bridge.companion_dialogue(x_cm, z_cm, roundi(peer.x * 100), roundi(peer.z * 100)))
        return
    if action == "ReadQuarterNotice":
        yard.flash_notice(yard.block.quarter.notice())
        return
    if action == "ServiceFixture":
        var fixture: Dictionary = yard.fixture_contact()
        if not fixture.is_empty():
            _receive(bridge.service_fixture(fixture.id, fixture.broken, x_cm, z_cm), true)
        return
    if action == "Inventory":
        var use: Dictionary = yard.inventory.interaction(yard)
        if use.has("transfer"):
            _receive(bridge.inventory_action(JSON.stringify(use.transfer), x_cm, z_cm))
        return
    if action in ["LendingOffice", "LendingDeputy"]:
        var request: Variant = yard.block.quarter.lending_action(action)
        if request != null:
            _receive(bridge.lending_action(int(state.lending_office.office), JSON.stringify(request), x_cm, z_cm))
        return
    if action == "CooperativeRegistry":
        var request: Variant = state.cooperative.action
        if request != null:
            _receive(bridge.cooperative_action(request, x_cm, z_cm))
        return
    if action in ["WorkshopLamps", "MeetingShelves"]:
        if _receive(bridge.quarter_ballot(action, x_cm, z_cm)):
            yard.flash_notice("Your quarter ballot was recorded")
        return
    if action in ["TakeSpare", "ReturnSpare", "InstallSpare", "SetSignalA", "SetSignalB", "StartStandby", "SetFreightReleaseA", "SetFreightReleaseB", "OpenFreight"]:
        if _receive(bridge.quay_action(action, x_cm, z_cm)):
            if action == "OpenFreight":
                yard.flash_notice("Freight access open · the market can receive goods")
            elif action == "InstallSpare":
                yard.flash_notice("Pump restored to full service")
            elif action == "StartStandby":
                yard.flash_notice("Standby water service online")
        return
    if action in ["Civic", "ReturnStewardship"]:
        var civic_action: Variant = yard.block.plaza.action(yard) if action == "Civic" else action
        if civic_action == null:
            return
        if _receive(bridge.civic_action(JSON.stringify(civic_action), x_cm, z_cm)):
            if civic_action is Dictionary:
                yard.flash_notice("Affiliation updated")
            elif civic_action == "RequestStewardship":
                yard.flash_notice("Stewardship delegated")
            elif civic_action == "ReleaseClinicReserve":
                yard.flash_notice("Clinic reserve dispatched")
        return
    if action in ["Invite", "Wait", "Follow", "Dismiss", "HandParcel", "TakeParcelBack", "DeliverTogether"]:
        var peer: Vector3 = yard.companion.position
        if _receive(bridge.companion_action(action, x_cm, z_cm, roundi(peer.x * 100), roundi(peer.z * 100))):
            if action == "HandParcel":
                yard.flash_notice("%s is carrying the parcel" % state.companion.name)
            elif action == "DeliverTogether":
                yard.flash_notice("Delivered together · Canal Clinic resupplied")
        return
    if action in ["ClaimShift", "PackBatch", "CompleteShift", "CancelShift"]:
        if _receive(bridge.workshop_action(action, x_cm, z_cm)) and action == "CompleteShift":
            yard.flash_notice("Paid %d credits · balance %d" % [state.workshop.layout.wage, state.own_balance])
        return
    if action in ["AskClinic", "TakeParcel", "DeliverParcel"]:
        _receive(bridge.district_action(action, x_cm, z_cm))
        return
    if _receive(bridge.yard_action(action, x_cm, z_cm)):
        if action == "ReturnToEntrance":
            yard.reset_position()

func _physics_process(delta: float) -> void:
    if office:
        activity_sampler.reset()
        yard.hud.text = "WORKSHOP   /   FLOOR 1   ·   Day %d\n%s" % [state.tick, yard.block.workshop.desk_status.text]
        yard.prompt.text = "Walk to the desk   ·   X at the stairs to return"
        if _near_site(stairs[1], 1.44):
            yard.prompt.text = "X   Return to street   ·   Walk forward to the desk"
        elif _near_site(state.spatial.workshop_desk, state.workshop.use_cm * 0.01):
            yard.prompt.text = {"Available":"E   Take paid shift", "PackBatch":"Shift reserved   ·   G Cancel   ·   Back up to stairs", "ReturnToDesk":"E   Complete shift"}.get(state.workshop.status, "Return to stairs")
        return
    if local_condition.is_empty() or yard == null or not yard.pawn.movement_enabled:
        activity_sampler.reset()
        return
    var sites: Dictionary = state.exertion_stations
    var at := yard.pawn.position * 100.0
    var bounds: Dictionary = sites.condition
    if at.x < bounds.min.x or at.x > bounds.max.x or at.z < bounds.min.z or at.z > bounds.max.z:
        activity_sampler.reset()
        return
    activity_sampler.sample(yard.pawn, delta, local_condition, _physical_sample)

func _physical_sample(kind: String, sample: int) -> void:
    var at := yard.pawn.position * 100.0
    _receive(bridge.report_activity(kind, sample, roundi(at.x), roundi(at.z)))

func _process(delta: float) -> void:
    if bridge == null or journal == null:
        return
    if district_enabled and not journal.visible and state.tick < 10_000:
        district_elapsed += delta
        if district_elapsed >= DISTRICT_DAY_SECONDS:
            district_elapsed -= DISTRICT_DAY_SECONDS
            _receive(bridge.advance_days(1))
    if observe and journal.visible:
        observe_elapsed += delta
        if observe_elapsed >= 1.0:
            observe_elapsed = 0.0
            _receive(bridge.advance_days(1))

func _input(event: InputEvent) -> void:
    if yard == null:
        return
    if yard.console_focused:
        yard.terminal_session.handle_input(yard, event)
        get_viewport().set_input_as_handled()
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
        elif event.physical_keycode == KEY_X and not stairs.is_empty():
            _cross()
        elif office and event.physical_keycode != KEY_V:
            if _near_site(state.spatial.workshop_desk, state.workshop.use_cm * 0.01):
                if event.physical_keycode == KEY_E and state.workshop.status in ["Available","ReturnToDesk"]:
                    _yard_action("ClaimShift" if state.workshop.status == "Available" else "CompleteShift", yard.pawn.position)
                elif event.physical_keycode == KEY_G:
                    _yard_action("CancelShift", yard.pawn.position)
        elif event.physical_keycode == KEY_B and not local_condition.is_empty():
            _physical_sample("aid", 0)
        elif event.physical_keycode == KEY_V:
            yard.pawn.set_third_person(not yard.pawn.third_person)
        elif event.physical_keycode == KEY_E:
            yard.pending_action = "interact"
        elif event.physical_keycode == KEY_F:
            yard.pending_action = "talk"
        elif event.physical_keycode == KEY_G:
            yard.pending_action = "cancel_work"
        elif event.physical_keycode == KEY_C:
            yard.pending_action = "companion_order"
        elif event.physical_keycode == KEY_H:
            yard.pending_action = "companion_handoff"
        elif event.physical_keycode == KEY_R:
            yard.pending_action = "companion_dismiss"
        elif event.physical_keycode == KEY_T:
            yard.pending_action = "return_stewardship"
    if not journal.visible:
        if event is InputEventMouseMotion:
            yard.pawn.look_motion(event.relative)
        if not office and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
            yard.pending_action = "pulse"

func _site(site: Dictionary) -> Vector3:
    return Vector3(site.at.x * 0.01, 0, site.at.z * 0.01)

func _near_site(site: Dictionary, radius: float) -> bool:
    return yard._near(_site(site), radius)

func _cross() -> void:
    var index := 1 if office else 0
    if not yard.pawn.movement_enabled or not _near_site(stairs[index], 1.44):
        return
    var at := yard.pawn.position * 100
    _receive(bridge.cross_connection("workshop.stairs", stairs[1-index].space, roundi(at.x), roundi(at.z)))

func _show_location(restored: bool) -> void:
    var returning := office != null
    if office:
        office.queue_free()
        office = null
    if stair_sign:
        stair_sign.queue_free()
        stair_sign = null
    stairs = []
    yard.set_physics_process(true)
    yard.pending_action = ""
    if yard.companion:
        yard.companion.paused = yard.paused
    if restored:
        yard.reset_position()
    if not state.has("spatial"):
        return
    for connection in state.spatial.connections:
        if connection.id == "workshop.stairs":
            stairs = connection.ends
    if stairs.is_empty():
        return
    if state.space == stairs[1].space:
        office = preload("res://workshop_office.tscn").instantiate()
        add_child(office)
        office.furnish(yard, _site(state.spatial.workshop_desk))
        yard.set_physics_process(false)
        if yard.companion:
            yard.companion.paused = true
        yard.pawn.reset_at(_site(stairs[1]) + Vector3.UP * office.position.y)
    else:
        var door := _site(stairs[0]) + Vector3(0, 0, -1.58)
        stair_sign = yard._sign("↑  SHIFT OFFICE\nX   Take stairs", door + Vector3(0,1.75,0.12))
        stair_sign.billboard = BaseMaterial3D.BILLBOARD_DISABLED
        stair_sign.pixel_size = 0.004
        stair_sign.modulate = Color("#ffda91")
        yard._box(stair_sign, Vector3(0,-0.47,-0.12), Vector3(1.76,2.56,0.08), "#815939")
        yard._box(stair_sign, Vector3(0,-0.53,-0.07), Vector3(1.58,2.44,0.04), "#233839")
        yard._box(stair_sign, Vector3(0.52,-0.72,-0.01), Vector3(0.32,0.07,0.08), "#d8a56c")
        if returning and not restored:
            yard.pawn.reset_at(_site(stairs[0]))

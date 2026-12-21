extends Node3D
## Presentation only. Every persistent transition goes through SimBridge.

var resident_inspector: PanelContainer
var population := preload("residents/population.gd").new()
var spaces := preload("court/spaces.gd").new()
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
const Continuation = preload("court/continuation.gd")

@export var district_enabled := true

const DISTRICT_DAY_SECONDS := 240.0
var district_elapsed := 0.0
var yard: Yard
var journal := preload("res://reading_panel.gd").new()
var time_controls := HBoxContainer.new()
var clock_recovery := VBoxContainer.new()
var retry_clock: Button
var close_journal: Button
var legacy_join: Button
var observe := false
var observe_elapsed := 0.0

static func is_mira(view: Dictionary) -> bool:
    var campaign: Dictionary = view.get("campaign",{})
    return campaign.get("id") == "velin" and campaign.get("version") == 8 and view.actor == 1

func _ready() -> void:
    process_physics_priority = 1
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
    yard.connected = response.value.get("spatial",{}).has("geometry")
    yard.mira = is_mira(response.value)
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
    if OS.is_debug_build() and bridge.has_method("inspect_residents") and OS.get_cmdline_user_args().has("--inspect-residents"):
        resident_inspector = preload("residents/inspector.gd").new()
        journal.get_parent().add_child(resident_inspector)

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
    var notice := yard.terminal_session.notice
    canvas.add_child(notice)
    notice.set_anchors_preset(Control.PRESET_CENTER)
    notice.offset_left = -406
    notice.offset_right = 406
    notice.offset_top = -230
    notice.offset_bottom = 230
    notice.add_text(24)
    var shade := ColorRect.new()
    shade.color = Color("081416cc")
    shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
    canvas.add_child(shade)
    shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    shade.hide()
    journal.visibility_changed.connect(func(): shade.visible = journal.visible)
    canvas.add_child(journal)
    journal.anchor_left = .5
    journal.anchor_right = .5
    journal.anchor_bottom = 1
    journal.offset_left = -419
    journal.offset_right = 419
    journal.offset_top = 28
    journal.offset_bottom = -28
    journal.title.text = "Velin civic journal"
    var column := journal.column
    time_controls.add_theme_constant_override("separation", 12)
    column.add_child(time_controls)
    _button(time_controls, "Wait a day" if district_enabled else "Step day", func(): _receive(bridge.advance_days(1)))
    _button(time_controls, "30 days", func(): _receive(bridge.advance_days(30)))
    _button(time_controls, "Observe / pause", func(): observe = not observe)
    column.add_child(clock_recovery)
    clock_recovery.hide()
    var warning := Label.new()
    warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    warning.text = "District time paused. Resident movement could not be verified. Retry from the last confirmed step or load a save."
    clock_recovery.add_child(warning)
    retry_clock = _button(clock_recovery, "Retry resident movement", _retry_residents)
    legacy_join = _button(column, "Apply / join Lantern Assembly", func(): _receive(bridge.join_organization(2)))
    var saves := HBoxContainer.new()
    saves.add_theme_constant_override("separation", 12)
    column.add_child(saves)
    _button(saves, "Save", _save)
    _button(saves, "Load", _load)
    close_journal = _button(saves, "Close", func(): _set_journal(false))
    status = Label.new()
    status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    column.add_child(status)
    journal.add_text(20)
    terminal = journal.body
    journal.help.text = "PgUp / PgDn  Scroll    ·    + / −  Text size    ·    Tab / Esc  Close"

func _button(parent: Node, title: String, action: Callable) -> Button:
    var button := Button.new()
    button.text = title
    button.add_theme_font_size_override("font_size", 18)
    button.custom_minimum_size = Vector2(98, 36)
    button.pressed.connect(action)
    parent.add_child(button)
    return button

func _sync_local_audio(restored := false) -> void:
    for source in get_tree().get_nodes_in_group(&"velin_loops"):
        if is_ancestor_of(source):
            var local: bool = spaces.walk != null or not spaces.room or spaces.room.is_ancestor_of(source)
            if spaces.street and spaces.street.is_ancestor_of(source):
                local = spaces.street.visible
            source.set_active(local and not yard.paused, restored)
    # An old impact must not follow the listener through a load or pause.
    for voice in get_tree().get_nodes_in_group(&"velin_cues"):
        if is_ancestor_of(voice):
            voice.stop()
            voice.queue_free()

func _receive(encoded: String, scatter := false, restored := false) -> bool:
    var response: Dictionary = JSON.parse_string(encoded)
    if not response.get("ok", false):
        status.text = str(response.get("error", "Invalid native response"))
        yard.prompt.text = status.text
        if spaces.room: yard.flash_notice(status.text)
        return false
    var previous: String = state.get("space", "")
    var previous_day: int = state.get("tick",-1)
    var skipped: bool = state.has("routines") and (response.value.tick > previous_day+1 or (
        response.value.tick != previous_day and state.routines.interval < state.routines.intervals))
    state = response.value
    var resume: Dictionary = state.get("resume",{})
    state.erase("resume")
    if restored:
        yard.notice_time = 0.0
        yard.notice_text = ""
        yard.prompt.text = ""
        population.halted = false
        population.retrying = false
        population.last_error = ""
        _clock_controls()
    if resident_inspector and not state.has("routines"):
        resident_inspector.hide()
    if restored or previous_day != state.tick:
        district_elapsed = state.routines.interval * state.routines.seconds if state.has("routines") else 0.0
    if previous != state.get("space", "") or restored:
        spaces.mount(self,restored,not resume.is_empty())
    var actor: Dictionary = active_person()
    status.text = "Day %d   ·   %s" % [state.tick, actor.name] + ("   ·   Observing" if observe else "")
    local_condition = actor.get("condition", {})
    yard.pawn.movement_factor = float(actor.get("mobility_percent", 100)) / 100.0
    yard.pawn.condition_allows_jump = not local_condition.get("impairment", false)
    yard.pawn.condition_allows_sprint = yard.pawn.condition_allows_jump and local_condition.get("fatigue", 0) < 90
    yard.district_model = state.get("district", {})
    var looks: Dictionary = state.get("appearances",{})
    var companion: Dictionary = state.get("companion", {})
    var player_look: Dictionary = looks.get(str(int(state.actor)),{})
    if player_look != yard.player_look or yard.mira != is_mira(state):
        yard.mira = is_mira(state)
        yard.player_look = player_look
        yard.pawn.refit(player_look, yard.mira)
    yard.update_companion(companion, {} if companion.is_empty() else looks.get(str(int(companion.layout.resident)),{}))
    if yard.companion:
        var follows: bool = state.get("campaign", {}).get("version", 0) >= 5 and yard.companion.mode() == "Following"
        if spaces.walk:
            yard.companion.show_in_space(true, false, spaces.walk)
            if restored and resume.is_empty():
                yard.companion.reset_at_checkpoint(spaces.walk,state.space)
        else:
            yard.companion.show_in_space(not spaces.room or follows, previous != state.get("space", "") or restored, spaces.room)
    yard.update_model(state.yard)
    yard.update_inventory(state.get("inventory", {}))
    if yard.inventory and not spaces.walk:
        for id in yard.inventory.cabinets:
            yard.inventory.cabinets[id].position.y = spaces.room.base if spaces.room and spaces.room.locker==id else 0
    spaces.project(self)
    yard.shift_notice = spaces.approach
    # The shift's rail is mounted with the pump floor and its transient fragments.
    var height := spaces.room.base if spaces.room and not spaces.walk else 0.0
    var fixtures: Array = state.get("furniture",[])
    if spaces.shift:
        fixtures = fixtures.filter(func(f): return f.get("space","") != "salt.house") if spaces.walk else []
    yard.sync_furniture(fixtures, scatter, restored, height, spaces.walk)
    if yard.block != null:
        var staff := {}
        if spaces.walk:
            for row in state.routines.local: staff[int(row.id)] = true
        var entry: Dictionary = spaces.walk.links["clinic.entry"] if spaces.walk else {}
        yard.block.update_neighborhood(state.get("neighborhood", {}),looks,staff,entry)
        yard.block.update_workshop(yard, state.get("workshop", {}))
        yard.block.update_civic(yard, state.get("civic", {}), state.organizations, actor.memberships)
        if yard.block.plaza:
            var id := int(state.civic.steward)
            var elsewhere := id == int(state.actor) or yard.block.street_residents.has(id) or staff.has(id)
            yard.block.plaza.show_steward({} if elsewhere else looks.get(str(id),{}))
        yard.block.update_waterfront(yard, state.get("waterfront", {}))
        yard.block.update_quarter(yard, state.get("quarter", {}))
        if yard.block.quarter != null:
            yard.block.quarter.update_lending(yard, state.get("lending_office", {}))
            yard.block.quarter.update_cooperative(yard, state.get("cooperative", {}))
    population.project(self, restored or skipped)
    if not resume.is_empty(): Continuation.restore(self,resume)
    if restored or previous == "" or (not spaces.walk and previous != state.get("space", "")) or yard.paused:
        _sync_local_audio(restored)
    legacy_join.visible = not state.has("civic")
    _refresh_presentation()
    var lines := PackedStringArray()
    if state.get("shift",{}).has("report"):
        lines.append("SALT HOUSE   /   EAST QUAY")
        lines.append(state.shift.report)
        for item in state.inventory.get("issued",[]):
            lines.append("Issued · " + item.name)
        lines.append("")
    if state.get("civic", {}).has("notice"):
        var notice: Dictionary = state.civic.notice
        lines.append("CIVIC HALL   /   SALT HOUSE")
        if notice.has("publication"):
            lines.append("Day %d · Finding signed by %s" % [notice.publication.day, notice.assigned_to])
            lines.append(notice.publication.text)
        else:
            lines.append("Day %d · Assigned to %s · Decision pending" % [notice.opened_day, notice.assigned_to])
        lines.append("Read the board at Civic Hall with F.\n")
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
                "HelpedToSafety": "They helped you reach the slip",
                "AttemptedHelp": "They tried to get you out",
                "ForcedToRetreat": "You fell back from your post",
                "HeldCurfew": "You stopped their intervention",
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
        if state.get("campaign", {}).get("version", 0) >= 7:
            lines.append(report.subject)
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

func _clock_controls() -> void:
    clock_recovery.visible = population.halted
    time_controls.visible = not population.halted
    close_journal.visible = not population.halted
    journal.help.visible = not population.halted

func pause_resident_clock() -> void:
    observe = false
    observe_elapsed = 0.0
    _clock_controls()
    if resident_inspector: status.text = population.last_error
    _set_journal(true)

func _retry_residents() -> void:
    if not population.halted: return
    if not population.refresh(self, true):
        status.text = "Cannot restore the resident clock. Load a campaign save."
        return
    _clock_controls()
    _set_journal(false)

func _set_journal(open: bool) -> void:
    if not open and population.halted: return
    journal.visible = open
    if spaces.shift: spaces.shift.pause_open = open
    if open and resident_inspector:
        resident_inspector.hide()
    yard.set_paused(open)
    _sync_local_audio()
    for label in [yard.hud, yard.note, yard.reticle]:
        label.visible = not open
    if open:
        var first: Button = retry_clock if population.halted else time_controls.get_child(0)
        first.grab_focus()
    if DisplayServer.get_name() != "headless":
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED

func _save_path() -> String:
    return ProjectSettings.globalize_path("user://clinic-district.db" if district_enabled else "user://service-yard.db")

func save_to(path: String) -> bool:
    var encoded: String = bridge.save_walk(path,Continuation.capture(self)) if spaces.walk else bridge.save_campaign(path)
    if not _receive(encoded): return false
    status.text = "Campaign saved"
    return true

func _save() -> void:
    save_to(_save_path())

func load_from(path: String) -> bool:
    if not _receive(bridge.load_campaign(path), false, true): return false
    activity_sampler.reset()
    status.text = "Campaign loaded · " + (spaces.room.title if spaces.room else "Velin district" if spaces.walk else "entrance checkpoint")
    return true

func _load() -> void:
    load_from(_save_path())

func _show_dialogue(encoded: String) -> void:
    var answer: Dictionary = JSON.parse_string(encoded)
    yard.flash_notice("%s: %s" % [answer.value.speaker, answer.value.text] if answer.ok else str(answer.error), true)

func _courtyard_dialogue(resident: int, at: Vector3, peer: Vector3) -> void:
    _show_dialogue(bridge.courtyard_dialogue(resident, roundi(at.x * 100), roundi(at.z * 100), roundi(peer.x * 100), roundi(peer.z * 100)))

func _yard_action(action: String, at: Vector3) -> void:
    at = spaces.local_point(at)
    var x_cm := roundi(at.x * 100)
    var z_cm := roundi(at.z * 100)
    if action == "TalkToCompanion":
        var peer: Vector3 = spaces.local_point(yard.companion.position)
        _show_dialogue(bridge.companion_dialogue(x_cm, z_cm, roundi(peer.x * 100), roundi(peer.z * 100)))
        return
    if action == "ReadShiftNotice":
        if state.shift.phase == null and not _receive(bridge.shift_contact(state.shift.id,"Discover",Vector2i(x_cm,z_cm))):
            return
        yard.flash_notice(state.shift.report.replace(". ",".\n"),true)
        yard._position_prompt(true,-136)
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
    if action in ["Civic", "ReturnStewardship", "GiveAccount"]:
        var civic_action: Variant = yard.block.plaza.action(yard) if action == "Civic" else action
        if civic_action == null:
            return
        if _receive(bridge.civic_action(JSON.stringify(civic_action), x_cm, z_cm)):
            if civic_action is Dictionary:
                yard.flash_notice("Affiliation updated")
            elif civic_action == "GiveAccount":
                yard.flash_notice("Private account received by Civic Hall")
            elif civic_action == "RequestStewardship":
                yard.flash_notice("Stewardship delegated")
            elif civic_action == "ReleaseClinicReserve":
                yard.flash_notice("Clinic reserve dispatched")
        return
    if action in ["Invite", "Wait", "Follow", "Dismiss", "HandParcel", "TakeParcelBack", "DeliverTogether"]:
        if spaces.walk and action == "Follow" and spaces.walk.links["quay.slip"].at.distance_to(at)<1.17:
            yard.flash_notice("Step clear of the slip rail before calling Neri.")
            return
        var peer: Vector3 = spaces.local_point(yard.companion.position)
        if _receive(bridge.companion_action(action, x_cm, z_cm, roundi(peer.x * 100), roundi(peer.z * 100))):
            if action == "HandParcel":
                yard.flash_notice("%s is carrying the parcel" % state.companion.name)
            elif action == "DeliverTogether":
                yard.flash_notice("Delivered together · Canal Clinic resupplied")
        return
    if action in ["ClaimShift", "PackBatch", "CompleteShift", "CancelShift"]:
        if _receive(bridge.workshop_action(action, x_cm, z_cm)):
            if action == "PackBatch":
                var bench: Vector3 = yard.block.workshop.bench + Vector3.UP
                if spaces.room: bench.y += spaces.room.base
                preload("local_ambience.gd").cue(self, bench, preload("assets/foundry/wood_contact.wav"), -9)
            elif action == "CompleteShift":
                yard.flash_notice("Paid %d credits · balance %d" % [state.workshop.layout.wage, state.own_balance])
        return
    if action in ["AskClinic", "TakeParcel", "DeliverParcel"]:
        _receive(bridge.district_action(action, x_cm, z_cm))
        return
    if _receive(bridge.yard_action(action, x_cm, z_cm)):
        if action == "ReturnToEntrance":
            yard.reset_position()
        elif action == "RestoreRelay":
            preload("local_ambience.gd").cue(yard, yard.targets.RestoreRelay + Vector3.UP, preload("assets/foundry/metal_contact.wav"), -10)

func _physics_process(delta: float) -> void:
    if yard and not yard.paused:
        if spaces.walk:
            spaces.walk.follow(yard.pawn, delta)
            spaces.walk.observe(self, yard.pawn, false)
            if yard.companion and yard.companion.mode() == "Following":
                spaces.walk.observe(self, yard.companion, true)
        population.execute(self, delta)
        # Sample the same completed physics tick at every draw rate.
        # Historical frontends retain their original render clock.
        if spaces.walk and not population.halted: _advance_district(delta)
    if yard and not yard.paused and not yard.console_focused:
        spaces.update(self,delta)
    if local_condition.is_empty() or yard == null or not yard.pawn.movement_enabled:
        activity_sampler.reset()
        return
    var sites: Dictionary = state.exertion_stations
    var at := spaces.local_point(yard.pawn.position) * 100.0
    var bounds: Dictionary = sites.condition
    if at.x < bounds.min.x or at.x > bounds.max.x or at.z < bounds.min.z or at.z > bounds.max.z:
        activity_sampler.reset()
        return
    activity_sampler.sample(yard.pawn, delta, local_condition, _physical_sample)

func _physical_sample(kind: String, sample: int) -> void:
    var at := spaces.local_point(yard.pawn.position) * 100.0
    _receive(bridge.report_activity(kind, sample, roundi(at.x), roundi(at.z)))

func _process(delta: float) -> void:
    if bridge == null or journal == null:
        return
    if resident_inspector and state.has("routines"):
        resident_inspector.update(self,delta)
    if population.halted: return
    if not spaces.walk: _advance_district(delta)
    if observe and journal.visible:
        observe_elapsed += delta
        if observe_elapsed >= 1.0:
            observe_elapsed = 0.0
            _receive(bridge.advance_days(1))

func _advance_district(delta: float) -> void:
    if district_enabled and not journal.visible and state.tick < 10_000:
        district_elapsed += delta
        if state.has("routines"):
            var beat: Dictionary = state.routines
            var end: float = beat.seconds * beat.intervals
            if beat.interval == beat.intervals:
                # Another frontend can save between the final accepted
                # observation and daily settlement. Never submit interval 81.
                _receive(bridge.advance_days(1))
            elif district_elapsed >= end and beat.interval < beat.intervals-1:
                # Explicit strategic skip resolves the unplayed remainder abstractly.
                _receive(bridge.advance_days(1))
            elif district_elapsed >= beat.seconds * (beat.interval+1):
                population.step(self)
                if not population.halted and state.routines.interval == beat.intervals:
                    _receive(bridge.advance_days(1))
        elif district_elapsed >= 60.0:
            _receive(bridge.advance_days(1))

func _input(event: InputEvent) -> void:
    if yard == null:
        return
    if yard.console_focused:
        yard.terminal_session.handle_input(yard, event)
        get_viewport().set_input_as_handled()
        return
    if event is InputEventKey and event.pressed and not event.echo:
        if resident_inspector and not journal.visible and state.has("routines") and resident_inspector.handle(event.physical_keycode):
            get_viewport().set_input_as_handled()
            return
        if event.physical_keycode in [KEY_TAB, KEY_ESCAPE]:
            _set_journal(not journal.visible)
            get_viewport().set_input_as_handled()
            return
        if journal.visible:
            if journal.reading_key(event):
                get_viewport().set_input_as_handled()
        elif event.physical_keycode == KEY_X and not spaces.walk:
            spaces.cross(self)
        elif event.physical_keycode == KEY_E and spaces.walk and spaces.walk.handle_door(self,KEY_E) != "":
            yard.pending_action = ""
        elif event.physical_keycode == KEY_F and spaces.shift and spaces.shift.handling.held:
            spaces.shift.handle_case()
        elif spaces.room and event.physical_keycode != KEY_V:
            spaces.interact(self,event.physical_keycode)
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
        if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
            spaces.primary_action(yard)

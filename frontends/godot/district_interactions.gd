extends RefCounted
## Discovers local contacts in priority order, presents input hints and dispatches intent.

const PulseCycle = preload("res://pulse_cycle.gd")

static func near(origin: Vector3, target: Vector3, radius: float) -> bool:
    return Vector2(origin.x, origin.z).distance_to(Vector2(target.x, target.z)) <= radius

static func visible(origin: Vector3, target: Vector3, body: CollisionObject3D) -> bool:
    var query := PhysicsRayQueryParameters3D.create(origin, target + Vector3.UP * 1.05, 1, [body.get_rid()])
    return body.get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func discover(yard: Node3D) -> String:
    if yard.model.own_health == 0:
        return "ReturnToEntrance"
    if not yard.fixture_contact().is_empty():
        return "ServiceFixture"
    if yard.inventory != null and not yard.inventory.interaction(yard).is_empty():
        return "Inventory"
    if yard.block != null:
        if yard.block.plaza != null and yard.block.plaza.action(yard) != null:
            return "Civic"
        var district_contact: String = yard.block.contact(yard)
        if not district_contact.is_empty():
            return district_contact
    if yard.shift_notice and yard._near(yard.shift_notice.notice,1.44) and yard._visible_target(yard.shift_notice.notice):
        return "ReadShiftNotice"
    if yard._near_companion() and yard.companion.mode() == "AtPost":
        return "Invite"
    if yard.rack.visible and yard.model.gate_open and yard._near(yard.rack.position, yard.model.use_cm * 0.01) and yard._visible_target(yard.rack.position):
        if yard.model.get("cartridge") == "AtRack":
            return "TakeCartridge"
        if yard.model.get("cartridge") == "Carried":
            return "ReturnCartridge"
    for action in ["ConsoleShutdown", "UseAid", "OpenGate", "RestoreRelay"]:
        if action == "ConsoleShutdown" and yard.model.route != null:
            continue
        if action == "UseAid" and yard.model.own_health == yard.model.max_health:
            continue
        if action == "OpenGate" and yard.model.gate_open:
            continue
        if action == "RestoreRelay" and (not yard.model.gate_open or yard.model.relay_restored):
            continue
        var range_target: Vector3 = yard._position("gate") if action == "OpenGate" else yard.targets[action]
        if yard._near(range_target, yard.model.use_cm * 0.01) and yard._visible_target(yard.targets[action]):
            return action
    return ""

func step(yard: Node3D, delta: float) -> void:
    var action := discover(yard)
    var can_pulse: bool = yard._can_pulse() and yard.model.own_health > 0
    var hint: String = {
        "ReturnToEntrance": "E  Return to entrance",
        "SetFreightReleaseA": "E  Set walkway release A",
        "SetFreightReleaseB": "E  Set walkway release B",
        "OpenFreight": "E  Reopen freight access",
        "TakeSpare": "E  Collect spare cartridge",
        "ReturnSpare": "E  Return spare cartridge",
        "InstallSpare": "E  Install the spare",
        "SetSignalA": "E  Prepare standby signal A",
        "SetSignalB": "E  Prepare standby signal B",
        "StartStandby": "E  Start standby service",
        "Invite": "E  Invite Neri to come along",
        "DeliverTogether": "E  Deliver the parcel together",
        "ClaimShift": "E  Take paid shift",
        "PackBatch": "E  Pack clinic supplies",
        "CompleteShift": "E  Turn in batch and collect pay",
        "ReadShiftNotice": "E  Read the East Quay notice",
        "ReadQuarterNotice": "E  Read your assembly notice",
        "WorkshopLamps": "E  Inspect workshop lamps proposal",
        "MeetingShelves": "E  Inspect meeting shelves proposal",
        "LendingOffice": "E  Open lending office",
        "LendingDeputy": "E  Open delegation terminal",
        "CooperativeRegistry": "E  Open cooperative registry",
        "AskClinic": "E  Ask about the shortage",
        "TakeParcel": "E  Collect clinic supplies",
        "DeliverParcel": "E  Hand supplies to the clinic",
        "ConsoleShutdown": "E  Inspect side console",
        "OpenGate": "E  Open gate" if yard.model.route != null else "Gate locked · stop the automaton",
        "TakeCartridge": "E  Collect relay cartridge",
        "ReturnCartridge": "E  Return relay cartridge",
        "RestoreRelay": "E  Inspect relay controls" if yard.rack.visible else "E  Restore relay",
        "UseAid": "E  Use first aid",
    }.get(action, "Click  Pulse automaton" if can_pulse else "")
    if action == "ServiceFixture":
        hint = "E  Replace barrier rails" if yard.fixture_contact().broken else "E  Test barrier coupling"
    if action == "Inventory":
        hint = yard.inventory.interaction(yard).get("hint", "")
    if action.is_empty() and not yard.console_focused and yard.model.route == null and yard._near(yard.encounter.global_position, yard.encounter.cycle.reach + 1.5):
        match yard.encounter.cycle.phase:
            PulseCycle.Phase.WARNING:
                hint = "Charging · jump over the wave or step outside the ring"
                if can_pulse:
                    hint += "\nClick  Interrupt charge"
            PulseCycle.Phase.RECOVERY:
                if can_pulse:
                    hint = "Cooling · Click  Pulse automaton"
    var can_cancel: bool = yard.model.own_health > 0 and yard.block != null and yard.block.workshop != null and yard.block.workshop.can_cancel(yard)
    if can_cancel:
        hint = hint + "  ·  G  Cancel shift" if not hint.is_empty() else "G  Cancel shift"
    var near_partner: bool = yard.model.own_health > 0 and yard._near_companion()
    var neighbor = yard.block.courtyard_contact(yard) if yard.model.own_health > 0 and yard.block != null and not yard.console_focused else null
    var party_controls: bool = near_partner and yard.companion.mode() != "AtPost"
    var can_handoff: bool = party_controls and (yard.companion.model.carrying or yard.district_model.carrying > 0)
    if party_controls:
        var inputs := "C  Follow" if yard.companion.mode() == "Waiting" else "C  Wait"
        inputs += "  ·  H  Take parcel" if yard.companion.model.carrying else ("  ·  H  Hand over parcel" if can_handoff else "")
        if not yard.companion.model.carrying:
            inputs += "  ·  R  Part ways"
        hint = inputs if hint.is_empty() else hint + "\n" + inputs
    if near_partner and neighbor == null:
        hint += "  ·  F  Talk to Neri"
    var at_plaza: bool = yard.model.own_health > 0 and yard.block != null and yard.block.plaza != null
    var at_board: bool = at_plaza and yard.block.plaza.reader != null and yard.block.plaza.at_terminal(yard)
    if at_plaza:
        var civic_prompt: String = yard.block.plaza.hint(yard)
        if not civic_prompt.is_empty():
            hint = civic_prompt
    if yard.model.own_health > 0 and yard.block != null and yard.block.quay != null and hint.is_empty():
        hint = yard.block.quay.hint(yard)
    if neighbor != null and not at_board:
        if not hint.is_empty():
            hint += "\n"
        hint += "F  Talk to " + neighbor.resident_name
    yard.notice_time = maxf(0.0, yard.notice_time - delta)
    yard.prompt.text = yard.notice_text if yard.notice_time > 0.0 else hint
    if not yard.console_focused:
        var show_dialogue: bool = at_board or (yard.notice_time > 0.0 and yard.notice_is_dialogue)
        if show_dialogue != (yard.prompt.anchor_top == 1.0):
            yard._position_prompt(show_dialogue, -142.0 if at_board else -94.0)
    if at_board and (yard.pending_action == "talk" or yard.focused_action == "CivicNotice"):
        action = "CivicNotice"
        if yard.pending_action == "talk":
            yard.pending_action = "interact"
    if yard.terminal_session.step(yard, action):
        yard.pending_action = ""
        return
    if yard.pending_action == "talk":
        if neighbor != null:
            yard.courtyard_conversation.emit(int(neighbor.get_meta("person_id")), yard.pawn.global_position, neighbor.global_position)
        elif near_partner:
            yard.action_requested.emit("TalkToCompanion", yard.pawn.global_position)
    elif yard.pending_action == "interact" and action != "":
        yard.action_requested.emit(action, yard.pawn.global_position)
    elif yard.pending_action == "cancel_work" and can_cancel:
        yard.action_requested.emit("CancelShift", yard.pawn.global_position)
    elif yard.pending_action == "return_stewardship" and at_plaza and yard.block.plaza.model.can_return and yard.block.plaza.at_terminal(yard):
        yard.action_requested.emit("ReturnStewardship", yard.pawn.global_position)
    elif yard.pending_action == "companion_order" and party_controls:
        yard.action_requested.emit("Follow" if yard.companion.mode() == "Waiting" else "Wait", yard.pawn.global_position)
    elif yard.pending_action == "companion_handoff" and can_handoff:
        yard.action_requested.emit("TakeParcelBack" if yard.companion.model.carrying else "HandParcel", yard.pawn.global_position)
    elif yard.pending_action == "companion_dismiss" and party_controls and not yard.companion.model.carrying:
        yard.action_requested.emit("Dismiss", yard.pawn.global_position)
    elif yard.pending_action == "pulse":
        yard._request_pulse(can_pulse)
    yard.pending_action = ""

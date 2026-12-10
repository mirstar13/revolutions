extends Node3D
## Static gantry gaps and a deck driven by the recorded release and access state.

const ENTRY := Vector3(43.1, 0, 46.9)
const WALKWAY_START := 46.5
const WALKWAY_END := 56.0
const WIDTH := 6.6
const CENTER_Z := 47.1
const ROUTES := {"Gantry": "Gantry crossed", "Walkway": "Walkway released", "Crew": "Opened by quay crew"}

var stations: Dictionary
var model: Dictionary
var deck := StaticBody3D.new()
var release_a_sign: Label3D
var release_b_sign: Label3D
var east_sign: Label3D
var entry_sign: Label3D

func build(yard: Node3D, layout: Dictionary) -> void:
    for key in ["release_a", "release_b", "east_lock"]:
        var p: Dictionary = layout[key]
        stations[key] = Vector3(p.x * 0.01, 0, p.z * 0.01)
    _platform(yard, 42.0, WALKWAY_START, WIDTH, "#687570")
    _platform(yard, WALKWAY_END, 61.5, WIDTH, "#687570")
    for x in [48.5, 51.4, 54.3]:
        _platform(yard, x - 0.62, x + 0.62, 3.2, "#7b857d")
        for edge in [-0.52, 0.52]:
            yard._box(self, Vector3(x + edge, 0.015, CENTER_Z), Vector3(0.16, 0.03, 3.2), "#dfb779")
    yard._box(self, Vector3(51.5, -2.05, CENTER_Z), Vector3(19.0, 0.1, WIDTH), "#304e54")
    for x in [46.3, 56.15]:
        for z in [44.0, 50.2]:
            yard._box(self, Vector3(x, 1.5, z), Vector3(0.46, 3.0, 0.46), "#67716a", true)
        yard._box(self, Vector3(x, 2.92, CENTER_Z), Vector3(0.46, 0.26, WIDTH), "#67716a")
    for z in [43.8, 50.4]:
        yard._box(self, Vector3(51.7, 1.15, z), Vector3(19.5, 2.3, 0.3), "#54655f", true)
    yard._box(self, Vector3(61.35, 1.15, CENTER_Z), Vector3(0.3, 2.3, WIDTH), "#54655f", true)
    add_child(deck)
    var center := (WALKWAY_START + WALKWAY_END) * 0.5
    yard._box(deck, Vector3(center, -0.15, CENTER_Z), Vector3(WALKWAY_END - WALKWAY_START, 0.30, 6.28), "#536965", true)
    for x in [47.4, 49.8, 52.2, 54.6]:
        yard._box(deck, Vector3(x, 0.012, CENTER_Z + 1.7), Vector3(1.5, 0.024, 0.13), "#88bfa7")
    release_a_sign = _station(yard, stations.release_a)
    release_b_sign = _station(yard, stations.release_b)
    east_sign = _station(yard, stations.east_lock)
    entry_sign = yard._sign("", Vector3(44.0, 2.8, CENTER_Z))

func _platform(yard: Node3D, start: float, finish: float, width: float, color: String) -> void:
    yard._box(self, Vector3((start + finish) * 0.5, -0.25, CENTER_Z), Vector3(finish - start, 0.5, width), color, true)

func _station(yard: Node3D, at: Vector3) -> Label3D:
    yard._box(self, at + Vector3(0, 0.46, 0.38), Vector3(0.86, 0.92, 0.54), "#4b6860", true)
    yard._box(self, at + Vector3(0, 0.96, 0.34), Vector3(0.95, 0.12, 0.58), "#9f9e86")
    return yard._sign("", at + Vector3.UP * 1.68)

func update_model(snapshot: Dictionary) -> void:
    model = snapshot
    var route: Variant = model.route
    deck.visible = route != null or (model.release_a and model.release_b)
    for node in deck.get_children():
        if node is CollisionShape3D:
            node.set_deferred("disabled", not deck.visible)
    release_a_sign.text = "WALKWAY RELEASE A" + (" · SET" if model.release_a else "")
    release_b_sign.text = "WALKWAY RELEASE B" + (" · SET" if model.release_b else "")
    east_sign.text = "FREIGHT ACCESS\n" + (ROUTES[route] if route != null else "LOCKED")
    entry_sign.text = "FREIGHT BASIN\n" + status().replace(" or ", "\nOR ")

func status() -> String:
    if model.route != null:
        return ROUTES[model.route]
    if deck.visible:
        return "Walkway down · open the east lock"
    return "Jump the marked gantry gaps or set releases A and B"

func contact(yard: Node3D, reach: float) -> String:
    if model.route != null:
        return ""
    if not model.release_a and _at(yard, stations.release_a, reach):
        return "SetFreightReleaseA"
    if not model.release_b and _at(yard, stations.release_b, reach):
        return "SetFreightReleaseB"
    if _at(yard, stations.east_lock, reach):
        return "OpenFreight"
    return ""

func _at(yard: Node3D, at: Vector3, reach: float) -> bool:
    return yard.pawn.position.y >= -0.15 and yard._near(at, reach) and yard._visible_target(at)

func contains(at: Vector3) -> bool:
    return at.x >= 42.0 and absf(at.z - CENTER_Z) <= WIDTH * 0.5

func recover_fall(yard: Node3D) -> void:
    var at: Vector3 = yard.pawn.position
    if at.y < -1.35 and contains(at):
        yard.pawn.position = ENTRY
        yard.pawn.velocity = Vector3.ZERO
        yard.pawn.reset_physics_interpolation()
        yard.flash_notice("Back at the basin entrance · try the gantry or use the releases")

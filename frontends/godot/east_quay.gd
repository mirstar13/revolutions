extends Node3D
## The quay presents separate pump and market stocks and the next repair action.

const FreightBasin = preload("res://freight_basin.gd")
const LocalAmbience = preload("res://local_ambience.gd")
const Worklight := preload("res://assets/industrial/models/relay_worklight.glb")
const PumpLoop := preload("res://assets/waterfront/pump_loop.wav")

const MODE := {
    "Offline": "Pump offline",
    "Full": "Full service",
    "Standby": "Limited service · standby",
    "CrewStandby": "Limited service · restored by crew",
}

var freight: FreightBasin
var model: Dictionary
var stations: Dictionary
var pump_sign: Label3D
var market_sign: Label3D
var spares_sign: Label3D
var signal_a_sign: Label3D
var signal_b_sign: Label3D
var market_freight: Node3D
var water_indicator: MeshInstance3D
var spare_mesh: MeshInstance3D
var pump_hum := LocalAmbience.new()
var pump_light := OmniLight3D.new()
var pump_tube: StandardMaterial3D
var service_bars: Array[StandardMaterial3D] = []

func build(yard: Node3D, snapshot: Dictionary) -> void:
    for key in ["controls", "spares", "signal_a", "signal_b", "market"]:
        stations[key] = _point(snapshot.layout[key])
    yard._box(self, Vector3(29.67, -0.25, 49.2), Vector3(25.15, 0.5, 16.25), "#626b64", true)
    var rail := preload("res://guard_rail.tscn").instantiate() as StaticBody3D
    add_child(rail)
    rail.position = Vector3(32.4, 0, 54.9)
    yard._box(self, Vector3(29.7, 1.65, 57.3), Vector3(25.1, 3.3, 0.45), "#596763", true)
    if yard.connected:
        # The slip itself closes the middle span. Keep the canal parapet.
        yard._collision_box(self, Vector3(21.33,1.08,41.1), Vector3(8.36,2.16,.45))
        yard._box(self,Vector3(21.33,.19,41.1),Vector3(8.36,.38,.45),"#596763")
        yard._box(self,Vector3(41.38,1.65,41.1),Vector3(1.76,3.3,.45),"#596763",true)
    else:
        yard._collision_box(self, Vector3(29.7, 1.65, 41.1), Vector3(25.1, 3.3, .45))
        yard._box(self, Vector3(23.62, .19, 41.1), Vector3(12.94, .38, .45), "#596763")
        yard._box(self, Vector3(36.17, 1.65, 41.1), Vector3(12.16, 3.3, .45), "#596763")
    if snapshot.get("freight") != null:
        yard._box(self, Vector3(42.15, 1.65, 42.45), Vector3(0.42, 3.3, 2.7), "#586561", true)
        yard._box(self, Vector3(42.15, 1.65, 53.85), Vector3(0.42, 3.3, 6.9), "#586561", true)
        freight = FreightBasin.new()
        add_child(freight)
        freight.build(yard, snapshot.layout.freight)
    else:
        yard._box(self, Vector3(42.15, 1.65, 49.2), Vector3(0.42, 3.3, 16.2), "#586561", true)
    yard._box(self, Vector3(29.6, 0.012, 47.2), Vector3(24.6, 0.024, 1.5), "#8f8067")
    yard._box(self, Vector3(39.1, 2.4, 51.2), Vector3(5.5, 4.8, 3.3), "#756c60", true)
    yard._box(self, Vector3(39.1, 4.95, 51.2), Vector3(5.8, 0.3, 3.6), "#4c655f")
    yard._box(self, Vector3(32.4, 0.84, 55.8), Vector3(3.2, 1.68, 0.78), "#72715e", true)
    yard._sign("EAST QUAY", Vector3(19.2, 3.25, 47.15)).reparent(self)
    yard._sign("PUMP HOUSE", Vector3(39.0, 3.5, 49.52)).reparent(self)
    _station(yard, stations.controls, "#46726a")
    _station(yard, stations.spares, "#918164")
    _station(yard, stations.signal_a, "#7b695d")
    _station(yard, stations.signal_b, "#7b695d")
    _build_pump_service(yard)
    LocalAmbience.place(self, Vector3(30, 0, 41.1), preload("assets/district/water.wav"), -14, 6, 21)
    yard._box(self, stations.market + Vector3(0, 1.2, 0.28), Vector3(2.6, 2.4, 0.75), "#637c72", true)
    yard._box(self, stations.market + Vector3(0, 2.75, -0.03), Vector3(4.0, 0.18, 2.1), "#556f66")
    spare_mesh = yard._box(self, stations.spares + Vector3(0, 1.07, 0.3), Vector3(0.68, 0.4, 0.48), "#d8b27b")
    water_indicator = yard._box(self, stations.market + Vector3(0, 1.55, -0.15), Vector3(1.45, 0.22, 0.06), "#b99566")
    if freight != null:
        market_freight = Node3D.new()
        add_child(market_freight)
        var cargo_pos: Vector3 = stations.market + Vector3(2.15, 0, 0.18)
        yard._box(market_freight, cargo_pos + Vector3.UP * 0.31, Vector3(1.05, 0.62, 0.74), "#927d5f")
        yard._box(market_freight, cargo_pos + Vector3(0.13, 0.87, 0.03), Vector3(0.69, 0.5, 0.58), "#ae9872")
    pump_sign = yard._sign("", stations.controls + Vector3(0.0, 1.99, 0.63))
    pump_sign.billboard = BaseMaterial3D.BILLBOARD_DISABLED
    pump_sign.rotation.y = PI
    pump_sign.pixel_size = .0035
    market_sign = yard._sign("", stations.market + Vector3.UP * 3.32)
    spares_sign = yard._sign("", stations.spares + Vector3.UP * 1.77)
    signal_a_sign = yard._sign("", stations.signal_a + Vector3.UP * 1.78)
    signal_b_sign = yard._sign("", stations.signal_b + Vector3.UP * 1.78)
    for sign in [pump_sign, market_sign, spares_sign, signal_a_sign, signal_b_sign]:
        sign.reparent(self)
    update_model(snapshot)

func _point(point: Dictionary) -> Vector3:
    return Vector3(point.x * 0.01, 0, point.z * 0.01)

func _station(yard: Node3D, at: Vector3, color: String) -> void:
    yard._box(self, at + Vector3(0, 0.43, 0.31), Vector3(1.16, 0.86, 0.56), color, true)
    yard._box(self, at + Vector3(0, 0.88, 0.30), Vector3(1.28, 0.11, 0.69), "#b0a380")

func _build_pump_service(yard: Node3D) -> void:
    var housing := Worklight.instantiate() as Node3D
    housing.position = stations.controls + Vector3(0.0, 2.75, 0.83)
    add_child(housing)
    var strip: MeshInstance3D = yard._box(self, housing.position + Vector3.DOWN * 0.11, Vector3(1.28, 0.05, 0.10), "#817d6a")
    pump_tube = strip.material_override as StandardMaterial3D
    pump_tube.emission = Color("#eed6a9")
    pump_light.position = housing.position + Vector3(0.0, -0.29, -0.16)
    pump_light.light_color = pump_tube.emission
    pump_light.omni_range = 5.7
    add_child(pump_light)
    pump_hum.position = stations.controls + Vector3(0.8, 0.86, 0.9)
    pump_hum.configure(PumpLoop, 3.2, 15.0)
    add_child(pump_hum)
    # Three pilot windows below the controls read even against the backlight.
    for i in 3:
        var at: Vector3 = stations.controls + Vector3((i - 1) * .32, .61, .013)
        var window: MeshInstance3D = yard._box(self, at, Vector3(.26, .12, .05), "#313a39")
        service_bars.append(window.material_override)

func contains(at: Vector3) -> bool:
    return (at.x >= 17.2 and at.x <= 42.2 and at.z >= 41.1 and at.z <= 57.3) or (freight != null and freight.contains(at))

func update_model(snapshot: Dictionary) -> void:
    model = snapshot
    if freight != null:
        freight.update_model(snapshot.freight)
    pump_sign.text = "PUMP CONTROLS\n" + MODE[model.mode]
    market_sign.text = "MARKET CISTERN\nDaily water %d / %d · Stock %d\nLocal welfare %d / 100" % [model.last_served, model.layout.market_demand, model.market_stock, model.welfare]
    if freight != null:
        var open: bool = model.freight.route != null
        market_freight.visible = open
        market_sign.text += "\nFreight access open" if open else "\nFreight access closed"
    var spare_status := "CARTRIDGE READY" if model.spare_available else "CARTRIDGE CHECKED OUT"
    if model.mode == "Full":
        spare_status = "CARTRIDGE INSTALLED"
    spares_sign.text = "SPARE DEPOT\n" + spare_status
    signal_a_sign.text = "STANDBY SIGNAL A\n" + ("READY" if model.signal_a else "OFF")
    signal_b_sign.text = "STANDBY SIGNAL B\n" + ("READY" if model.signal_b else "OFF")
    spare_mesh.visible = model.spare_available
    var power: float = {"Offline": 0.0, "Standby": 0.42, "CrewStandby": 0.42, "Full": 1.0}[model.mode]
    var tint := Color("#89efd1") if model.mode == "Full" else Color("#ffb564")
    var lit := 3 if model.mode == "Full" else (1 if power > 0 else 0)
    for i in service_bars.size():
        var bar := service_bars[i]
        bar.emission_enabled = i < lit
        bar.albedo_color = tint if i < lit else Color("#313a39")
        bar.emission = tint
    pump_light.light_color = tint
    pump_tube.emission = tint
    pump_light.visible = power > 0.0
    pump_light.light_energy = power * 1.2
    pump_tube.emission_enabled = pump_light.visible
    pump_tube.emission_energy_multiplier = power
    pump_tube.albedo_color = Color("#817d6a").lerp(pump_tube.emission, power)
    var pump_gain := -20.0 if model.mode == "Full" else -29.0
    pump_hum.set_level(pump_gain if power > 0.0 else LocalAmbience.SILENCE, lerpf(0.58, 1.0, power))
    var material := water_indicator.material_override as StandardMaterial3D
    material.albedo_color = Color("#84cbb0") if model.last_served >= model.layout.market_demand else Color("#bc9a67")
    water_indicator.scale.x = 0.2 + 0.8 * float(model.last_served) / float(model.layout.market_demand)

func _at(yard: Node3D, station: String) -> bool:
    return yard._near(stations[station], model.use_cm * 0.01) and yard._visible_target(stations[station])

func contact(yard: Node3D) -> String:
    if _at(yard, "spares"):
        if model.spare_available:
            return "TakeSpare"
        if model.carrying_spare:
            return "ReturnSpare"
    if _at(yard, "controls"):
        if model.carrying_spare:
            return "InstallSpare"
        if model.mode == "Offline" and model.signal_a and model.signal_b:
            return "StartStandby"
    if model.mode == "Offline":
        if not model.signal_a and _at(yard, "signal_a"):
            return "SetSignalA"
        if not model.signal_b and _at(yard, "signal_b"):
            return "SetSignalB"
    return freight.contact(yard, model.use_cm * 0.01) if freight != null else ""

func hint(yard: Node3D) -> String:
    if model.mode == "Offline" and _at(yard, "controls") and contact(yard).is_empty():
        return "Install the spare cartridge or prepare both standby signals."
    return ""

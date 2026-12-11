extends Node3D
## A visual resident follows a local path supplied by Rust. Motion is presentation only.

const COAT_COLORS := ["#637e78", "#716a64", "#807250", "#777d91"]
const PUBLIC_ACTIVITY := {
    "ClinicShift": "Clinic shift",
    "WorkshopShift": "Workshop shift",
    "Market": "Market walk",
    "Canal": "Canal walk",
    "Home": "Home courtyard",
}

var figure := preload("res://assets/district_figure.tscn").instantiate() as Node3D
var label := Label3D.new()
var start: Vector3
var finish: Vector3
var clock := 0.0
var paused := false
var route_motion := true
var street_length := 1.0
var resident_name := ""
var talk_radius := 0.0

func _ready() -> void:
    add_child(figure)
    var id := int(get_meta("person_id"))
    figure.scale = Vector3.ONE * 0.8
    var torso := figure.get_node("Torso/Shape") as MeshInstance3D
    var coat := torso.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
    coat.albedo_color = Color(COAT_COLORS[id % COAT_COLORS.size()])
    for piece in ["Torso", "ArmL", "ArmR"]:
        figure.get_node(piece + "/Shape").material_override = coat
    label.position = Vector3(0, 1.65, 0)
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.font_size = 30
    label.outline_size = 9
    label.hide()
    add_child(label)

func _point(point: Dictionary) -> Vector3:
    return Vector3(point.x * 0.01, 0, point.z * 0.01)

func assign(resident: Dictionary) -> void:
    resident_name = resident.name
    talk_radius = float(resident.get("talk_cm", 0)) * 0.01
    label.text = "%s\n%s" % [resident_name, PUBLIC_ACTIVITY[resident.activity]]
    var new_start := _point(resident.start)
    var new_finish := _point(resident.end)
    var lateral := (new_finish - new_start).normalized().cross(Vector3.UP)
    var offset := (float(resident.slot) - (float(resident.slots) - 1.0) * 0.5) * 0.33
    var lane_start := new_start + lateral * offset
    var lane_end := new_finish + lateral * offset
    if start == lane_start and finish == lane_end:
        return
    start = lane_start
    finish = lane_end
    street_length = maxf(start.distance_to(finish), 0.1)
    clock = street_length * 2.0 * float(resident.slot) / float(resident.slots)
    _update_pose()

func _update_pose() -> void:
    position = start.lerp(finish, pingpong(clock, street_length) / street_length)
    var facing := finish - start if clock < street_length else start - finish
    if facing.length_squared() > 0.001:
        rotation.y = atan2(-facing.x, -facing.z)
    figure.position.y = absf(sin(clock * 8.0)) * 0.027

func _process(delta: float) -> void:
    if route_motion and not paused:
        clock = fposmod(clock + delta * 0.73, street_length * 2.0)
        _update_pose()
    var camera := get_viewport().get_camera_3d()
    label.visible = camera != null and global_position.distance_squared_to(camera.global_position) < 14.0

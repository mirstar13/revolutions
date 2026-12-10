extends Node3D
## A visual resident follows a local path supplied by Rust. Motion is presentation only.

const COAT_COLORS := ["#637e78", "#716a64", "#807250", "#777d91"]
const PUBLIC_ACTIVITY := {
    "ClinicShift": "Clinic shift",
    "WorkshopShift": "Workshop shift",
    "Market": "Market walk",
    "Canal": "Canal walk",
}

var figure := Node3D.new()
var label := Label3D.new()
var start: Vector3
var finish: Vector3
var clock := 0.0
var paused := false
var route_motion := true
var street_length := 1.0

func _ready() -> void:
    add_child(figure)
    var id := int(get_meta("person_id"))
    var coat := Color(COAT_COLORS[id % COAT_COLORS.size()])
    _part(Vector3(0, 0.68, 0), Vector3(0.37, 0.65, 0.22), coat)
    _part(Vector3(0, 1.13, 0), Vector3(0.25, 0.27, 0.24), Color("#c4a48a"))
    _part(Vector3(-0.09, 0.24, 0), Vector3(0.14, 0.48, 0.19), Color("#454b51"))
    _part(Vector3(0.09, 0.24, 0), Vector3(0.14, 0.48, 0.19), Color("#454b51"))
    # Forward-facing coat detail makes direction clear when residents turn.
    _part(Vector3(0, 0.90, -0.12), Vector3(0.14, 0.08, 0.04), coat.lightened(0.25))
    label.position = Vector3(0, 1.55, 0)
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.font_size = 30
    label.outline_size = 9
    label.hide()
    add_child(label)

func _part(at: Vector3, size: Vector3, color: Color) -> void:
    var mesh := BoxMesh.new()
    mesh.size = size
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    var piece := MeshInstance3D.new()
    piece.mesh = mesh
    piece.material_override = material
    piece.position = at
    figure.add_child(piece)

func _point(point: Dictionary) -> Vector3:
    return Vector3(point.x * 0.01, 0, point.z * 0.01)

func assign(resident: Dictionary) -> void:
    label.text = "%s\n%s" % [resident.name, PUBLIC_ACTIVITY[resident.activity]]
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

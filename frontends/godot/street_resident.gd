extends Node3D
## A visual resident follows a local path supplied by Rust. Motion is presentation only.

const COAT_COLORS := ["#637e78", "#716a64", "#807250", "#777d91"]
const DistrictFigure = preload("res://district_figure.gd")
const PUBLIC_ACTIVITY := {
    "ClinicShift": "Clinic shift",
    "WorkshopShift": "Workshop shift",
    "Market": "Market walk",
    "Canal": "Canal walk",
    "Home": "Home courtyard",
}

var figure := DistrictFigure.new()
var label := Label3D.new()
var start: Vector3
var finish: Vector3
var clock := 0.0
var paused := false
var route_motion := true
var street_length := 1.0
var resident_name := ""
var talk_radius := 0.0
var visibility_timer := 0.0

func _ready() -> void:
    if has_meta("look"): figure.dress(get_meta("look"))
    add_child(figure)
    var id := int(get_meta("person_id"))
    if figure.appearance.is_empty():
        figure.scale = Vector3.ONE * 0.8
        figure.set_appearance(id)
        figure.set_coat(Color(COAT_COLORS[id % COAT_COLORS.size()]))
    label.position = Vector3(0, 2.04, 0)
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.font_size = 30
    label.outline_size = 9
    label.hide()
    add_child(label)

func _point(point: Dictionary) -> Vector3:
    return Vector3(point.x * 0.01, 0, point.z * 0.01)

func assign(resident: Dictionary, entry := {}) -> void:
    resident_name = resident.name
    talk_radius = float(resident.get("talk_cm", 0)) * 0.01
    label.text = "%s\n%s" % [resident_name, PUBLIC_ACTIVITY[resident.activity]]
    var new_start := _point(resident.start)
    var new_finish := _point(resident.end)
    var lateral := (new_finish - new_start).normalized().cross(Vector3.UP)
    var offset := (float(resident.slot) - (float(resident.slots) - 1.0) * 0.5) * 0.60
    var lane_start := new_start + lateral * offset
    var lane_end := new_finish + lateral * offset
    # Leave the physical approach for people actually walking through
    # intake. Keep both pairs of lanes outside the jambs and leave one
    # chase-arm length clear at the door. Preserve path length and phase.
    if resident.activity=="ClinicShift" and not entry.is_empty():
        var x: float = entry.at.x + signf(offset*lateral.x)*(entry.half+.55+absf(offset))
        lane_start.x = x
        lane_end.x = x
        var setback := maxf(0,lane_end.z-(entry.at.z-3.25))
        lane_start.z -= setback
        lane_end.z -= setback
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

func pose_movement(speed: float, grounded := true, carrying := false) -> void:
    figure.pose(speed, grounded, carrying)

func _process(delta: float) -> void:
    if route_motion:
        if not paused:
            clock = fposmod(clock + delta * 0.73, street_length * 2.0)
            _update_pose()
        pose_movement(0.0 if paused else 0.73)
    visibility_timer -= delta
    if visibility_timer > 0: return
    visibility_timer = .16
    var camera := get_viewport().get_camera_3d()
    if camera and not figure.appearance.is_empty(): figure.update_distance(global_position.distance_to(camera.global_position))
    label.visible = camera != null and global_position.distance_squared_to(camera.global_position) < 14.0 and camera.to_local(label.global_position).z < -1.6

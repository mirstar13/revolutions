extends "res://window_smoke.gd"
## One pawn, one camera, unpaused from the Yard to the quay. Also used
## for Movie Maker. The clock, workers and encounters follow normal play.

var at_clinic := false
var crowd_gap := INF

func monitor() -> void:
    super()
    if not measured or not at_clinic: return
    var eye := root.get_camera_3d().global_position
    for person in game.yard.block.street_residents.values():
        var feet: Vector3 = person.global_position
        var nearest := Geometry3D.get_closest_point_to_segment(eye,feet,feet+Vector3.UP*1.82)
        crowd_gap = minf(crowd_gap,eye.distance_to(nearest))

func from_court() -> void:
    await walk(-17.7,48.15)
    await walk(-4.75,48.15,true)
    await walk(-4.75,36.73,true)
    await walk(-6.4,35.87)
    await walk(-6.4,23.44,true)
    at_clinic = true
    await walk(-2.75,23.44)
    await face(-2.75,26.8,.22)
    await frames(44)
    await walk(-2.75,24.88)
    await passage()
    await walk(-2.75,26)
    await frames(34)
    await face(-3.85,20.5,-.10)
    await frames(59)
    await face(-2.75,21.5,-.10)
    await walk(-2.75,27.56,false,true)
    await walk(1.95,27.9)
    await face(5.2,21.82,-.06)
    await frames(95)
    await walk(0,29.03)
    await face(0,31.12,-.06)
    await frames(47)
    await key(KEY_E)
    check(game.state.district.briefed,"Met intake on the way to work")
    await frames(68)
    await walk(-2.75,27.48)
    await walk(-2.75,24.6)
    await walk(-2.75,17.05)
    at_clinic = false
    print("PAVEMENT ",view," clearance_m=",crowd_gap)
    check(is_finite(crowd_gap) and crowd_gap>.38,"Camera clear of the street queue")

func to_quay() -> void:
    await walk(5.38,21.05)
    await walk(5.38,35.87,true)
    await walk(4.85,47.51,true)
    await walk(17.65,47.51,true)
    await walk(33,47.51,true)
    await face(33,41.1,.21)
    await frames(47)
    await walk(33,42.45)
    await passage()
    await walk(33,39.58)
    await face(33,35.6,.18)
    await frames(46)
    await walk(33,35.6)
    await frames(49)
    var shift = game.spaces.shift
    var orra: Vector3 = shift.guard.global_position
    print("ORRA ",orra," feet=",actor.position)
    await walk(33,29.52)
    await walk(orra.x,orra.z+1.4)
    await face(orra.x,orra.z,-.14)
    await frames(72)
    check(game.state.shift.phase==null and not shift.equipped,"Quiet access without issue")
    await walk(orra.x,29.52,false,true)
    await walk(33,39.44)
    await walk(33,45.26)
    await frames(57)
    await face(33,40,.12)
    await frames(70)

func _run() -> void:
    await start()
    await see_street()
    await from_court()
    await works()
    await to_quay()
    check(spaces==["court.1","court.2","court.1","clinic.street","clinic.intake","clinic.street",
        "workshop.office","clinic.street","salt.house","clinic.street"],"All five links, twice in one walk")
    await finish("district-walk")

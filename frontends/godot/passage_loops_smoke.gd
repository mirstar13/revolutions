extends "res://flights_smoke.gd"
## Repeat the same production approach at three speeds, including one
## complete backward return per link. Check the struts as well as free space.

func inspect(id: String) -> void:
    var link: Dictionary = game.spaces.walk.links[id]
    var center: Vector3 = link.at+Vector3.UP*1.35
    for side in [-1,1]:
        if link.run>0:
            var origin: Vector3 = link.at + Vector3(0,.49,.40)
            check(solid(origin,origin+Vector3.RIGHT*side*(link.half+.3)),id+" stair guard")
        else:
            var jamb: Vector3 = center+Vector3.RIGHT*side*(link.half+.10)
            check(solid(jamb+Vector3.FORWARD*.52,jamb+Vector3.BACK*.52),id+" solid jamb")
    for direction in [-1,1]:
        var at: Vector3 = link.at+Vector3.BACK*direction*.12
        check(solid(at+Vector3.UP*.3,at-Vector3.UP*.25),id+" continuous floor")
        check(not solid(at+Vector3.UP*.31,at+Vector3.UP*1.90),id+" head clearance")
    check(not solid(center+Vector3.FORWARD*.55,center+Vector3.BACK*.55),id+" unobstructed sight")

func repeat_link(id: String, origin: float, destination: float) -> void:
    var link: Dictionary = game.spaces.walk.links[id]
    check(game.state.space==link.a and absf(actor.position.x-link.at.x)<.12,"Walk to "+id)
    if link.run==0:
        var d: Dictionary = game.spaces.walk.door_at(actor.position)
        check(not d.is_empty(),id+" reachable latch")
        if not d.open: await key(KEY_E)
        await frames(30)
        check(d.open and not d.moving,id+" open")
    inspect(id)
    var first := steps
    var n := spaces.size()
    for i in 3:
        if i==2:
            Input.action_press(&"yard_crouch")
            await frames(17)
        await walk(link.at.x,destination,i==0)
        check(game.state.space==link.b and spaces.size()==n+i*2+1 and actor.crouched==(i==2),id+" forward "+str(i))
        await frames(13)
        await walk(link.at.x,origin,i==0,i==1)
        check(game.state.space==link.a and spaces.size()==n+i*2+2 and actor.crouched==(i==2),id+" reverse "+str(i))
        if i==2:
            Input.action_release(&"yard_crouch")
            await frames(18)
    print("LOOPS ",id," ",view," trips=3 steps=",steps-first," events=",spaces.size()-n," pawn=",pawn_id," camera=",camera_id)

func sprint(ticks: int) -> void:
    Input.action_press(&"yard_run")
    Input.action_press(&"yard_forward")
    await frames(ticks)
    Input.action_release(&"yard_run")
    Input.action_release(&"yard_forward")
    await frames(18)

# Slide along the Hall wall, stop against the near gatepost, then turn
# through the arch. The shoulder and camera probe must miss the stone.
func market_gate() -> void:
    await walk(-6.16,37.65,true)
    await face(-27.64,45.68)
    await sprint(244)
    check(actor.position.distance_to(Vector3(-16.62,0,43.49))<.1,"Stopped against the west post")
    await face(-17.7,47.51)
    await sprint(42)
    check(actor.position.z>46 and actor.position.x < -17,"Rounded the post")
    await walk(-17.7,48.15)

func _run() -> void:
    await start()
    await walk(0,16.98)
    await walk(4.25,17.05)
    await repeat_link("workshop.stairs",17.05,10.24)
    await walk(0,17.05)
    await walk(-2.75,24.80)
    await repeat_link("clinic.entry",24.80,27.47)
    await walk(-6.43,23.91)
    await walk(-6.4,35.87,true)
    await market_gate()
    await walk(-28.2,48.15,true)
    await walk(-28.2,45.92)
    await repeat_link("court.entry",45.92,43.04)
    await walk(-28.2,43.04)
    await repeat_link("court.stairs",43.04,36.48)
    await walk(-28.2,47.51)
    await walk(-17.65,47.51,true)
    await walk(-4.75,47.51,true)
    await walk(4.85,47.51,true)
    await walk(17.65,47.51,true)
    await walk(33,47.51,true)
    await walk(33,42.45)
    await repeat_link("quay.slip",42.45,39.58)
    check(spaces.size()==32 and game.state.shift.phase==null,"32 events, no incident")
    await finish("loops")

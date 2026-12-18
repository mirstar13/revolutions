extends "../court/kit.gd"
## Only the notice and the doors stay on the street. Use its existing batches.
const Shift = preload("campaign_shift.gd")
var notice: Vector3
var heading: Label3D

func build(host: Node3D, shift: Dictionary, landing: Vector3) -> void:
    start(host)
    notice = Vector3(shift.notice.x*.01,0,shift.notice.z*.01)
    var board := notice+Vector3(1.0,1.43,.2)
    box(board,Vector3(.1,1.34,1.92),"teal",true)
    for side in [-.81,.81]:
        box(board+Vector3(0,-.34,side),Vector3(.14,2.18,.09),"wood")
    box(board+Vector3(-.06,.02,0),Vector3(.035,.95,1.72),"linen")
    box(board+Vector3(0,.7,0),Vector3(.21,.08,2.05),"wood")
    heading = yard._sign("",board+Vector3(-.1,.04,0))
    heading.reparent(self)
    heading.billboard = BaseMaterial3D.BILLBOARD_DISABLED
    heading.rotation.y = -PI*.5
    heading.font_size = 34
    heading.pixel_size = .004
    heading.outline_size = 0
    heading.modulate = Color("#632f20")
    var label: Label3D = yard._sign("QUAY NOTICE",board+Vector3.UP*.94)
    label.reparent(self)
    label.pixel_size = .0048

    if yard.connected:
        bake()
        return
    var door := landing + Vector3(0,1.36,-1.03)
    box(door,Vector3(3.8,2.82,.15),"steel",true)
    for side in [-1,1]:
        box(door+Vector3(side*2.35,.32,-.04),Vector3(1.1,3.35,.18),"brick")
        box(door+Vector3(side*2.35,-.96,.03),Vector3(1.1,.86,.09),"teal")
        box(door+Vector3(side*.8,-.16,.11),Vector3(1.54,2.42,.09),"wood")
        box(door+Vector3(side*.8,.18,.17),Vector3(1.26,.5,.05),"glass")
        for pane in [-.22,.22]:
            box(door+Vector3(side*.8+pane,.18,.21),Vector3(.04,.5,.04),"steel")
        box(door+Vector3(side*.16,-.31,.24),Vector3(.06,.32,.1),"steel")
        box(door+Vector3(side*.8,-1.14,.17),Vector3(1.54,.34,.06),"steel")
        pipe(door+Vector3(side*2.56,-1.36,.1),door+Vector3(side*2.56,2.26,.1),.105)
    box(door+Vector3(0,1.51,.25),Vector3(4.22,.16,1.2),"rust")
    signboard(door+Vector3(0,1.05,.2),"LOADING SLIP",3.18)
    box(landing,Vector3(2.6,.04,.16),"ochre")
    bake()

func refresh(phase: Variant) -> void:
    var status: String = {"Escaped":"SHIFT CLEAR", "Overrun":"CURFEW"}.get(phase,"NIGHT SHIFT")
    heading.text = "EAST QUAY\n—  SALT HOUSE  —\n" + status

# Cache the script and shared resources with this edition's doorway.
# Geometry, lights, actors and physics belong to the mounted room alone.
func mount_shift() -> Node3D:
    return Shift.new()

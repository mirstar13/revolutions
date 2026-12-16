extends Node3D
## These fixtures exist only in the edition with the quay connection.
var notice: Vector3
var heading: Label3D

func build(yard: Node3D, shift: Dictionary, landing: Vector3) -> void:
    notice = Vector3(shift.notice.x*.01,0,shift.notice.z*.01)
    var board := notice+Vector3(1.0,1.43,.2)
    yard._box(self,board,Vector3(.1,1.34,1.92),"#43564f")
    for side in [-.81,.81]:
        yard._box(self,board+Vector3(0,-.34,side),Vector3(.14,2.18,.09),"#836146")
    yard._box(self,board+Vector3(-.06,.02,0),Vector3(.035,.95,1.72),"#ded2ab")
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
    var door := landing + Vector3(0,1.36,-1.03)
    yard._box(self,door,Vector3(3.8,2.82,.15),"#305058")
    for x in [-1,1]:
        yard._box(self,door+Vector3(x*.8,-.16,.11),Vector3(1.54,2.42,.09),"#806953")
        yard._box(self,door+Vector3(x*.8,.45,.17),Vector3(1.26,.56,.05),"#c9b57e")
    yard._box(self,door+Vector3(0,1.42,.25),Vector3(4.22,.16,1.2),"#ab673a")
    var sign: Label3D = yard._sign("SALT HOUSE\nLOADING SLIP",door+Vector3(0,.99,.23))
    sign.reparent(self)
    sign.billboard = BaseMaterial3D.BILLBOARD_DISABLED
    sign.pixel_size = .0046
    yard._box(self,landing,Vector3(2.6,.04,.16),"#dbb15a")

func refresh(phase: Variant) -> void:
    var status: String = {"Escaped":"SHIFT CLEAR", "Overrun":"CURFEW"}.get(phase,"NIGHT SHIFT")
    heading.text = "EAST QUAY\n—  SALT HOUSE  —\n" + status

extends "kit.gd"

const LANDING_HEIGHTS = {"court.stairs":{"court.1":3.2}}
# Keys match the Rust manifest. Coordinates of local destinations are in
# district metres, relative to this presentation volume, like the furniture.
const PLANS = {
    "salt.house":{"title":"SALT HOUSE","builder":"shift","wall":"brick","dado":"teal"},
    "workshop.office":{
        "builder":"works", "title":"VELIN WORKS", "height":4.1,
        "wall":"brick", "dado":"steel", "light":"ffcc92",
        "anchors":{"office":Vector3(6.6,0,12.5), "packing":Vector3(8.9,0,17.55),
            "press":Vector3(6.5,0,17.4), "stock":Vector3(4.54,0,10.3)}},
    "clinic.intake":{
        "builder":"clinic", "title":"CANAL CLINIC", "height":3.3,
        "wall":"cream", "dado":"teal", "light":"d2f3ff",
        "anchors":{"reception":Vector3(0,0,25.9), "waiting":Vector3(-2.7,0,26.8),
            "treatment.door":Vector3(2.4,0,24), "treatment.staff":Vector3(2.4,0,21.6)}},
    "court.1":{
        "builder":"home", "title":"WORKERS’ COURT  /  1", "height":3.2,
        "wall":"lime", "dado":"sage", "light":"ffcd8e", "locker":2, "address":0,
        "anchors":{"hall":Vector3(-28.2,0,44.08), "kitchen":Vector3(-25.5,0,44.08),
            "bedroom.door":Vector3(-23.56,0,42.4), "bedroom":Vector3(-23.56,0,39.15),
            "storage":Vector3(-21.6,0,42.22)}},
    "court.2":{
        "builder":"home", "title":"WORKERS’ COURT  /  2", "height":3.2,
        "wall":"ochre", "dado":"wood", "light":"ffdda7", "locker":3, "address":1,
        "anchors":{"hall":Vector3(-28.2,0,41.6), "kitchen":Vector3(-24.4,0,43.04),
            "bedroom.door":Vector3(-23.56,0,42.4), "bedroom":Vector3(-23.56,0,39.15),
            "storage":Vector3(-25.74,0,43.04)}}
}
var title: String
var locker := 0
var plan: Dictionary
var base := 40.0

var connected := false
var glazing: StaticBody3D

func furnish(host: Node3D, room: Dictionary, state: Dictionary, links := {}) -> void:
    start(host)
    connected = not links.is_empty()
    if connected: base = position.y
    else: position.y = base
    plan = PLANS[room.id]
    title = plan.title
    if plan.builder == "shift":
        if connected:
            entrance(links["quay.slip"],room.min.x*.01,room.max.x*.01,5.2,"LOADING SLIP")
            bake()
        return
    # Both cameras share the indoor fill. The exterior continues its own blend on exit.
    if not connected:
        var inside := Environment.new()
        inside.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
        inside.ambient_light_color = Color(plan.light)
        inside.ambient_light_energy = .41 if plan.builder == "home" else .48
        for camera in [yard.pawn.eyes, yard.pawn.chase]:
            camera.environment = inside
    var lo := Vector3(room.min.x,0,room.min.z)*.01
    var hi := Vector3(room.max.x,0,room.max.z)*.01
    var center := (lo+hi)*.5
    var w := hi.x-lo.x
    var depth := hi.z-lo.z
    var h: float = plan.height
    var tall: bool = room.id=="court.1"
    var roof := h*2 if tall and not connected else h
    # The street slab already supports the clinic. The thin finish sits above paving.
    if connected and plan.builder == "clinic":
        box(center-Vector3.UP*.02, Vector3(w,.05,depth), "stone")
        entrance(links["clinic.entry"], lo.x, hi.x, h, "CANAL   /   02")
    elif connected and not tall:
        var name := "workshop.stairs" if plan.builder == "works" else "court.stairs"
        flight(links[name],lo,hi)
    else:
        box(center-Vector3.UP*.1,Vector3(w,.2,depth),"wood" if plan.builder=="home" else "stone",true)
        if connected: entrance(links["court.entry"], lo.x, hi.x, h, "COURT   /   01 – 02")
    if not (connected and tall):
        box(center+Vector3.UP*(roof+.1),Vector3(w,.2,depth),"stone",true)
    for side in [-1,1]:
        var x: float = center.x+side*w*.5
        var z: float = center.z+side*depth*.5
        box(Vector3(x,roof*.5,center.z),Vector3(.2,roof,depth),plan.wall,true)
        var upper_window: bool = connected and side == 1 and room.id == "court.2"
        if upper_window: kitchen_front(lo.x, hi.x, z, h)
        var open_face: bool = upper_window or (connected and side == 1 and (tall or plan.builder == "clinic"))
        if not open_face:
            box(Vector3(center.x,roof*.5,z),Vector3(w,roof,.2),plan.wall,true)
        for y in [.08,.66,1.26,h-.12]:
            var thickness := 1.15 if y==.66 else .11
            var skin: String = plan.dado if y==.66 else "steel"
            box(Vector3(x-side*.11,y,center.z),Vector3(.06,thickness,depth),skin)
            if not open_face:
                box(Vector3(center.x,y,z-side*.11),Vector3(w,thickness,.06),skin)
        if not (connected and side==-1 and room.id in ["court.2","workshop.office"]):
            window(Vector3(center.x+side*(w*.5-1.42),1.96,lo.z+.2),1,true)
        pipe(Vector3(x-side*.27,.1,lo.z+.33),Vector3(x-side*.27,h,lo.z+.33))
        lamp(center+Vector3(0,h-.23,side*depth*.24))
    const Ambience = preload("../local_ambience.gd")
    Ambience.place(self, center + Vector3.UP * 2, preload("../assets/district/air.wav"), -31, 5, 14)
    match plan.builder:
        "works":
            Ambience.place(self, Vector3(4.75, 1, 17.4), preload("../assets/district/rollers.wav"), -17, 3.2, 14)
        "clinic":
            model("fan", Vector3(3.55, 2.64, 23.17)).scale = Vector3.ONE * .63
            Ambience.place(self, Vector3(3.55, 2.64, 23.17), preload("../assets/district/fan.wav"), -21, 3, 11)
        "home":
            Ambience.place(self, Vector3(-19.9, 1.4, 44), preload("../assets/district/kitchen.wav"), -12, 4, 14)
    call(plan.builder,state,room)
    bake()

# The jamb, the lintel and the leaf use the same local aperture. Leave a
# glazed observation bay beside the clinic door, with a solid pane for bodies.
func entrance(link: Dictionary, left: float, right: float, height: float, caption: String) -> void:
    var at := to_local(link.at)
    var half: float = link.half
    var bottom := 2.45
    var ends := [[left, at.x-half], [at.x+half,right]]
    for pair in ends:
        var x: float = (pair[0]+pair[1])*.5
        var w: float = pair[1]-pair[0]
        if plan.builder == "clinic" and x < at.x:
            var win := Vector3(-2.51,1.66,at.z)
            box(Vector3(x,.48,at.z),Vector3(w,.96,.32),plan.dado,true)
            box(Vector3(x,2.38,at.z),Vector3(w,.14,.32),plan.dado,true)
            for span in [[pair[0],win.x-1.09],[win.x+1.09,pair[1]]]:
                box(Vector3((span[0]+span[1])*.5,1.64,at.z),Vector3(span[1]-span[0],1.36,.32),plan.wall,true)
            for dx in [-1.09,0,1.09]:
                box(win+Vector3.RIGHT*dx,Vector3(.06,1.42,.19),"steel")
            for y in [.98,2.3]:
                box(Vector3(win.x,y,at.z),Vector3(2.34,.08,.51),"steel")
            glaze(win,Vector3(2.18,1.32,.04))
        else:
            box(Vector3(x,bottom*.5,at.z),Vector3(w,bottom,.32),plan.wall,true)
            box(Vector3(x,.51,at.z+.17),Vector3(w,1.02,.04),plan.dado)
    box(Vector3((left+right)*.5,(height+bottom)*.5,at.z),Vector3(right-left,height-bottom,.32),plan.wall,true)
    for side in [-1,1]:
        box(at+Vector3(side*(half+.07),1.22,0), Vector3(.14,2.44,.43),"steel")
        box(at+Vector3(side*(half+.07),1.48,.22), Vector3(.076,.5,.04),"paint")
    signboard(at+Vector3(0,2.82,.22),caption,2.66)
    signboard(at+Vector3(0,2.82,-.22),"EXIT   ↓",1.58,-1)
    sliding_door(at,half*2,1 if at.x-left < right-at.x else -1)

# The same pane stops feet, the chase arm and ordinary physics queries. Keep
# the glass out of the opaque wall occluders and the shared facade material.
func glaze(at: Vector3, size: Vector3) -> void:
    var pane := box(at,size,"glass")
    var glass: StandardMaterial3D = pane.material_override.duplicate()
    glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    glass.albedo_color = Color(.43,.64,.65,.16)
    pane.material_override = glass
    glazing = StaticBody3D.new()
    glazing.position = at
    add_child(glazing)
    yard._collision_box(glazing,Vector3.ZERO,size)

func kitchen_front(left: float, right: float, z: float, h: float) -> void:
    # One opening serves both faces. Split the wainscot as well as the wall.
    const X := -21.9
    const HALF := 1.28
    const SILL := .44
    const HEAD := 2.58
    const MID := (HEAD+SILL)*.5
    for span in [[left,X-HALF],[X+HALF,right]]:
        var x: float = (span[0]+span[1])*.5
        var width: float = span[1]-span[0]
        box(Vector3(x,h*.5,z),Vector3(width,h,.2),plan.wall,true)
        box(Vector3(x,.66,z-.11),Vector3(width,1.15,.06),plan.dado)
        box(Vector3(x,1.26,z-.11),Vector3(width,.11,.06),"steel")
    for y in [.08,h-.12]:
        box(Vector3((left+right)*.5,y,z-.11),Vector3(right-left,.11,.06),"steel")
    box(Vector3(X,SILL*.5,z),Vector3(HALF*2,SILL,.2),plan.wall,true)
    box(Vector3(X,SILL*.5,z-.11),Vector3(HALF*2,SILL,.06),plan.dado)
    box(Vector3(X,(HEAD+h)*.5,z),Vector3(HALF*2,h-HEAD,.2),plan.wall,true)
    glaze(Vector3(X,MID,z),Vector3(HALF*2,HEAD-SILL,.04))
    for side in [-1,1]:
        var jamb := Vector3(X+side*HALF,MID,z)
        box(jamb,Vector3(.1,HEAD-SILL,.27),"steel")
        var shutter := jamb+Vector3(side*.24,0,.16)
        box(shutter,Vector3(.36,HEAD-SILL,.12),"teal")
        for slat in 10:
            box(shutter+Vector3(0,.9-.2*slat,.08),Vector3(.31,.06,.05),"steel")
        for fold in 3:
            box(jamb+Vector3((.02+fold*.09)*side,0,-.2-.04*(fold%2)),Vector3(.11,2.18,.075),"linen")
    pipe(Vector3(X-1.6,HEAD,z-.22),Vector3(X+1.6,HEAD,z-.22),.03,"steel")
    box(Vector3(X,HEAD,z),Vector3(2.84,.13,.33),"lime")
    box(Vector3(X,SILL,z+.01),Vector3(2.84,.11,.22),"stone",true)
    box(Vector3(X,2.09,z),Vector3(HALF*2,.056,.11),"steel")
    box(Vector3(X-.39,MID,z),Vector3(.055,HEAD-SILL,.11),"steel")

func lamp(at: Vector3) -> void:
    box(at,Vector3(1.48,.14,.4),"steel")
    box(at-Vector3.UP*.084,Vector3(1.34,.04,.32),"tube" if plan.builder=="clinic" else "light")
    var l := OmniLight3D.new()
    l.position = at-Vector3.UP*.27
    l.omni_range = 6.4
    l.light_color = Color(plan.light)
    l.light_energy = 1.13
    if connected:
        # Keep the whole approach lit and fade shadows beyond the room.
        l.distance_fade_enabled = true
        l.distance_fade_begin = 14
        l.distance_fade_shadow = 9
        l.distance_fade_length = 6
    l.shadow_enabled = at.z < 14 or (at.z>20 and at.z<24) or at.z>42
    add_child(l)

func furniture(key: String, at: Vector3, size: Vector3, id: String) -> void:
    sites[id]=at
    model(key,at)
    yard._collision_box(self,at+Vector3.UP*size.y*.5,size)

func shelf(at: Vector3) -> void:
    yard._collision_box(self,at+Vector3.UP,Vector3(1.7,2,.48))
    for x in [-.82,.82]:
        box(at+Vector3(x,1,0),Vector3(.07,2,.44),"steel")
    for row in 4:
        box(at+Vector3.UP*(.24+row*.48),Vector3(1.72,.05,.5),"wood")
        for i in range(2+row%2):
            var a := at+Vector3(-.5+.49*i,.43+.48*row,0)
            box(a,Vector3(.44,.32,.4),["linen","sage","rust"][(i+row)%3])
            box(a+Vector3(0,0,.203),Vector3(.24,.09,.01),"cream")

func chair(at: Vector3) -> void:
    box(at+Vector3.UP*.45,Vector3(.55,.09,.55),plan.dado)
    box(at+Vector3(0,.76,-.25),Vector3(.55,.61,.07),plan.dado)
    for x in [-.22,.22]:
        for z in [-.22,.22]:
            pipe(at+Vector3(x,0,z),at+Vector3(x,.46,z),.029,"steel")
    yard._collision_box(self,at+Vector3.UP*.4,Vector3(.55,.8,.55))

func partition(x: float, z: float, left: float, right: float) -> void:
    box(Vector3((left+x-.8)/2,1.6,z),Vector3(x-.8-left,3.2,.15),"lime",true)
    box(Vector3((right+x+.8)/2,1.6,z),Vector3(right-x-.8,3.2,.15),"lime",true)
    box(Vector3(x,2.77,z),Vector3(1.6,.86,.15),"wood",true)
    sliding_door(Vector3(x,0,z+.14))

func works(state: Dictionary, _room: Dictionary) -> void:
    if connected:
        signboard(Vector3(4.32,2.52,10.94),"↓   STREET",1.86,-1)
        for x in [3.54,5.1]:
            pipe(Vector3(x,2.74,10.94),Vector3(x,4.08,10.94),.025,"steel")
    else:
        box(Vector3(6.6,.01,14.1),Vector3(1.65,.02,1.9),"steel")
        for x in [5.8,7.4]:
            for i in 7:
                box(Vector3(x,.026,13.3+i*.25),Vector3(.16,.015,.14),"ochre").rotation.y=.38
        signboard(Vector3(6.6,3.21,14.8),"↓   STREET",1.94,-1)
        for x in [5.86,7.34]:
            pipe(Vector3(x,3.39,14.8),Vector3(x,4.08,14.8),.025,"steel")
    sites["shift.staff"]=Vector3(6.6,0,10.3)
    furniture("bench",Vector3(6.6,0,11.3),Vector3(1.9,.95,.8),"shift.desk")
    var display := model("monitor",Vector3(6,.94,11.3),.32)
    if connected: display.scale=Vector3.ONE*.69
    signboard(Vector3(6.6,2.34,9.04),"SHIFT   /   04",2.4)
    for i in 3:
        var z: float = 10.1+i*2.4
        box(Vector3(6.6,3.91,z),Vector3(7,.25,.25),"steel")
        for x in [3.4,9.8]:
            if connected and x<4 and i>0: continue
            box(Vector3(x,1.92,z),Vector3(.23,3.84,.23),"steel")
    for x in [3.8,4.2,9.3]:
        pipe(Vector3(x,3.54,8.94),Vector3(x,3.54,15.65),.11)
    model("fan",Vector3(6.6,3.29,9))
    shelf(Vector3(4.54,0,9.35))
    for i in 3:
        var at := Vector3(3.94+i,0,19.65) if connected else Vector3(3.92,0,11.5+i)
        furniture("crate",at,Vector3(.9,.86,.9),"stock."+str(i))
    if state.campaign.version==3: return
    furniture("bench",Vector3(8.9,0,18.8),Vector3(1.8,.93,.76),"shift.pack")
    signboard(Vector3(8.56,2,20.04),"PACKING",2,-1)
    if state.campaign.version >= 5:
        chair(Vector3(8.7,0,15.25))
        # Labels and packing stock on the far side of the shared bench.
        box(Vector3(9.48,1.095,18.96),Vector3(.51,.19,.32),"wood")
        box(Vector3(9.48,1.095,18.96),Vector3(.078,.194,.324),"linen")
        box(Vector3(9.38,1.012,18.6),Vector3(.34,.024,.2),"cream").rotation.y = .2
        box(Vector3(8.32,1.013,19.04),Vector3(.49,.026,.26),"sage")
        box(Vector3(8.3,2.95,18.3),Vector3(1.48,.08,.23),"steel")
        box(Vector3(8.3,2.89,18.3),Vector3(1.38,.05,.16),"light")
        pipe(Vector3(8.3,3,18.3),Vector3(8.3,4,18.3),.028,"steel")
        var task_light := OmniLight3D.new()
        task_light.position = Vector3(8.3,2.65,18.3)
        task_light.omni_range = 3.8
        task_light.light_color = Color("ffe6bf")
        task_light.light_energy = 1.25
        add_child(task_light)
    # Worn edge, folded packing ticket, hand roller and a row of strap reels.
    box(Vector3(8.9,.94,18.42),Vector3(1.78,.09,.04),"paint")
    for i in 4:
        box(Vector3(8.2+i*.42,.95,18.39),Vector3(.12,.06,.025),"steel").rotation.z=.38
    box(Vector3(8.85,1.02,18.75),Vector3(.28,.019,.38),"linen").rotation.y=-.23
    pipe(Vector3(8.4,1.06,18.68),Vector3(8.64,1.06,18.68),.044,"rust")
    pipe(Vector3(8.64,1.06,18.68),Vector3(8.64,1.06,18.86),.02,"steel")
    box(Vector3(8.6,1.29,19.94),Vector3(2,.07,.29),"wood")
    for x in [8,8.35,8.7,9.05]:
        pipe(Vector3(x,1.46,20),Vector3(x,1.46,19.82),.14,"linen")
        pipe(Vector3(x,1.46,19.82),Vector3(x,1.46,19.81),.064,"steel")
    strip(Vector3(6.6,2.95,11.1),1.5)
    # Roller feed and press frame
    box(Vector3(4.75,.48,17.4),Vector3(2,.96,2.8),"teal",true)
    for i in 12:
        pipe(Vector3(3.76,1,16.2+i*.215),Vector3(5.74,1,16.2+i*.215),.095,"steel")
    for x in [3.91,5.56]:
        pipe(Vector3(x,1,17.6),Vector3(x,3,17.6),.14)
    box(Vector3(4.75,2.85,17.6),Vector3(2.2,.54,1),"teal")
    pipe(Vector3(4.75,2,17.6),Vector3(4.75,2.7,17.6),.27,"steel")
    box(Vector3(4.75,2,17.6),Vector3(1.3,.19,.84),"rust")

func clinic(_state: Dictionary, _room: Dictionary) -> void:
    if not connected: portal(Vector3(0,0,28.76),-1,"EXIT")
    for x in [-2.64,-1.47]:
        box(Vector3(x,1.74,23.18),Vector3(.99,1.35,.06),"teal")
        box(Vector3(x,1.74,23.22),Vector3(.88,1.24,.04),"linen")
        for i in 6:
            box(Vector3(x,2.13-i*.17,23.25),Vector3(.65-i*.054,.063,.02),"red" if i==0 else "blue")
    sites["intake.staff"]=Vector3(0,0,23.8)
    furniture("bench",Vector3(0,0,24.7),Vector3(1.95,.93,.8),"intake")
    if connected:
        model("monitor",Vector3(.67,.94,24.71),-.41).scale=Vector3.ONE*.62
    else:
        model("monitor",Vector3(.57,.94,24.7),-.3)
    box(Vector3(0,.44,25.12),Vector3(1.89,.88,.09),"teal")
    strip(Vector3(0,2.96,24.4),1.9,false)
    signboard(Vector3(0,2.33,23.3),"INTAKE",1.77)
    for size in [Vector3(.5,.15,.025), Vector3(.15,.5,.025)]:
        box(Vector3(0,.52,25.19),size,"linen")
    for side in [-1,1]:
        box(Vector3(side*.73,.012,26.61),Vector3(.065,.017,2.12),"teal")
    box(Vector3(0,.013,25.94),Vector3(1.53,.018,.07),"teal")
    for i in 3:
        var tray := Vector3(-.6,.99+.083*i,24.64)
        box(tray,Vector3(.46,.064,.31),"blue")
        box(tray+Vector3.UP*.04,Vector3(.39,.026,.29),"linen")
    for x in [-.29,-.15]:
        pipe(Vector3(x,.99,24.8),Vector3(x,1.19,24.8),.05,"cream")
        pipe(Vector3(x,1.19,24.8),Vector3(x,1.23,24.8),.04,"red")
    signboard(Vector3(-2.87,2.31,20.36),"SUPPLIES",1.8)
    partition(2.4,23.05,-4.5,4.5)
    for i in 4:
        var at := Vector3(-3.34+i*.82,0,25.31)
        if i>1: at.x+=4.2
        sites["waiting."+str(i)]=at
        chair(at)
    shelf(Vector3(-2.87,0,20.55))
    furniture("bed",Vector3(1,0,21.57),Vector3(1.16,.65,2.1),"treatment")
    box(Vector3(1,.66,21.58),Vector3(1.08,.14,1.91),"cream")
    pipe(Vector3(.17,0,21),Vector3(.17,2,21),.04,"steel")
    box(Vector3(.26,1.79,21),Vector3(.2,.35,.08),"blue")
    for size in [Vector3(.8,.24,.1),Vector3(.24,.8,.1)]:
        box(Vector3(0,1.9,20.21),size,"red")

func home(state: Dictionary,room: Dictionary) -> void:
    var lower: bool = room.id=="court.1"
    locker = plan.locker
    var home_view: Dictionary = state.quarter.homes[plan.address]
    var id := room.id as String
    sites["address."+id] = Vector3(home_view.at.x,0,home_view.at.z)*.01
    var cabinet: Dictionary = state.inventory.containers.filter(func(c): return c.id==locker)[0]
    var at := Vector3(cabinet.at.x,0,cabinet.at.z)*.01
    sites["locker."+str(locker)] = at
    if not connected: yard._collision_box(self,at+Vector3.UP*.41,Vector3(1,.82,.64))
    if connected:
        if not lower:
            # Leave the head of the stairs clear of the chase camera.
            lamp(Vector3(-27.01,2.97,39.32))
            signboard(Vector3(-28.2,1.63,37.22),"02   LANDING",2)
            strip(Vector3(-28.2,2.97,37.29),.83)
    elif lower:
        portal(Vector3(-28.2,0,45.79),-1,"COURT")
        stairs(Vector3(-28.2,0,43.6))
        box(Vector3(-22.8,3.3,41.5),Vector3(7.6,.2,9),"stone",true)
        lamp(Vector3(-28.2,6,38.5))
        signboard(Vector3(-28.2,4.83,37.22),"02   LANDING",2)
        strip(Vector3(-28.2,5.4,37.6),.83)
    else:
        portal(Vector3(-28.2,0,37.22),1,"STAIRS")
    signboard(Vector3(-25.73,2.27,41.13),"01   COURT" if lower else "02   COURT",1.32)
    for offset in [0,.28,.66]:
        box(Vector3(-24.4+offset,1.6,41.09),Vector3(.38,.47+offset,.016),"patch")
    for z in [38.54,45.22]:
        if connected and not lower and z<40: continue
        box(Vector3(-26.6,1.6,z),Vector3(.16,3.2,3.08 if z<40 else 1.56),plan.dado,true)
    partition(-23.56,41,-26.6,-19)
    furniture("bed",Vector3(-20.32,0,38.78),Vector3(1.23,.7,2.1),"sleep."+id)
    box(Vector3(-20.32,.62,39.14),Vector3(1.13,.14,1.04),"rust" if lower else "teal")
    shelf(Vector3(-24.68 if connected and not lower else -25.26,0,37.53))
    var table := Vector3(-21.86 if lower else -22.83,0,44.21)
    box(table+Vector3.UP*.79,Vector3(1.66,.1,.87),"wood")
    yard._collision_box(self,table+Vector3.UP*.42,Vector3(1.66,.84,.87))
    for x in [-.72,.72]:
        for z in [-.34,.34]:
            box(table+Vector3(x,.39,z),Vector3(.09,.78,.09),"wood")
    chair(table+Vector3(0,0,-.87))
    sites["meal."+id]=table
    box(table+Vector3(.29,.855,0),Vector3(.44,.027,.29),"linen").rotation.y=.32
    pipe(table+Vector3(-.31,.84,0),table+Vector3(-.31,1.02,0),.083,"teal")
    for i in 12:
        box(Vector3(-23.62+.1*i,.54,37.29),Vector3(.068,.74,.15),"cream")
    box(Vector3(-22,.012,39),Vector3(2.12,.024,2.8),"teal" if lower else "rust")
    if not connected or lower:
        window(Vector3(-21.9,1.83,45.78),-1,true,true)
        for dx in [-.82,.82]:
            box(Vector3(-21.9+dx,1.72,45.55),Vector3(.34,2.1,.08),"linen")
    # Pendant over the supper table, a shared runner, two places and a mended rug.
    pipe(table+Vector3.UP*2.08,table+Vector3.UP*3.2,.018,"steel")
    pipe(table+Vector3.UP*2,table+Vector3.UP*2.23,.25,"rust")
    strip(table+Vector3.UP*1.98,.25,true,3.8)
    box(Vector3(-24.13,1.91,45.84),Vector3(1.47,.12,.08),"wood")
    for i in 3:
        var hook := Vector3(-24.64+i*.49,1.92,45.74)
        pipe(hook,hook+Vector3.UP*.09,.046,"steel")
        if i==1: continue
        box(hook-Vector3.UP*.47,Vector3(.39,.92,.1),"rust" if i==0 else "blue")
        box(hook-Vector3.UP*.12,Vector3(.26,.26,.18),"linen")
    box(table+Vector3.UP*.844,Vector3(1.57,.013,.35),"rust" if lower else "blue")
    for x in [-.52,.47]:
        pipe(table+Vector3(x,.86,-.1),table+Vector3(x,.9,-.1),.16,"cream")
    var rug := table+Vector3(-1.85,.012,-.3)
    box(rug,Vector3(1.17,.017,2.62),"blue" if lower else "rust")
    for z in [-1.22,-1.05,.97,1.05]:
        box(rug+Vector3(0,.01,z),Vector3(1.17,.006,.056),"linen")
    # Framed print, cupboards, crockery and drying linen.
    var wall := Vector3(-19.23,1.76,39)
    box(wall,Vector3(.1,1.12,1.62),"wood")
    box(wall+Vector3.LEFT*.06,Vector3(.03,.93,1.44),"linen")
    for j in 4:
        box(wall+Vector3(-.09,-.16+.1*j,.24*j-.42),Vector3(.035,.46,.17),"rust" if j%2 else "blue")
    for i in 3:
        var a := Vector3(-19.52,0,43.23+i*.77)
        box(a+Vector3.UP*.46,Vector3(.68,.92,.75),"wood",true)
        box(a+Vector3.UP*.96,Vector3(.75,.08,.77),"stone")
        for y in [.49,1.91]:
            box(a+Vector3(-.29,y,0),Vector3(.17,.8,.69),"teal" if lower else "sage")
            box(a+Vector3(-.4,y,.21),Vector3(.06,.18,.04),"linen")
        pipe(a+Vector3.UP,a+Vector3.UP*(1.15+.09*i),.12,"linen")
    box(Vector3(-20.32,.71,38.09),Vector3(.82,.15,.39),"linen")
    for i in 7:
        box(Vector3(-21.13+i*.11,.52,37.31),Vector3(.085,.72,.24),"steel")

# Build from the upper room, down through the floor. All support surfaces
# meet at the two walk heights. The opening is also visible from below.
func flight(link: Dictionary, lo: Vector3, hi: Vector3) -> void:
    var top := to_local(link.at)
    var half: float = link.half
    var run: float = link.run
    var rise: float = link.at.y
    var foot := top+Vector3(0,-rise,run)
    var finish := "wood" if plan.builder == "home" else "steel"
    var left := top.x-half
    var right := top.x+half
    for rect in [
        Rect2(lo.x,lo.z,hi.x-lo.x,top.z-lo.z),
        Rect2(lo.x,foot.z,hi.x-lo.x,hi.z-foot.z),
        Rect2(lo.x,top.z,left-lo.x,run),
        Rect2(right,top.z,hi.x-right,run)
    ]:
        var mid: Vector2 = rect.get_center()
        box(Vector3(mid.x,-.1,mid.y),Vector3(rect.size.x,.2,rect.size.y),finish,true)
    # Exact ramp, top face on the line through both landings.
    var support := StaticBody3D.new()
    support.set_meta("walk_slope", true)
    add_child(support)
    support.rotation.x = atan2(rise,run)
    support.position = (foot+top)*.5-support.basis.y*.075
    yard._collision_box(support,Vector3.ZERO,Vector3(half*2,.15,foot.distance_to(top)))
    var count := roundi(rise/.2)
    var step := Vector3(half*2,rise/count,run/count)
    # The capsule rides the incline. The ankle solver can still place each
    # boot on the flat tread immediately above its support ray.
    support.set_meta("tread_rise",step.y)
    for i in count:
        var edge := foot.lerp(top,float(i)/count)
        box(edge+Vector3(0,step.y*.5,-step.z*.5),step,"stone")
        box(edge+Vector3(0,step.y,-.04),Vector3(half*2,.015,.08),"rust")
    # Enclose the stringers up to the floor, then fence the void above.
    for side in [-1,1]:
        var x: float = half*side
        var post := Vector3(x,0,0)
        box((foot+top)*.5+post,Vector3(.12,rise,run),plan.dado,true)
        var grip := post*.88+Vector3.UP*.98
        pipe(foot+grip,top+grip,.046,"steel")
        for j in 9:
            var base_at := foot.lerp(top,float(j)/8.0)+post*.88
            pipe(base_at,base_at+Vector3.UP*.98,.026,"steel")
        guard(top+post,top+post+Vector3.BACK*run)
    guard(Vector3(left,0,foot.z),Vector3(right,0,foot.z))
    box(top-Vector3(0,rise*.5,.09),Vector3(half*2,rise-.02,.18),plan.dado,true)
    if plan.builder=="works":
        signboard(Vector3(top.x,-.38,foot.z+.12),"04   /   VELIN WORKS   ↑",2.78)
        strip(Vector3(top.x,-.71,foot.z+.12),1.68,true,4)
        # Keep the sign and tube above an adult approaching the first tread.
        for x in [3.4,9.79]:
            for z in [9.18,19.86]:
                box(Vector3(x,-1.7,z),Vector3(.3,3,.3),"steel",true)

func guard(a: Vector3,b: Vector3) -> void:
    var span := (b-a).abs()
    var posts := ceili(span.length()/.45)
    for i in posts+1:
        var at := a.lerp(b,float(i)/posts)
        pipe(at,at+Vector3.UP*1.03,.026,"steel")
    for h in [.49,1.03]:
        pipe(a+Vector3.UP*h,b+Vector3.UP*h,.045,"steel")
    yard._collision_box(self,(a+b)*.5+Vector3.UP*.53,span+Vector3(.09,1.06,.09))

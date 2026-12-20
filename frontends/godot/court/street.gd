extends "kit.gd"

func build(host: Node3D) -> void:
    start(host)
    # Ground mass follows existing mission collision, recesses stay passable.
    for side in [-1,1]:
        var x: float = 13.0*side
        var finish := "ochre" if side < 0 else "lime"
        box(Vector3(x,4.78,24),Vector3(6.08,9.56,7.69),finish)
        facade(Vector3(x,0,20.1),2,3,-1,finish)
        facade(Vector3(x,0,27.9),2,3,1,finish)
        for z in [21.6,24,26.4]:
            box(Vector3(side*9.9,4.7,z),Vector3(.28,9.4,.29),"stone")
            for y in [1.9,4.92,8.05]:
                box(Vector3(side*9.72,y,z),Vector3(.12,1.63,1.5),"steel")
                for dz in [-.34,.34]:
                    box(Vector3(side*9.64,y,z+dz),Vector3(.054,1.41,.57),"light" if y>8 and z<22 else "glass")
                box(Vector3(side*9.57,y-.84,z),Vector3(.43,.11,1.72),"stone")
        for y in [1.3,3.2,6.4,9.6]:
            box(Vector3(side*9.9,y,24),Vector3(.25,.2,7.9),"stone")
        box(Vector3(side*17.2,2,21),Vector3(.47,4,26),"brick")
        for z in [11,17,29,33]:
            box(Vector3(side*16.85,2,z),Vector3(.35,4.25,.4),"stone")
        facade(Vector3(side*6.45,0,8.52),3,3,1,"brick" if side>0 else "stone",true,2.66)
    for x in [-6.45,6.45]:
        yard._collision_box(self,Vector3(x,5.4,8.24),Vector3(7.98,7.2,.56))
    if not yard.connected:
        yard._collision_box(self,Vector3(4.2,2.91,9.2),Vector3(3.1,.12,1.36))
    yard._collision_box(self,Vector3(-2.75,3.08 if yard.connected else 2.91,25.38),Vector3(3.1,.12,1.36))
    if yard.connected:
        signboard(Vector3(5.5,2.28,8.68),"04   /   STAIRS  ↑",2.32)
        for z in [11.2,14.2,17.2,20.18]:
            box(Vector3(3.08,4.93,z),Vector3(.26,3.67,.24),"steel")
        for z in [12.69,15.69,18.69]:
            box(Vector3(3.01,5.55,z),Vector3(.12,1.57,2.45),"glass")
            for dx in [-.82,0,.82]:
                box(Vector3(2.94,5.55,z+dx),Vector3(.09,1.6,.074),"steel")
        for x in [4.71,7.88]:
            window(Vector3(x,5.41,20.48),1,true)
        signboard(Vector3(6.6,4.11,20.53),"VELIN WORKS   /   04",4.2)
        box(Vector3(6.6,3.12,20.31),Vector3(7.23,.33,.32),"teal")
        strip(Vector3(6.64,2.91,18.8),2.16)
    else:
        portal(Vector3(4.2,0,8.64),1,"04   /   VELIN WORKS")
    for x in [7.6,8.9]:
        model("fan",Vector3(x,2.1,8.6)).scale=Vector3.ONE*.74
    for x in [3.3,9.5]:
        pipe(Vector3(x,8.7,7),Vector3(x,13.8,7),.48)
        for y in [10,12,13.7]:
            pipe(Vector3(x,y,7),Vector3(x,y+.14,7),.55,"steel")
    # Clinic and municipal frontage
    if yard.connected:
        facade(Vector3(0,3.35,26.04),3,1,-1,"cream")
        box(Vector3(-2.75,3.08,25.38),Vector3(3.1,.12,1.36),"teal")
        strip(Vector3(-2.75,2.99,25.1),1.85,false)
    else:
        facade(Vector3(0,0,26.04),3,2,-1,"cream",true)
        portal(Vector3(-2.75,0,25.94),-1,"CANAL   /   02")
    box(Vector3(0,4.96,24.77),Vector3(2.15,2.1,.22),"steel")
    box(Vector3(0,4.96,24.63),Vector3(2,1.95,.1),"cream")
    for size in [Vector3(1.67,.51,.15),Vector3(.51,1.67,.15)]:
        box(Vector3(0,4.96,24.52),size,"red")
    signboard(Vector3(0,3.54,24.49),"CANAL CLINIC",4.45,-1,.71)
    if yard.connected:
        strip(Vector3(0,2.43,25.59),2.25,false)
        box(Vector3(-.2,1.97,25.75),Vector3(2.84,.42,.13),"enamel")
        box(Vector3(-.2,1.65,25.69),Vector3(1.16,.41,.31),"steel")
        for x in [-.91,.91]:
            box(Vector3(x,2.43,25.76),Vector3(.09,.1,.33),"steel")
    else:
        strip(Vector3(0,2.43,24.14),2.25,false)
        box(Vector3(0,1.97,25.34),Vector3(4.12,.42,.13),"enamel")
    for x in [-1,1]:
        pipe(Vector3(x*.92,3.65,24.8),Vector3(x*.92,3.65,26),.05,"steel")
        pipe(Vector3(x*.92,5.69,24.8),Vector3(x*.92,5.69,26),.05,"steel")
        signboard(Vector3(x*3.35,3.44,25.58),"PLAZA  →" if x<0 else "←  PLAZA",2.05,-1)
        if yard.connected:
            for dx in [-.7,.7]:
                box(Vector3(x*3.35+dx,3.44,25.8),Vector3(.085,.12,.42),"steel")
    if yard.connected:
        model("fan",Vector3(3.96,2.75,25.78),PI).scale = Vector3.ONE*.65
    else:
        for i in 3:
            box(Vector3(-.84+i*.29,.49,24.41),Vector3(.21,.62,.03),"green")
        signboard(Vector3(0,.52,24.36),"INTAKE",1.56,-1)
        box(Vector3(0,1.4,26.01),Vector3(9.2,2.8,.12),"teal")
        model("fan",Vector3(3.21,2.02,25.9),PI)
    facade(Vector3(0,0,49.94),4,3,-1,"stone",true)
    for x in [-5.6,-3.3,3.3,5.6]:
        box(Vector3(x,2.1,49.72),Vector3(.49,4.2,.6),"lime")
    facade(Vector3(26,0,57),5,3,-1,"brick",true)
    # Continuous row above the open ground-floor addresses.
    for i in 3:
        var x: float = -22.1-5.1*i
        if i < 2 and yard.connected:
            facade(Vector3(x,6.52,44.54),2,1,1,["ochre","lime"][i],false,2.55)
            if i==0:
                # The upper kitchen owns the complete opening and exterior trim.
                window(Vector3(-21.9,1.71,44.81),1,true,true)
                for y in [1.71,4.91]:
                    box(Vector3(-24.6,y+.69,44.79),Vector3(1.86,.42,.13),"teal")
            if i==1:
                window(Vector3(-28.2,4.88,44.81),1,false)
                box(Vector3(-28.2,3.19,44.92),Vector3(3.24,.15,.86),"teal")
            continue
        facade(Vector3(x,3.29,44.54),2,2,1,["ochre","lime","brick"][i],false,2.55)
        for dx in [-1.52,1.52]:
            box(Vector3(x+dx,1.48,44.65),Vector3(1.31,2.96,.07),"lime")
            window(Vector3(x+dx,1.61,44.7),1,i==0,false)
        box(Vector3(x,3.14,44.7),Vector3(5.1,.24,.63),"teal")
    if not yard.connected: signboard(Vector3(-27.2,3.14,45.09),"COURT   /   1 – 2",2.5)
    var a := Vector3(-32.8,7,45.9)
    var b := Vector3(-20,6.6,46)
    cable(a,b)
    for j in 6:
        var t := .21+.066*j
        box(a.lerp(b,t)-Vector3.UP*(.33+.89*sin(t*PI)),Vector3(.62,.75,.035),["linen","sage","rust","blue"][j%4]).rotation.z = .08
    box(Vector3(-26.2,.027,47.57),Vector3(17.2,.014,5.48),"stone")
    for j in 8:
        box(Vector3(-18.5-j*2.15,.044,46.3),Vector3(2.12,.025,1.92),"road")
    facade(Vector3(-26.55,3.55,55.55),5,2,-1,"brick")
    if yard.connected:
        # The kitchen now looks down over this canopy. Seat the upper
        # brickwork on its coping and attach the board to its leading edge.
        box(Vector3(-26.55,3.46,55.54),Vector3(15.06,.22,.52),"stone")
        box(Vector3(-26.6,3.29,49.8),Vector3(14.55,.29,.15),"teal")
        signboard(Vector3(-26.6,2.93,49.79),"WORKERS’ ASSEMBLY",3.9,-1)
        for x in [-33.7,-19.5]:
            pipe(Vector3(x,2.24,50.1),Vector3(x,3.26,51.25),.074,"steel")
    for x in [-12,12]:
        facade(Vector3(x,0,57.4),3,3,-1,"ochre")
    for x in [-14,14]:
        facade(Vector3(x,0,8.15),2,2,1,"stone")
    for x in [-1,1]:
        pipe(Vector3(x*16.72,3.4,8),Vector3(x*16.72,3.4,33),.16)
    for z in [0,1]:
        var at := Vector3(6.6,0,11.67) if z==0 else Vector3(8.9,0,19.1)
        box(at+Vector3.UP*2.71,Vector3(2.58,.14,1.73),"teal")
        for x in [-1.12,1.12]:
            pipe(at+Vector3(x,0,.32),at+Vector3(x,2.7,.32),.065,"steel")
    for x in [-13,13]:
        box(Vector3(x,1.25,13),Vector3(3.21,.13,.92),"wood")
        for i in 7:
            box(Vector3(x-1.42+i*.47,.65,12.55),Vector3(.43,1.16,.11),"teal")
    for z in [12,31,42]:
        cable(Vector3(-16.9,6,z),Vector3(16.9,6,z+3))
        for x in [-16.9,16.9]:
            pipe(Vector3(x,0,z if x<0 else z+3),Vector3(x,6.15,z if x<0 else z+3),.085,"steel")
    # Stone coping and shopfronts along both passages to the hall.
    for side in [-1,1]:
        var x: float = side*4.62
        if yard.connected:
            box(Vector3(x,1.76,30.5),Vector3(.09,3.5,8.98),"teal")
        else:
            box(Vector3(x,2.05,29.1),Vector3(.09,4.08,5.97),"teal")
        for z in [27.2,29.1,31.0]:
            box(Vector3(x,2,z),Vector3(.28,1.94,1.42),"steel")
            box(Vector3(x+.17*side,2,z),Vector3(.12,1.72,1.18),"glass")
            box(Vector3(x+.24*side,1.1,z),Vector3(.29,.12,1.35),"stone")
        for z in [38.48,55.55]:
            box(Vector3(17.2*side,1.68,z),Vector3(.48,3.36,8.96 if z<40 else 4.12),"brick")
            box(Vector3(17.2*side,3.42,z),Vector3(.62,.18,9 if z<40 else 4.2),"stone")
        for z in [44,50]:
            box(Vector3(17.2*side,2,z),Vector3(.6,4,.58),"stone",yard.connected)
        box(Vector3(17.2*side,4,47),Vector3(.62,.56,6.64),"teal")
        for z in [37.5,41.25,45]:
            box(Vector3(11.5*side,.026,z),Vector3(9.47,.046,3.68),"stone")
    box(Vector3(0,.013,46),Vector3(34,.022,23.4),"road")
    box(Vector3(29.5,.018,49),Vector3(24.6,.02,15.2),"stone")
    for z in [36,43,48]:
        for i in 11:
            box(Vector3(i*1.12-5.6,.031,z),Vector3(.57,.011,.92),"stone")
    for x in [-11.4,11.4]:
        for i in 6:
            box(Vector3(x-1.42+i*.56,1.42,46),Vector3(.54,.44+(i%3)*.28,.73),"sage")
    var rear := 35.17 if yard.connected else 32.13
    box(Vector3(0,2.1,rear),Vector3(9.25,4.2,.16),"lime")
    for x in [-3.34,-1.1,1.1,3.34]:
        window(Vector3(x,2.16,rear+.11),1,x<0)
    const Ambience = preload("../local_ambience.gd")
    Ambience.place(self, Vector3(7.6, 2.1, 8.6), preload("../assets/district/rollers.wav"), -25, 3, 11)
    Ambience.place(self, Vector3(3.21, 2.02, 25.9), preload("../assets/district/fan.wav"), -24, 4, 13)
    Ambience.place(self, Vector3(-27.2, 3, 45), preload("../assets/district/kitchen.wav"), -19, 3.2, 11)
    Ambience.place(self, Vector3(0, 5, 43), preload("../assets/district/air.wav"), -24, 12, 29)
    paving()
    service_route()
    quay_front()
    # The centre bay holds the public terminal, away from the party desks.
    signboard(Vector3(0,3.84,48.02),"VELIN   /   CIVIC HALL",6.18,-1,.77)
    for x in [-2.57,2.57]:
        box(Vector3(x,2.15,49.05),Vector3(.84,3.63,.18),"green")
        box(Vector3(x,2.65,48.94),Vector3(.6,.59,.08),"paint").rotation.z=PI*.25
        for i in 3:
            box(Vector3(x,1.9+i*.12,48.94),Vector3(.57,.042,.04),"linen")
    strip(Vector3(0,3.14,48.76),1.96,false)
    for x in [-22.1,-27.2,-32.3]:
        strip(Vector3(-28.2 if yard.connected and x==-27.2 else x,3.05,44.94),.77,true,4.1)
        for i in 3:
            box(Vector3(x+.97+i*.17,.65,44.91),Vector3(.18,.5+i*.18,.024),"patch")
    box(Vector3(-27.2,4.76,44.92),Vector3(1.86,.13,.54),"wood")
    for x in [-27.8,-27.23,-26.56]:
        pipe(Vector3(x,4.8,44.9),Vector3(x,5.23,44.9),.12,"rust")
        for i in 3:
            box(Vector3(x-.1+i*.11,5.3,44.9),Vector3(.115,.32,.11),"sage").rotation.z=.5-i*.45
    bake()

func paving() -> void:
    if yard.connected:
        box(Vector3(0,.034,17.15),Vector3(34,.012,17.7),"road")
        for side in [-1,1]:
            box(Vector3(side*10.75,.034,30.15),Vector3(12.5,.012,8.3),"road")
    else:
        box(Vector3(0,.034,21.3),Vector3(34,.012,26),"road")
    for side in [-1,1]:
        for i in 13:
            box(Vector3(7.7*side,.043,9.4+2*i),Vector3(4.45,.026,1.97),"stone")
            box(Vector3(5.45*side,.05,9.4+2*i),Vector3(.18,.044,1.98),"lime")
            if i%3==0:
                for j in 8:
                    box(Vector3(5.12*side,.044,9.4+2*i+j*.076),Vector3(.35,.008,.04),"steel")
        for i in 7:
            box(Vector3((i+.5)*side*2.35,.04,13.1),Vector3(2.32,.036,2.22),"stone")
    for z in [15,17,19,21]:
        box(Vector3(0,.045,z),Vector3(.105,.01,1.12),"ochre")

func cable(a: Vector3,b: Vector3) -> void:
    var last := a
    for i in range(1,9):
        var p := a.lerp(b,i/8.0)-Vector3.UP*sin(i*PI/8)*.89
        pipe(last,p,.027,"steel")
        last = p

func facade(origin: Vector3,bays: int,levels: int,side: int,skin: String,shop := false,pitch := 3.0) -> void:
    var depth := .5 if origin.z==8.52 else 4.9
    var w := pitch*bays
    var h := levels*3.2
    var deep := Vector3(0,0,side)
    box(origin+Vector3.UP*h*.5-deep*depth*.5,Vector3(w,h,depth),skin)
    for row in levels:
        var sill := origin+Vector3.UP*row*3.2
        box(sill+Vector3.UP*.15,Vector3(w+.08,.28,.32),"stone")
        if shop and row==0: continue
        for i in bays:
            var at := sill+Vector3((i-(bays-1)*.5)*pitch,1.67,0)
            if origin.z==26.04 and i==1: continue
            window(at,side,(i+row+int(origin.x))%4==0,skin!="brick")
            if row>0 and skin!="brick" and (row+i)%2==0:
                balcony(at-Vector3.UP*1.36,side)
    for x in [-w*.5+.14,w*.5-.14]:
        box(origin+Vector3(x,h*.5,0),Vector3(.27,h,.21),"stone")
    var drain := origin+Vector3(w*.5-.16,0,side*.21)
    pipe(drain,drain+Vector3.UP*h,.075,"steel")
    box(origin+Vector3.UP*h-deep*2.4,Vector3(w+.2,.23,5.5),"steel")
    box(origin+Vector3.UP*(h+.26),Vector3(w,.4,.22),skin)
    if levels>2:
        model("fan",origin+Vector3(-1,h+.78,0)-deep,0 if side>0 else PI)
        box(origin+Vector3(-1,h+.39,0)-deep*1.21,Vector3(2,.78,1.21),"steel")


# Each branch follows the existing pedestrian lanes.
func service_route() -> void:
    for side in [-1,1]:
        for y in [2.4,2.69]:
            pipe(Vector3(2.02*side,y,3.9),Vector3(2.02*side,y,8.48),.094)
            for z in [4.1,6.6,8.4]:
                pipe(Vector3(2.02*side,y,z),Vector3(2.02*side,y,z+.12),.13,"steel")
        # Keep the chase arm clear of the paired lines and their clamps.
        if yard.connected:
            yard._collision_box(self,Vector3(2.02*side,2.545,6.21),Vector3(.26,.55,4.62))
        box(Vector3(2.04*side,2.1,8.38),Vector3(.17,4.2,.26),"steel",yard.connected)
        box(Vector3(1.33*side,.06,8.9),Vector3(.1,.022,6.2),"paint")
        for z in [7,9,11]:
            box(Vector3(.23*side,.066,z),Vector3(.57,.018,.1),"paint").rotation.y=.57*side
    box(Vector3(0,4.1,8.38),Vector3(4.11,.22,.33),"steel")
    signboard(Vector3(0,3.65,8.14),"CLINIC   /   PLAZA   ↑",3.9,-1,.72)
    signboard(Vector3(0,3.65,8.6),"SERVICE YARD",3.9,1,.72)
    strip(Vector3(0,3.24,8.33),1.48)
    for x in [-3.6,2.6]:
        box(Vector3(x,.049,17.4),Vector3(2.55,.014,1.46),"steel").rotation.y=.11
        for i in 3:
            box(Vector3(x+.54*i,.06,17.6),Vector3(.4,.014,.19),"road")
    # Green corrugated delivery doors, common numbering and a patched lintel.
    for x in [3.81,4.59]:
        box(Vector3(x,1.12,8.815),Vector3(.74,2.19,.042),"green")
        box(Vector3(x,1.66,8.85),Vector3(.56,.5,.04),"glass")
        box(Vector3(x,.28,8.85),Vector3(.7,.19,.04),"steel")
        box(Vector3(4.2+signf(x-4.2)*.11,1.03,8.89),Vector3(.035,.36,.065),"linen")
    signboard(Vector3(6.6,3.12,12.41),"04   VELIN WORKS",4.15,1,.68)
    strip(Vector3(6.6,2.59,11.44),1.68)
    for x in [5.18,7.99]:
        pipe(Vector3(x,2.77,12.41),Vector3(x,2.77,11.67),.038,"steel")
    for i in 13:
        box(Vector3(5.78,.082,11.9+i*.53),Vector3(.44,.012,.17),"paint").rotation.y=.57
    for z in [11.82,18.55]:
        box(Vector3(7.5,.075,z),Vector3(3.88,.016,.096),"paint")
    for z in [28,30.75]:
        for x in [-4.94,4.94]:
            box(Vector3(x,2.8,z),Vector3(.59,.16,.29),"steel")
            box(Vector3(x,2.68,z),Vector3(.49,.12,.19),"tube")

func quay_front() -> void:
    # Canal beyond the parapet. The far bank and pilings carry a tide stain.
    var bank := 21.5 if yard.connected else 25.0
    var span := 8 if yard.connected else 15
    box(Vector3(bank,-.54,35.9),Vector3(span,.15,10.5),"blue")
    box(Vector3(bank,1.1,30.71),Vector3(span,3.6,.4),"brick")
    box(Vector3(bank,.05,30.96),Vector3(span,1.06,.12),"teal")
    box(Vector3(bank,.62,30.97),Vector3(span,.1,.13),"salt")
    for i in 22:
        var x := 18.2+fmod(i*2.83,11.7)
        if yard.connected and x>25: continue
        var z := 31.32+fmod(i*1.27,9.3)
        box(Vector3(x,-.45,z),Vector3(.33+(i%4)*.26,.017,.09),"lime" if i%3==0 else "teal")
    for x in [18.1,21.1,24.1,27.1,30.1]:
        if yard.connected and x>25: continue
        pipe(Vector3(x,-.7,40.86),Vector3(x,1.22,40.86),.114)
        pipe(Vector3(x,.77,40.86),Vector3(x,.89,40.86),.14,"salt")
    for y in [.65,1.14]:
        pipe(Vector3(17.25,y,40.86),Vector3(25.5 if yard.connected else 30.1,y,40.86),.055,"steel")
    for x in [20,27]:
        if yard.connected and x==27: continue
        box(Vector3(x,4.1,29.3),Vector3(5.8,8.2,2.5),"brick")
        for y in [2,5.3]:
            for dx in [-1.4,1.4]:
                window(Vector3(x+dx,y,30.61),1,y<3 and dx<0)
    # Loading route from the market to the slip.
    for i in 21:
        box(Vector3(18+i*.75,.065,46.13),Vector3(.27,.025,.71),"paint").rotation.y=.46
    for x in [31.63,34.37]:
        box(Vector3(x,.06,44.16),Vector3(.11,.02,4.68),"paint")
    for x in [30.52,35.48]:
        pipe(Vector3(x,.07,41.76),Vector3(x,5.36,41.76),.16)
        for y in [.56,2.43,4.4]:
            pipe(Vector3(x,y,41.76),Vector3(x,y+.14,41.76),.21,"steel")
    box(Vector3(33,5.04,41.59),Vector3(5,.25,.23),"rust")
    signboard(Vector3(33,4.41,41.83),"SALT HOUSE",4.62,1,.98)
    strip(Vector3(33,3.36 if yard.connected else 2.76,42.01),2.22)
    for i in 11:
        box(Vector3(36.03+i*.56,.42,41.37),Vector3(.59,.61+.13*(i%3),.06),"salt")
    for y in [1.73,2.17]:
        pipe(Vector3(35.59,y,41.58),Vector3(41.8,y,41.58),.146)
    # A recessed meter backplate ties the service lamps to the rising main.
    box(Vector3(39.1,2.4,49.51),Vector3(5.5,4.78,.09),"brick")
    box(Vector3(37.3,1.52,49.41),Vector3(1.76,3.04,.15),"green")
    box(Vector3(37.3,1.96,49.29),Vector3(1.65,.73,.11),"enamel")
    for x in [36.5,38.1]:
        pipe(Vector3(x,.1,49.23),Vector3(x,4.75,49.23),.064)
        for y in [.34,1.24,2.65,4.34]:
            pipe(Vector3(x,y,49.23),Vector3(x,y+.13,49.23),.097,"steel")
    for x in [39.34,40.93]:
        model("fan",Vector3(x,2.1,49.39),PI).scale=Vector3.ONE*.74
    # Return line and marker on the pump wall facing the market.
    box(Vector3(36.28,1.97,51.25),Vector3(.17,4.01,3.37),"brick")
    for y in [.67,1.16]:
        pipe(Vector3(36.05,y,49.57),Vector3(36.05,y,52.88),.17)
    for z in [50.3,52.1]:
        pipe(Vector3(36.05,.21,z),Vector3(36.05,4.68,z),.14,"steel")
        pipe(Vector3(36.05,2.07,z),Vector3(36.05,2.48,z),.16,"paint")
    # Hood and awning in the ration queue, below the stock readout.
    for i in 9:
        box(Vector3(26.29+i*.45,2.6,44.55),Vector3(.45,.3,.085),"linen" if i%2 else "rust")
    signboard(Vector3(28.1,2.14,43.32),"WATER   /   RATIONS",2.51)
    for i in 3:
        var at := Vector3(27.29+i*.52,.06,43.11)
        pipe(at,at+Vector3.UP*.66,.23,"blue")
        pipe(at+Vector3.UP*.66,at+Vector3.UP*.71,.24,"steel")

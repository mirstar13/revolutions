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
    yard._collision_box(self,Vector3(4.2,2.91,9.2),Vector3(3.1,.12,1.36))
    yard._collision_box(self,Vector3(-2.75,2.91,25.38),Vector3(3.1,.12,1.36))
    portal(Vector3(4.2,0,8.64),1,"04   /   VELIN WORKS")
    for x in [7.6,8.9]:
        model("fan",Vector3(x,2.1,8.6)).scale=Vector3.ONE*.74
    for x in [3.3,9.5]:
        pipe(Vector3(x,8.7,7),Vector3(x,13.8,7),.48)
        for y in [10,12,13.7]:
            pipe(Vector3(x,y,7),Vector3(x,y+.14,7),.55,"steel")
    # Clinic and municipal frontage
    facade(Vector3(0,0,26.04),3,2,-1,"cream",true)
    portal(Vector3(-2.75,0,25.94),-1,"CANAL   /   02")
    for size in [Vector3(1.42,.4,.15),Vector3(.4,1.42,.15)]:
        box(Vector3(0,4.95,25.8),size,"red")
    box(Vector3(0,1.4,26.01),Vector3(9.2,2.8,.12),"teal")
    model("fan",Vector3(3.21,2.02,25.9),PI)
    facade(Vector3(0,0,49.94),4,3,-1,"stone",true)
    for x in [-5.6,-3.3,3.3,5.6]:
        box(Vector3(x,2.1,49.72),Vector3(.49,4.2,.6),"lime")
    facade(Vector3(26,0,57),5,3,-1,"brick",true)
    # Continuous row above the open ground-floor addresses.
    for i in 3:
        var x: float = -22.1-5.1*i
        facade(Vector3(x,3.29,44.54),2,2,1,["ochre","lime","brick"][i],false,2.55)
        for dx in [-1.52,1.52]:
            box(Vector3(x+dx,1.48,44.65),Vector3(1.31,2.96,.07),"lime")
            window(Vector3(x+dx,1.61,44.7),1,i==0,false)
        box(Vector3(x,3.14,44.7),Vector3(5.1,.24,.63),"teal")
    signboard(Vector3(-27.2,3.14,45.09),"COURT   /   1 – 2",2.5)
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
        box(Vector3(x,2.05,29.1),Vector3(.09,4.08,5.97),"teal")
        for z in [27.2,29.1,31.0]:
            box(Vector3(x,2,z),Vector3(.28,1.94,1.42),"steel")
            box(Vector3(x+.17*side,2,z),Vector3(.12,1.72,1.18),"glass")
            box(Vector3(x+.24*side,1.1,z),Vector3(.29,.12,1.35),"stone")
        for z in [38.48,55.55]:
            box(Vector3(17.2*side,1.68,z),Vector3(.48,3.36,8.96 if z<40 else 4.12),"brick")
            box(Vector3(17.2*side,3.42,z),Vector3(.62,.18,9 if z<40 else 4.2),"stone")
        for z in [44,50]:
            box(Vector3(17.2*side,2,z),Vector3(.6,4,.58),"stone")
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
    box(Vector3(0,2.1,32.13),Vector3(9.25,4.2,.16),"lime")
    for x in [-3.34,-1.1,1.1,3.34]:
        window(Vector3(x,2.16,32.24),1,x<0)
    paving()
    bake()

func paving() -> void:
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

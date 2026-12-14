"""Blender authoring source. All garments share rest coordinates and joint weights."""
import sys
from pathlib import Path
from math import sin, cos, tau, exp, pi
import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0,str(HERE.parent))
import workwear
ROOT = HERE.parents[2]
OUT = ROOT / "frontends/godot/assets/characters"
OUT.mkdir(exist_ok=True)
NAMES = ["Ren","Mara","Orra","Rigger"]
FACE = (0,0,192,192)
SLEEVE = (0,192,192,64)
FRONT = (0,256,256,256)
CLOTH, DENIM, BOOT, SKIN, HAIR, CANVAS, METAL, RUBBER = [
    (256+i%2*128,i//2*128,128,128) for i in range(8)]

SLOT = {**dict.fromkeys(["CordJacket","BibOveralls","WatchCoat","OilskinShirt"],"Outerwear"),
        **dict.fromkeys(["WatchCap","SafetyHelmet"],"Headwear"),
        **dict.fromkeys(["DutyBelt","ToolBelt"],"Belt")}

def ring(z,w,d,x=0,y=0):
    return z,w,d,x,y

class Panel:
    def __init__(self,name,rig,material):
        self.name,self.rig,self.material = name,rig,material
        self.points,self.faces,self.uv,self.weights = [],[],[],[]

    def shell(self,rows,bone,tile,sides=16,front=None,sculpt=None,weights=None):
        start = len(self.points)
        for z,w,d,x,y in rows:
            for i in range(sides):
                a = (i/sides-.5)*tau
                bump = sculpt(z,a) if sculpt else 0
                self.points.append((x+w*sin(a),y+d*cos(a)+bump,z))
                self.weights.append(weights(z) if weights else {bone:1})
        def face(ids,coords,rect):
            self.faces.append(tuple(reversed(ids)))
            x,y,w,h = rect
            self.uv.append([((x+1+u*(w-2))/512,1-(y+1+v*(h-2))/512) for u,v in reversed(coords)])
        for k in range(len(rows)-1):
            for i in range(sides):
                j=(i+1)%sides
                ids=[start+k*sides+i,start+k*sides+j,start+(k+1)*sides+j,start+(k+1)*sides+i]
                show = front and abs((i+.5)/sides-.5)<=.25
                coords=[]
                for col,row in [(i,k),(i+1,k),(i+1,k+1),(i,k+1)]:
                    a=(col/sides-.5)*tau
                    u=.5-.5*sin(a) if show else col/sides
                    if front and not show:
                        u=(col/sides+.25)*2 if col/sides <= .25 else (col/sides-.75)*2
                    v=(rows[-1][0]-rows[row][0])/(rows[-1][0]-rows[0][0])
                    if show and front==FACE:
                        # Keep the mapped jaw inside the painted chin contour;
                        # the rectangular source includes hair beside the jaw.
                        extent = min(.91,rows[row][1]/.114)
                        u = .5+(u-.5)*extent
                        v = .025+.903*v
                    coords.append((u,v))
                face(ids,coords,front if show else tile)
        for k in (0,len(rows)-1):
            order=list(range(sides))
            if k==0: order.reverse()
            face([start+k*sides+i for i in order],[(.5+.47*sin(i*tau/sides),.5+.47*cos(i*tau/sides)) for i in order],tile)

    def finish(self):
        mesh=bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.points,[],self.faces)
        mesh.materials.append(self.material)
        layer=mesh.uv_layers.new(name="Tailoring")
        for p,coords in zip(mesh.polygons,self.uv):
            p.use_smooth=True
            for loop,coord in zip(p.loop_indices,coords):
                layer.data[loop].uv=coord
        obj=bpy.data.objects.new(self.name,mesh)
        bpy.context.collection.objects.link(obj)
        for i,weights in enumerate(self.weights):
            for name,value in weights.items():
                group=obj.vertex_groups.get(name) or obj.vertex_groups.new(name=name)
                group.add([i],value,'REPLACE')
        obj["wardrobe_slot"] = SLOT.get(self.name,self.name)
        obj.parent=self.rig
        obj.modifiers.new("Resident skin","ARMATURE").object=self.rig
        return obj

def joint(z,pivot,span,lower,upper):
    t=min(1,max(0,(z-pivot)/span+.5))
    return {lower:1-t,upper:t}

def resident(index):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    name=NAMES[index]
    rig=workwear.armature()
    mat=workwear.material(name+" textiles",(.45,.4,.35))
    tex=mat.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image=bpy.data.images.load(str(HERE/(name+".png")))
    tex.image.pack()
    tex.interpolation='Closest'
    mat.node_tree.links.new(tex.outputs['Color'],mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'])
    def panel(label): return Panel(label,rig,mat)
    head=panel("FaceAndHair")
    head.shell([ring(1.373,.071,.066),ring(1.451,.062,.059),ring(1.498,.061,.067,0,.002)],"Head",SKIN)
    # Ring landmarks follow painted chin, lip, nostril, eye and brow heights.
    def planes(z,a):
        nose=exp(-(a/.245)**2)*(.032*exp(-((z-1.566)/.018)**2)+.023*exp(-((z-1.588)/.035)**2))
        cheek=.011*exp(-((abs(a)-.59)/.32)**2)*exp(-((z-1.567)/.023)**2)
        orbit=-.009*exp(-((abs(a)-.51)/.28)**2)*exp(-((z-1.603)/.012)**2)
        return nose+cheek+orbit
    jaw=[1,.94,.91,1.03][index]
    head.shell([ring(z,w*jaw,d,0,y) for z,w,d,y in [
        (1.452,.046,.048,.035),(1.468,.066,.070,.019),(1.497,.081,.082,.009),
        (1.52,.087,.089,.006),(1.543,.091,.092,.002),(1.563,.095,.096,0),
        (1.577,.099,.098,-.001),(1.596,.10,.101,-.004),(1.612,.099,.105,-.004),
        (1.636,.098,.107,-.006),(1.665,.092,.103,-.012),(1.69,.076,.084,-.014),(1.701,.047,.061,-.018)]],
        "Head",SKIN,32,FACE,planes)
    for s in [-1,1]:
        head.shell([ring(1.535,.009,.012,s*.094),ring(1.558,.014,.021,s*.096),ring(1.59,.01,.015,s*.095)],"Head",SKIN,10)
    head.finish()
    hair=panel("Hair")
    # Variable hairline dips behind ears and down to nape.
    hair.shell([ring(1.59,.101,.108,0,-.008),ring(1.663,.101,.109,0,-.012),ring(1.699,.084,.093,0,-.016),ring(1.713,.042,.054,0,-.018),ring(1.719,.016,.018,0,-.018)],"Head",HAIR,24)
    for i,(x,y,z) in enumerate(hair.points[:24]):
        a=(i/24-.5)*tau
        taper=1-.18*max(0,-cos(a))
        hair.points[i]=(x*taper,y*taper,z+.061*cos(a)+.011*sin(3*a+index)-.008*cos(5*a))
    if index==1:
        hair.shell([ring(1.523,.038,.036,0,-.112),ring(1.565,.063,.058,0,-.113),ring(1.61,.045,.045,0,-.108)],"Head",HAIR)
    hair.finish()
    if index==2:
        cap=panel("WatchCap")
        cap.shell([ring(1.639,.101,.109),ring(1.663,.111,.123,0,.002),ring(1.705,.117,.127,0,.007),ring(1.721,.081,.09)],"Head",CLOTH,24)
        cap.shell([ring(1.637,.091,.065,0,.081),ring(1.645,.097,.072,0,.081)],"Head",BOOT,20)
        cap.finish()
    if index==3:
        hat=panel("SafetyHelmet")
        hat.shell([ring(1.636,.123,.138,0,.009),ring(1.649,.125,.141,0,.01),ring(1.654,.111,.12),ring(1.719,.103,.106),ring(1.75,.061,.073)],"Head",CANVAS)
        hat.finish()
    if index==3:
        # A shirt beneath a removable quilted flotation vest. Inspect them
        # independently in Blender; both follow the chest-to-hip blend.
        vest=panel("QuiltedVest")
        vest.shell([ring(.997,.196,.134),ring(1.035,.195,.136),ring(1.046,.188,.128),
                    ring(1.109,.19,.139),ring(1.12,.182,.13),ring(1.19,.192,.142),
                    ring(1.20,.185,.134),ring(1.272,.211,.152),ring(1.286,.205,.146),
                    ring(1.345,.218,.14),ring(1.379,.193,.112),ring(1.403,.101,.082)],
                   "Chest",CANVAS,20,weights=lambda z:joint(z,1.04,.22,"Hips","Chest"))
        vest.finish()
    if index==2:
        collar=panel("StandingCollar")
        collar.shell([ring(1.388,.099,.085),ring(1.439,.08,.075),
                      ring(1.452,.076,.073)],"Chest",CLOTH,16)
        collar.finish()
    torso=panel(["CordJacket","BibOveralls","WatchCoat","OilskinShirt"][index])
    hem=[.935,.97,.79,.875][index]
    breadth=[1,.94,.98,1.06][index]
    torso.shell([ring(z,w*breadth,d,0,y) for z,w,d,y in [
        (hem,.223 if index==2 else .194,.149 if index==2 else .126,0),(.98,.195,.129,0),(1.07,.15,.104,0),(1.19,.17,.12,0),
        (1.29,.194,.13,.004),(1.358,.222,.114,-.004),(1.392,.185,.092,-.002),(1.427,.077,.068,.001)]],
        "Chest",CLOTH,20,FRONT,weights=lambda z:joint(z,1.04,.22,"Hips","Chest"))
    torso.finish()
    if index in (1,2,3):
        gear=panel(["","CanvasPockets","DutyBelt","ToolBelt"][index])
        if index != 1:
            gear.shell([ring(.976,.185,.117),ring(1.015,.181,.118)],"Hips",BOOT,20)
        if index==1:
            for side in (-1,1):
                gear.shell([ring(1.00,.062,.015,side*.084,.102),ring(1.079,.07,.019,side*.084,.108),ring(1.091,.066,.021,side*.084,.112)],"Chest",CANVAS,8)
        else:
            gear.shell([ring(.921,.048,.045,.155,.029),ring(1.008,.052,.044,.159,.03)],"Hips",BOOT,8)
            gear.shell([ring(.982,.031,.011,0,.118),ring(1.009,.03,.012,0,.118)],"Hips",METAL,8)
        gear.finish()
    for s,side in [(-1,"L"),(1,"R")]:
        def limb(rows): return [ring(z,w*breadth,d,s*x,y) for z,w,d,x,y in rows]
        upper="UpperArm."+side
        fore="Forearm."+side
        sleeve=panel("Sleeve"+side)
        sleeve.shell(limb([(.934,.041,.045,.266,.008),(.96,.051,.056,.266,.004),(1.045,.056,.062,.27,0),
            (1.12,.062,.072,.258,-.007),(1.155,.061,.069,.258,0),(1.265,.071,.075,.246,0),(1.348,.078,.084,.216,0),(1.391,.053,.066,.202,0)]),
            upper,SLEEVE,14,weights=lambda z:joint(z,1.135,.11,fore,upper))
        sleeve.finish()
        hand=panel("Hand"+side)
        hand_tile=RUBBER if index in (1,3) else SKIN
        hand.shell(limb([(.861,.021,.033,.269,.006),(.881,.029,.041,.269,.008),(.916,.028,.04,.268,.009),(.946,.026,.03,.265,.005)]),fore,hand_tile,12)
        for f in range(4):
            y=(f-1.5)*.017+.008
            tip=.824+.008*abs(f-1)+(.009 if f==0 else 0)
            hand.shell(limb([(tip,.009,.007,.256,y),(.85,.011,.009,.268,y),(.883,.013,.01,.272,y)]),fore,hand_tile,8)
        hand.shell(limb([(.851,.011,.01,.248,.041),(.873,.016,.013,.249,.051),(.907,.018,.02,.262,.038)]),fore,hand_tile,8)
        palm=hand.finish()
        palm.shape_key_add(name="Basis")
        grip=palm.shape_key_add(name="Grip")
        for point in grip.data:
            depth=max(0,min(1,(.885-point.co.z)/.06))
            point.co.x-=s*.041*depth
            point.co.z+=.035*depth*depth
    legs=panel("TrousersAndBoots")
    legs.shell([ring(.862,.149,.095),ring(.923,.165,.108),ring(1.002,.155,.101)],"Hips",DENIM)
    boots=panel("Footwear")
    for s,side in [(-1,"L"),(1,"R")]:
        thigh,shin,foot=["%s.%s"%(b,side) for b in ("Thigh","Shin","Foot")]
        legs.shell(limb([(.133,.058,.065,.11,0),(.166,.074,.071,.111,-.002),(.21,.062,.064,.11,.004),
            (.35,.075,.076,.109,-.012),(.483,.068,.073,.11,.006),(.526,.074,.081,.109,.013),
            (.565,.072,.082,.108,0),(.728,.089,.102,.101,-.006),(.887,.098,.111,.089,-.004),(.969,.087,.098,.082,0)]),
            thigh,DENIM,16,weights=lambda z:joint(z,.52,.15,shin,thigh))
        boots.shell(limb([(.013,.072,.134,.11,.04),(.036,.073,.135,.11,.04),(.071,.07,.131,.11,.038),(.096,.064,.112,.11,.016),(.119,.06,.077,.11,-.006),(.171,.06,.069,.11,-.009)]),foot,BOOT,16)
    legs.finish()
    boots.finish()
    workwear.clips(rig)
    bpy.context.scene.render.fps=24
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE/(name+".blend")),compress=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT/(name+".glb")),export_animation_mode="NLA_TRACKS",export_force_sampling=True)

if __name__ == "__main__":
    for index in range(4):
        resident(index)

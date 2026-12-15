"""Run inside Blender with the unmodified RenV2.blend open."""
from pathlib import Path
from math import exp, sin
import sys
import bpy

here = Path(__file__).resolve().parent
sys.path.insert(0,str(here.parent / "salt"))
from residents import Panel, joint, OUT

scene = bpy.context.scene
source = {o.name:o for o in scene.objects if o.type == "MESH"}
rig = source["Crop"].parent
mat = source["Crop"].data.materials[0]
canvas, hair = (0,256,128,128), (384,256,128,128)
parts = []

def copy(item, name):
    ob = item.copy()
    ob.data = item.data.copy()
    scene.collection.objects.link(ob)
    ob.name = name
    return ob

def part(key, name):
    ob = copy(source[key], name)
    parts.append(ob)
    return ob

def chest(z):
    if z < 1.132:
        return joint(z,1.076,.112,"Hips","Spine")
    return joint(z,1.188,.112,"Spine","Chest")

def panel(name):
    return Panel(name,rig,mat)

# A split hem, raised placket and a separate breast card.
coat = panel("Smock")
coat.shell([(z,w,d,0,y) for z,w,d,y in [
    (.825,.222,.166,.003),(.844,.224,.168,.003),(.976,.202,.149,.006),
    (1.13,.176,.135,.002),(1.32,.204,.156,.013),(1.40,.201,.133,.008),
    (1.454,.132,.099,.009),(1.476,.091,.088,.012)]],None,canvas,28,canvas,weights=chest)
for i in reversed(range(len(coat.faces))):
    if i>=196 or (i<28 and i%28 in (13,14)):
        del coat.faces[i],coat.uv[i]
coat.shell([(z,.013,.008,.036,y) for z,y in [
    (.84,.168),(.976,.154),(1.13,.135),(1.32,.168),(1.4,.14),(1.46,.103)]],None,canvas,8,weights=chest)
source["Smock"]=coat.finish()
card=panel("Badge")
card.shell([(1.273,.034,.01,-.092,.157),(1.321,.034,.01,-.092,.157)],"Chest",(128,384,128,128),8)
card.shell([(1.31,.036,.012,-.092,.157),(1.321,.036,.012,-.092,.157)],"Chest",(128,256,128,128),8)
source["Badge"]=card.finish()

bib=panel("Bib")
bib.shell([(.963,.189,.15,0,0),(1.078,.174,.133,0,0),(1.172,.163,.123,0,0)],None,canvas,24,canvas,weights=chest)
# Contoured apron over the knit with two straps returning down the back.
for s in [-1,1]:
    bib.shell([(z,w,d,s*x,y) for z,w,d,x,y in [
        (1.14,.026,.014,.078,.115),(1.33,.023,.014,.093,.132),
        (1.417,.025,.014,.117,.096),(1.463,.025,.018,.116,.048),
        (1.477,.024,.016,.115,0)]],"Chest",canvas,8)
    bib.shell([(1.12,.025,.014,s*.078,-.118),(1.39,.025,.014,s*.117,-.092),
               (1.477,.024,.016,s*.115,0)],"Chest",canvas,8)
    bib.shell([(1.29,.028,.017,s*.09,.14),(1.311,.028,.017,s*.09,.14)],"Chest",(128,384,128,128),8)
bib.shell([(1.08,.133,.019,0,.127),(1.19,.137,.021,0,.123),(1.30,.126,.024,0,.144)],None,canvas,12,canvas,weights=chest)
source["Bib"]=bib.finish()

for build,shoulder,waist,hips,bust in [
    ("Frame",1,1,1,0),("Heavy",1.10,1.21,1.07,.009),
    ("Willow",.93,.84,1.035,.024),("Pear",.96,.97,1.13,.032)
]:
    for key in ["RibKnit","DockJacket","Facings","Smock","Badge","Bib","Waist","TrousersAndBoots","Sleeve.L","Sleeve.R"]:
        ob=part(key,build+key.replace(".",""))
        if key=="RibKnit":
            # Panel.shell's wrapped back seam can straddle two atlas islands.
            for face in ob.data.polygons:
                for index in face.loop_indices:
                    uv=ob.data.uv_layers.active.data[index].uv
                    uv.x=max(.258,min(.492,uv.x))
                    uv.y=max(.258,min(.492,uv.y))
        for v in ob.data.vertices:
            x,y,z=v.co
            if key.startswith("Sleeve"):
                v.co.x*=1+(shoulder-1)*min(1,max(0,(z-1.08)*4))
                v.co.y*=shoulder
                continue
            gain=(hips-1)*exp(-((z-.9)/.161)**2)+(waist-1)*exp(-((z-1.124)/.123)**2)+(shoulder-1)*exp(-((z-1.36)/.12)**2)
            if key=="RibKnit":
                gain+=.13*exp(-((z-1.397)/.05)**2)
            v.co.x*=1+gain
            v.co.y*=1+gain*.76
            if y>0:
                v.co.y+=bust*exp(-((z-1.304)/.084)**2)*min(y/.09,1)

    # Narrow exposed knit sleeves between the fitted cuffs and shoulder cap.
    for side in ("L","R"):
        sleeve = part("Sleeve."+side,build+"ThinSleeve"+side)
        for v in sleeve.data.vertices:
            x,y,z = v.co
            centre = (.265-.065*max(0,(z-1.10)/.30))*(-1 if side=="L" else 1)
            ratio = 1-.22*exp(-((z-1.114)/.16)**2)
            v.co.x = (centre+(x-centre)*ratio)*(1+(shoulder-1)*min(1,max(0,(z-1.08)*4)))
            v.co.y *= ratio*shoulder

for style,jaw,cheek,nose in [("Heart",.84,.96,-.009),("Round",.95,1.055,-.007),("Square",1.15,1.06,.005),("Lean",.95,.94,.003)]:
    for v in part("FaceAndHair",style).data.vertices:
        x,y,z=v.co
        if z < 1.51:
            v.co.x *= .86
            v.co.y *= .86
        v.co.x*=1+(jaw-1)*exp(-((z-1.553)/.046)**2)+(cheek-1)*exp(-((z-1.61)/.033)**2)
        v.co.y+=nose*exp(-(x/.019)**2-((z-1.60)/.02)**2)*max(0,min(1,y/.09))

for name in ["Short","Bob","Knot","Sweep"]:
    ob=part("Crop",name)
    for v in ob.data.vertices:
        x,y,z=v.co
        if name=="Bob" and y<.078:
            v.co.z-=max(0,1.703-z)*(.94+.26*sin(y*66))
            v.co.x*=1.13
        elif name in ["Short","Knot"]:
            v.co.z=1.676+(z-1.676)*.86
            if v.index>=140 and y>.085:
                v.co.z+=max(0,1.71-z)*.6
    if name=="Knot":
        # Sweep the front back over the crown, away from the brow.
        for v in ob.data.vertices:
            if 140 <= v.index < 392:
                v.co.y-=.036
                v.co.z+=.009
    if name=="Bob":
        fringe=panel("Bangs")
        for i in range(-4,5):
            x=i*.018
            y=.126-.038*(i/4)**2
            fringe.shell([(1.665+.014*sin(i),.004,.003,x+.008,y),(1.69,.019,.012,x,y),(1.72,.016,.018,x-.014,y-.016)],"Head",hair,7)
        parts.append(fringe.finish())
    if name=="Knot":
        bun=panel("Chignon")
        bun.shell([(z,w,w,0,-.106) for z,w in [(1.537,.023),(1.556,.056),(1.6,.074),(1.645,.062),(1.668,.025)]],"Head",hair,14)
        parts.append(bun.finish())

for key in ["Eyes","Hand.L","Hand.R","Footwear"]:
    part(key,key.replace(".","")+"Base")
for v in part("Footwear","Industrial").data.vertices:
    v.co.x+=(v.co.x-(.111 if v.co.x>0 else -.111))*.105
    v.co.z*=1.19

for o in source.values():
    bpy.data.objects.remove(o,do_unlink=True)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(here/"Fittings.blend"),compress=True)
for part in parts:
    for i,ratio in [(1,.36),(2,.13)]:
        ob=copy(part,part.name+"Level"+str(i))
        ob.shape_key_clear()
        bpy.context.view_layer.objects.active=ob
        mod=ob.modifiers.new("Reduce","DECIMATE")
        mod.ratio=max(ratio,min(1,32/len(ob.data.vertices)))
        if part.name.endswith(("Facings","Badge","Waist","Bib")):
            mod.ratio=max(mod.ratio,.75 if i==1 else .5)
        if part.name.endswith("DockJacket"):
            mod.ratio=max(mod.ratio,.53 if i==1 else .27)
        bpy.ops.object.modifier_move_up(modifier=mod.name)
        bpy.ops.object.modifier_apply(modifier=mod.name)
        # Decimation can extrapolate past the canvas border on the lapel.
        if part.name.endswith("Facings"):
            for corner in ob.data.uv_layers.active.data:
                if corner.uv.y < 0:
                    corner.uv.y = 129/512
for ob in rig.children:
    if ob.type=="MESH":
        ob.data.materials.clear()
        ob.data.validate()
        assert len(ob.data.polygons) and not ob.data.validate(), ob.name
bpy.ops.export_scene.gltf(filepath=str(OUT.parent/"people/Fittings.glb"),export_animations=False,export_materials="NONE")

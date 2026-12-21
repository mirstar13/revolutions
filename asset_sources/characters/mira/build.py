"""Blender 4.3.2, starting from the shared, read-only Fittings.blend."""
import bpy
import subprocess
import sys
import tempfile
from pathlib import Path
from math import sin, cos, exp, pi, tau

here = Path(__file__).resolve().parent
sys.path.insert(0, str(here.parent / "salt"))
from residents import Panel, joint, OUT

source = {o.name:o for o in bpy.context.scene.objects if o.type == "MESH"}
rig = source["Heart"].parent
material = source["Heart"].data.materials[0]
parts = []

# Preserve Sculta's Z-up section loops and quads for tailoring and weighting.
def patterns():
    forms = {}
    offset = 1
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp)/"cut.obj"
        subprocess.run(["sculta","eval","--strict","--scene","--out",path,here/"dock.sculta"],check=True)
        for line in path.read_text().splitlines():
            op, *args = line.split()
            if op == "o":
                start = offset
                vertices, faces = forms[args[0]] = [], []
            elif op == "v":
                vertices.append(tuple(map(float,args)))
                offset += 1
            elif op == "f":
                faces.append([int(i)-start for i in args])
    return forms

forms = patterns()
canvas = (0,256,128,128)
knit = (128,256,128,128)

def uv(tile,u,v):
    x,y,w,h = tile
    return ((x+2+u*(w-4))/512, 1-(y+2+v*(h-4))/512)

def panel(name):
    return Panel(name,rig,material)

def finish(p):
    ob = p.finish()
    parts.append(ob)
    return ob

def apply(ob,mod):
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_move_up(modifier=mod.name)
    bpy.ops.object.modifier_apply(modifier=mod.name)

def cut(name):
    ob = source.pop(name)
    parts.append(ob)
    return ob

def clamp(t):
    return max(0,min(1,t))

def chest(z):
    if z < 1.132:
        return joint(z,1.076,.112,"Hips","Spine")
    return joint(z,1.188,.112,"Spine","Chest")

def jacket():
    p = panel("WillowDockJacket")
    verts,faces = forms["dock"]
    for i,(x,y,z) in enumerate(verts):
        a = i%32*tau/32
        # The opening widens over the sternum. Draw in under the blades.
        if i%32 in (7,9):
            x = (8-i%32)*(.030+.042*clamp((z-1.29)/.17))
            y += .003
        elif i%32 in (6,10):
            x = (8-i%32)*max(.036,abs(x)*.5)
            y += .005
        ripple = (.002+.005*exp(-((z-1.055)/.052)**2))*sin(a*5+z*38)
        x += ripple*cos(a)
        y += ripple*sin(a) - .009*exp(-((abs(x)-.087)/.046)**2-((z-1.35)/.09)**2)*max(0,-sin(a))
        p.points.append((x,y,z+ripple*.62))
        side = ".L" if x<0 else ".R"
        w = clamp((abs(x)-.105)/.094)*clamp((z-1.31)/.08)
        p.weights.append({"Chest":1-w,"Clavicle"+side:w} if w else chest(z))
    for f in faces:
        if len(f)!=4 or f[0]%32 in (7,8): continue
        p.faces.append(f)
        p.uv.append([uv(canvas,.5+cos(i*tau/32)*.49,(1.47-verts[i][2])/.50) for i in f])
    ob = finish(p)
    mod = ob.modifiers.new("Folded hem","SOLIDIFY")
    mod.thickness = .006
    apply(ob,mod)

def sleeve(s,side):
    p = panel("WillowSleeve"+side[-1])
    for name,tile in [("sleeve",canvas),("rib",knit)]:
        verts,faces = forms[name]
        start = len(p.points)
        for i,(x,y,z) in enumerate(verts):
            a = i%16*tau/16
            fold = exp(-((z-1.132)/.06)**2)+.55*exp(-((z-1.015)/.032)**2)
            ridge = .004*fold*sin(a*3+z*52+s)
            p.points.append((s*(x+ridge*cos(a)), y+ridge*sin(a), z+fold*(.009*cos(a+.4)+ridge)))
            w = clamp((z-1.287)/.113)*clamp((.278-x)/.115)
            if w:
                weights = {"UpperArm"+side:1-w,"Clavicle"+side:w*.76,"Chest":w*.24}
            else:
                weights = joint(z,1.135,.119,"Forearm"+side,"UpperArm"+side)
            p.weights.append(weights)
        for f in faces:
            if s<0: f = f[::-1]
            p.faces.append([start+i for i in f])
            p.uv.append([uv(tile,.5+.47*sin(i*tau/16), (verts[-1][2]-verts[i][2])/(verts[-1][2]-verts[0][2])) for i in f])
    finish(p)

for ob in list(source.values()):
    if ob.name in ("WillowSleeveL","WillowSleeveR","WillowDockJacket"):
        bpy.data.objects.remove(source.pop(ob.name),do_unlink=True)
jacket()
for sign,side in [(-1,".L"),(1,".R")]:
    sleeve(sign,side)
for ob in source.values():
    bpy.data.objects.remove(ob,do_unlink=True)

for ob in parts:
    for level,ratio in [(1,.48),(2,.23)]:
        low = ob.copy()
        low.data = ob.data.copy()
        bpy.context.scene.collection.objects.link(low)
        low.name = ob.name+"Level"+str(level)
        mod = low.modifiers.new("Reduce","DECIMATE")
        mod.ratio = ratio
        apply(low,mod)
for ob in rig.children:
    if ob.type=="MESH":
        ob.data.materials.clear()
        assert len(ob.data.polygons) and not ob.data.validate(),ob.name
bpy.ops.export_scene.gltf(filepath=str(OUT.parent/"people/Mira.glb"),export_animations=False,export_materials="NONE")

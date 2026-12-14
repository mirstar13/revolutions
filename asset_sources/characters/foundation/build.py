from pathlib import Path
import sys
here=Path(__file__).resolve().parent
sys.path.insert(0,str(here))
from base import v,groups,np,arm,lower
import bpy
from mathutils import Vector
from math import *
out=here.parents[2]/'docs/media/foundation'
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
def obj(name,verts,faces):
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(verts,[],faces)
    ob=bpy.data.objects.new(name,mesh)
    sc.collection.objects.link(ob)
    return ob

def part(name,faces,verts=v):
    used=sorted(set(i for f in faces for i in f))
    idx={i:k for k,i in enumerate(used)}
    ob=obj(name,verts[used].tolist(),[[idx[i] for i in reversed(f)] for f in faces])
    for p in ob.data.polygons:p.use_smooth=True
    return ob,used

def render(label,views,height=.88,width=.86,pixels=320,h=710,y=0):
    sc.render.engine='CYCLES'
    sc.cycles.samples=14
    sc.cycles.use_denoising=False
    sc.render.resolution_x=pixels
    sc.render.resolution_y=h
    sc.world=bpy.data.worlds.new('Studio')
    sc.world.color=(.28,.30,.32)
    bpy.ops.object.camera_add()
    cam=sc.camera=bpy.context.object
    cam.data.type='ORTHO'
    cam.data.ortho_scale=width*max(1,h/pixels)
    lights=[]
    for a in views:
        for l in lights:bpy.data.objects.remove(l,do_unlink=True)
        lights=[]
        center=Vector((0,y,height))
        def place(ob,x,y,z):
            ob.location=center+Vector((x*cos(a)+y*sin(a),y*cos(a)-x*sin(a),z))
            ob.rotation_euler=(center-ob.location).to_track_quat('-Z','Y').to_euler()
        place(cam,0,4,.09)
        for x,d,z,power in [(2,2,3,290),(-1,-2,2,170),(-2,3,1,25)]:
            bpy.ops.object.light_add(type='AREA')
            lamp=bpy.context.object
            lights.append(lamp)
            lamp.data.energy=power
            lamp.data.size=2
            place(lamp,x,d,z)
        sc.render.filepath=str(out/f'{label}{round(degrees(a))}.png')
        bpy.ops.render.render(write_still=True)
    for l in lights+[cam]:bpy.data.objects.remove(l,do_unlink=True)

def clay():
    # Smooth pelvic shell from the garment cage, omit covered anatomy.
    def keep(f):
        x,y,z=v[f].mean(0)
        return z>1.01 or z<.715 or min(arm[f])>.2
    body,_=part("Form",[f for f in groups['body'] if keep(f)]+groups['helper-l-eye']+groups['helper-r-eye'])
    shell,_=part("Modesty",[f for f in groups['helper-tights'] if .65<v[f,2].mean()<1.045 and abs(v[f,0].mean())<.212])
    clay_mat=bpy.data.materials.new("Stone")
    clay_mat.diffuse_color=(.36,.34,.31,1)
    for ob in (body,shell):ob.data.materials.append(clay_mat)
    render("base",[0,pi/2,pi,pi/4])
    bpy.ops.wm.save_as_mainfile(filepath=str(here/'Form.blend'),compress=True)
if 'clay' in sys.argv:clay()

sys.path.insert(0,str(here.parent/'salt'))
import residents as old
import workwear
def textile():
    m=workwear.material('Salt canvas',(.42,.3,.2))
    t=m.node_tree.nodes.new('ShaderNodeTexImage')
    t.image=bpy.data.images.load(str(here/'RenV2.png'))
    t.image.pack()
    t.interpolation='Closest'
    m.node_tree.links.new(t.outputs['Color'],m.node_tree.nodes['Principled BSDF'].inputs['Base Color'])
    return m

def map_uv(ob,fn):
    mesh=ob.data
    mesh.materials.append(mat)
    layer=mesh.uv_layers.new(name="Cut")
    for p in mesh.polygons:
        for i in p.loop_indices:
            u,t=fn(*mesh.vertices[mesh.loops[i].vertex_index].co,p.center)
            layer.data[i].uv=(u/512,1-t/512)

def portrait(x,y,z,c):
    h=np.interp(z,[1.49,1.518,1.561,1.582,1.593,1.63,1.647,1.707],[432,374,307,271,251,198,177,73])
    if c.z<1.522 or c.y<-.008 or (c.y<.044 and c.z<1.579):return 52+x*257,433-(z-1.48)*122
    if c.y<.069 or abs(c.x)>.064:
        return np.clip(312+(y-.025)*830,291,368),np.clip(h*.49+4,52,174)
    return 126-810*x,h*.5

def skin(ob,fn):
    for i,vert in enumerate(ob.data.vertices):
        for name,w in fn(*vert.co).items():
            if w<=0:continue
            g=ob.vertex_groups.get(name) or ob.vertex_groups.new(name=name)
            g.add([i],w,'REPLACE')
    ob.parent=rig
    ob.modifiers.new('Deform','ARMATURE').object=rig

def face():
    for i in np.unique(groups["body"]):
        x,y,z=v[i]
        if y>.086 and 1.63<z<1.65:
            v[i,2]-=.0032*exp(-((abs(x)-.03)/.017)**4-((z-1.637)/.006)**2)
    head,_=part("FaceAndHair",[f for f in groups['body'] if min(v[f,2])>1.449 and max(abs(v[f,0]))<.121])
    map_uv(head,portrait)
    skin(head,lambda x,y,z:old.joint(z,1.535,.06,'Neck','Head'))
    eye,_=part("Eyes",groups['helper-l-eye']+groups['helper-r-eye'])
    map_uv(eye,lambda x,y,z,c:(468+(abs(x)-.03)*1600,88-(z-1.633)*1600))
    skin(eye,lambda *p:{'Head':1})
    locks=old.Panel('Crop',rig,mat)
    hair=(384,256,128,128)
    locks.shell([(1.636,.078,.061,0,-.009),(1.669,.082,.107,0,.017),(1.708,.076,.102,0,.018),(1.742,.054,.072,0,.021),(1.756,.022,.035,0,.025)],'Head',hair,28)
    for i,(x,y,z) in enumerate(locks.points[:28]):
        a=tau*i/28-pi
        locks.points[i]=(x,y+.045*max(0,cos(a)),z+.054*cos(a)+.008*sin(4*a))
    def lock(path,r):
        rows=[(z,r*w,r*w*.84,x,y) for (x,y,z),w in zip(path,[.07,.71,1,.6])]
        locks.shell(rows,'Head',hair,7)
    for i in range(-4,5):
        x=i*.015
        z=1.682-.012*sin(i*1.6)-.019*(i==1)+.003*i
        y=.129-.035*(i/4)**2
        lock([(x+.009*sin(i+1),y,z),(x-.002,y+.004,z+.026),(x-.016,y-.017,1.737-abs(i)*.005+.006*sin(i*4)),(x-.005,.052,1.758-abs(i)*.005+.006*cos(i*2))],.021+.005*sin(4*i))
    for s in (-1,1):
        for i in range(7):
            y=.059-.021*i
            x=s*(.077-.002*(i-2)**2)
            z=1.606+.031*sin(i*.88)
            lock([(x,y,z),(x*1.04,y-.012,z+.04),(x*.95,y-.009,1.688),(x*.73,y+.019,1.724)],.016)
    locks.finish()

if 'clay' not in sys.argv:
    rig=workwear.armature()
    mat=textile()
    face()
    if 'face' in sys.argv:render('face',[0,pi/4,pi/2],1.626,.31,390,410,.026)

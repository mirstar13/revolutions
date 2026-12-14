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

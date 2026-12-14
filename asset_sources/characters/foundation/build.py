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
    head,_=part("FaceAndHair",[f for f in groups['body'] if min(v[f,2])>1.449 and max(abs(v[f,0]))<.078])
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
        lock([(x+.009*sin(i+1),y,z),(x-.002,y+.004,z+.026),(x-.016,y-.017,1.737-abs(i)*.005+.006*sin(i*4)),(x-.005,.052,1.758-abs(i)*.005+.003*cos(i*2))],.021+.005*sin(4*i))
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

canvas,knit,denim,hair,hide,brass,boot,leather=[(128*(i%4),256+128*(i//4),128,128) for i in range(8)]
def panel(name):return old.Panel(name,rig,mat)
def torso(z):return old.joint(z,1.126,.21,'Hips','Chest')
def fold(p,start,n,amp):
    for i in range(start,len(p.points)):
        x,y,z=p.points[i]
        a=tau*(i-start)/n
        t=amp*(.55*sin(3*a+z*28)+.45*sin(5*a+z*63))
        p.points[i]=(x-t*sin(a),y-t*cos(a),z+.9*t)
def patch(p,points,bone,tile,thickness=.006):
    # Projected facing with turned edge.
    n=len(p.points)
    for d in (0,-thickness):
        for x,y,z in points:
            p.points.append((x,y+d,z))
            p.weights.append(torso(z) if not bone else {bone:1})
    for f in [(0,1,2,3),(7,6,5,4),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)]:
        p.faces.append(tuple(n+i for i in f))
        x,y,w,h=tile
        p.uv.append([((x+1+u*(w-2))/512,1-(y+1+v*(h-2))/512) for u,v in [(0,1),(0,0),(1,0),(1,1)]])
def front(p,x1,x2,z1,z2,y1,y2,tile,dy=0):
    pts=[(x1,y1,z1),(x1,y1,z2),(x2,y2,z2+dy),(x2,y2,z1+dy)]
    if x1>x2:pts.reverse()
    patch(p,pts,None,tile)

def outfit():
    k=panel('RibKnit')
    k.shell([old.ring(z,w,d,0,y) for z,w,d,y in [(.978,.166,.12,0),(1.04,.159,.119,0),(1.18,.15,.11,0),(1.335,.178,.128,.012),(1.40,.17,.114,.008),(1.459,.099,.085,.007),(1.478,.073,.072,.012)]],None,knit,24,knit,weights=torso)
    k.shell([(1.448,.086,.089,0,.009),(1.469,.081,.082,0,.009),(1.496,.076,.083,0,.004)],'Chest',knit,24)
    k.finish()
    p=panel('DockJacket')
    rows=[(.989,.188,.139,0,0),(1.023,.187,.136,0,0),(1.035,.18,.13,0,0),(1.062,.194,.146,0,0),(1.132,.18,.128,0,.002),(1.203,.184,.131,0,.004),(1.265,.193,.145,0,.009),(1.343,.206,.151,0,.008),(1.386,.216,.139,0,.004),(1.421,.207,.12,0,0),(1.451,.165,.099,0,0),(1.469,.099,.09,0,.004)]
    p.shell(rows,None,canvas,32,canvas,weights=torso)
    fold(p,64,32,.006)
    for i in reversed(range(len(p.faces))):
        if i>=32*(len(rows)-1) or i%32 in (15,16):
            del p.faces[i],p.uv[i]
    for i,(z,w,d,x,y) in enumerate(rows):
        for s in (-1,1):
            t=16+16*s
            gap=.041+.026*max(0,(z-1.3)/.17)
            p.points[32*i+16+s]=(gap*s,d+y,z)
            p.points[32*i+16+2*s]=(s*max(gap+.02,w*.39),d*.952+y,z)
    # Close the rear neck between the lapels with a turned standing band.
    coat=p.finish()
    thick=coat.modifiers.new('Turned edges','SOLIDIFY')
    thick.thickness=.008
    bpy.context.view_layer.objects.active=coat
    bpy.ops.object.modifier_move_up(modifier=thick.name)
    bpy.ops.object.modifier_apply(modifier=thick.name)
    p=panel('Facings')
    p.shell([(1.431,.122,.109,0,0),(1.468,.108,.099,0,0),(1.489,.098,.091,0,0)],"Chest",canvas,24)
    for i in reversed(range(len(p.faces))):
        if i>=48 or 9<=i%24<=14:del p.faces[i],p.uv[i]
    for s in (-1,1):
        pts=[(.055*s,.157,1.311),(.066*s,.103,1.464),(.146*s,.085,1.441),(.111*s,.145,1.403)]
        patch(p,pts if s>0 else pts[::-1],'Chest',canvas,.012)
        front(p,.066*s,.153*s,1.056,1.155,.145,.096,canvas,.026)
        front(p,.065*s,.155*s,1.131,1.158,.152,.106,canvas,.027)
    front(p,-.136,-.078,1.303,1.317,.136,.164,canvas)
    front(p,-.108,-.103,1.28,1.329,.164,.165,leather)
    front(p,-.116,-.094,1.264,1.298,.169,.17,brass,.003)
    for z,d in [(1.012,.143),(1.112,.141),(1.212,.148),(1.311,.166)]:
        front(p,.048,.062,z,z+.014,d,d,brass)
    p.finish()
    p=panel("Waist")
    p.shell([(.929,.174,.132,0,.006),(.994,.176,.136,0,.006)],'Hips',leather,28)
    front(p,-.029,.029,.938,.975,.145,.145,brass)
    front(p,-.02,.02,.944,.969,.148,.148,leather)
    p.finish()
    for s,side in [(-1,'.L'),(1,'.R')]:
        p=panel("Sleeve"+side)
        def limb(z):return old.joint(z,1.135,.145,'Forearm'+side,'UpperArm'+side)
        for tile,rows in [(knit,[(.903,.041,.045,.268,.009),(.962,.045,.046,.265,.008)]),
        (canvas,[(.943,.053,.054,.265,.008),(.981,.055,.057,.264,.006),(.985,.047,.05,.264,0),(1.005,.068,.071,.264,.003),(1.041,.061,.071,.263,.004),(1.088,.072,.075,.259,.004),(1.119,.061,.071,.26,0),(1.146,.074,.083,.253,-.009),(1.167,.067,.077,.251,0),(1.243,.075,.089,.242,0),(1.326,.08,.096,.221,0),(1.381,.076,.099,.203,0),(1.42,.061,.079,.193,0),(1.434,.034,.05,.18,0)])]:
            start=len(p.points)
            p.shell([(z,w,d,s*x,y) for z,w,d,x,y in rows],None,tile,16,weights=limb)
            if tile==canvas:fold(p,start+48,16,.006)
        p.finish()
        hand,ids=part('Hand'+side,[f for f in groups['body'] if min(arm[f])>.8 and max(v[f,2])<.957 and v[f[0],0]*s>0])
        map_uv(hand,lambda x,y,z,c:(62+620*y,391+(.957-z)*571))
        skin(hand,lambda x,y,z:old.joint(z,.931,.036,'Wrist'+side,'Forearm'+side))
        hand.shape_key_add(name="Basis")
        grip=hand.shape_key_add(name="Grip")
        for q in grip.data:
            x,y,z=q.co
            bend=max(0,.847-z)
            q.co.x-=s*.057*sin(bend*21)
            q.co.z+=bend-.045*sin(bend*21)
    trousers()
    boots()

def trousers():
    pts=v.copy()
    for i in np.unique(groups['helper-tights']):
        x,y,z=v[i]
        s=1 if x>0 else -1
        a=atan2(abs(x)-.11,y)
        extra=.019+.005*sin(z*67+cos(a)*2)+.0025*sin(5*a+z*20)
        t=np.clip((.78-z)/.22,0,1)
        pts[i,0]=x+s*(t*extra*sin(a)+(1-t)*abs(x)*.06)
        pts[i,1]=y+t*extra*cos(a)+(1-t)*.006
    faces=[f for f in groups['helper-tights'] if .133<v[f,2].mean()<1.001 and abs(v[f,0].mean())<.214]
    ob,_=part("TrousersAndBoots",faces,pts)
    map_uv(ob,lambda x,y,z,c:(319+min(59,max(-59,(abs(x)-.106)*510)),257+(.999-z)*134))
    def leg(x,y,z):
        side='.L' if x<0 else '.R'
        if z>.7:return old.joint(z,.889,.159,'Thigh'+side,'Hips')
        return old.joint(z,.52,.155,'Shin'+side,'Thigh'+side)
    skin(ob,leg)

def boots():
    p=panel('Footwear')
    for s,side in [(-1,'.L'),(1,'.R')]:
        for tile,rows in [(leather,[(.004,.064,.143,.062),(.027,.071,.148,.062),(.04,.071,.148,.062)]),(boot,[(.034,.068,.146,.062),(.064,.066,.14,.059),(.083,.064,.127,.051),(.092,.061,.096,.023),(.13,.058,.078,0),(.184,.063,.071,-.004)])]:
            p.shell([(z,w,d,s*.111,y) for z,w,d,y in rows],'Foot'+side,tile,20,tile)
    p.finish()
if 'dress' in sys.argv:
    outfit()
    render('coat',[0,pi/4,pi/2,pi])

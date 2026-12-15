"""Editable rooftop extractor. Front faces -Y, mount plane Y=0."""
import bpy as b
from math import pi, sin, cos
b.ops.wm.read_factory_settings(use_empty=True)
def paint(name, rgb):
    m=b.data.materials.new(name)
    m.diffuse_color=(*rgb,1)
    return m
case=paint('Oxide enamel',(.24,.29,.27))
iron=paint('Iron',(.05,.07,.07))
blade=paint('Galvanized',(.48,.46,.39))
def finish(m):
    o=b.context.object
    o.data.materials.append(m)
    return o
def bar(x,y,z,w,d,h,m):
    b.ops.mesh.primitive_cube_add(size=1,location=(x,y,z))
    o=finish(m)
    o.scale=(w,d,h)
    return o
def disc(x,y,z,r,d,m):
    b.ops.mesh.primitive_cylinder_add(vertices=16,radius=r,depth=d,location=(x,y,z),rotation=(pi/2,0,0))
    finish(m)
body=bar(0,-.24,0,1.56,.48,1,case)
b.ops.object.transform_apply(location=False,rotation=False,scale=True)
body.modifiers.new('Folded edge','BEVEL').width=.04
disc(-.24,-.49,0,.46,.05,blade)
disc(-.24,-.52,0,.417,.02,iron)
for i in range(7):
    a=2*pi*i/7
    bar(-.24+.23*cos(a),-.56,.23*sin(a),.31,.04,.13,case).rotation_euler=(.3,-a+.28,0)
disc(-.24,-.575,0,.12,.08,blade)
for i in range(-5,6):
    bar(-.24,-.62,i*.07,.86,.02,.014,iron)
    bar(.516,-.49,i*.07,.32,.045,.032,iron)
for x in [-.57,.57]:
    bar(x,-.3,-.54,.085,.65,.1,iron)
    bar(x,-.04,-.7,.085,.08,.42,iron)
b.ops.export_scene.gltf(filepath='frontends/godot/court/extractor.glb',export_apply=True)

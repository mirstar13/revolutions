"""Original exterior-only prop profiles. Coordinates use the shared hand socket."""
from pathlib import Path
import bpy
from PIL import Image

HERE=Path(__file__).resolve().parent
OUT=HERE.parents[2]/"frontends/godot/assets/characters"
paint=Image.open(HERE/"finish-paint.png").convert("RGB")
swatches=Image.new("RGB",(256,256))
half=paint.width//2
for i in range(4):
    x,y=i%2*half,i//2*half
    patch=paint.crop((x,y,x+half,y+half)).resize((256,64),Image.Resampling.LANCZOS)
    swatches.paste(patch,(0,i*64))
swatches.save(HERE/"hardware.png")
for modern,name in enumerate(["SlipCarbine","WatchCarbine"]):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    tex=bpy.data.images.load(str(HERE/"hardware.png"))
    tex.pack()
    materials=[]
    for k,label in enumerate(["Oiled ash","Blued steel","Moulded rubber","Worn alloy"]):
        m=bpy.data.materials.new(label)
        m.use_nodes=True
        shader=m.node_tree.nodes.get("Principled BSDF")
        t=m.node_tree.nodes.new("ShaderNodeTexImage")
        t.image=tex
        t.interpolation="Closest"
        m.node_tree.links.new(t.outputs["Color"],shader.inputs["Base Color"])
        shader.inputs["Metallic"].default_value=.55 if k in (1,3) else 0
        shader.inputs["Roughness"].default_value=[.62,.45,.84,.56][k]
        materials.append(m)
    def plate(label,profile,width,k):
        n=len(profile)
        verts=[(x,y,z) for x in (-width,width) for y,z in profile]
        faces=[tuple(reversed(range(n))),tuple(range(n,2*n))]
        faces.extend((i,(i+1)%n,n+(i+1)%n,n+i) for i in range(n))
        mesh=bpy.data.meshes.new(label)
        mesh.from_pydata(verts,[],faces)
        mesh.materials.append(materials[k])
        uv=mesh.uv_layers.new()
        ys,zs=zip(*profile)
        for loop in mesh.loops:
            x,y,z=verts[loop.vertex_index]
            u=.02+.96*(y-min(ys))/(max(ys)-min(ys))
            v=.02+.96*(z-min(zs))/(max(zs)-min(zs))
            uv.data[loop.index].uv=(u,1-(k+1-v)/4)
        obj=bpy.data.objects.new(label,mesh)
        bpy.context.collection.objects.link(obj)
        b=obj.modifiers.new("Edge wear","BEVEL")
        b.width=.003
        b.segments=1
    if modern:
        plate("Shoulder pad",[(-.28,-.052),(-.21,-.022),(-.09,.025),(-.075,.068),(-.275,.068)],.027,2)
        plate("Grip",[(-.069,-.084),(-.03,-.076),(.012,.029),(-.038,.033)],.019,2)
        plate("Magazine",[(.056,-.099),(.102,-.106),(.117,-.083),(.096,.028),(.052,.031)],.018,1)
        plate("Ventilated fore-end",[(.128,.01),(.294,.018),(.302,.074),(.138,.083)],.029,2)
        for i in range(7):
            y=.152+i*.019
            plate("Moulded rib",[(y,.017),(y+.007,.018),(y+.009,.071),(y+.002,.072)],.031,2)
    else:
        plate("Ash stock",[(-.313,-.052),(-.263,-.05),(-.117,.005),(-.061,-.023),(-.028,-.016),(.013,.015),(.182,.018),(.18,.054),(-.06,.049),(-.137,.034),(-.315,.06)],.027,0)
        plate("Fore-end",[(.105,.016),(.276,.024),(.30,.042),(.292,.062),(.105,.068)],.031,0)
        plate("Heel plate",[(-.32,-.05),(-.309,-.052),(-.311,.06),(-.321,.059)],.028,1)
    plate("Receiver",[(-.074,.026),(.144,.025),(.157,.071),(.118,.084),(-.064,.084),(-.083,.065)],.024,1)
    plate("Barrel",[(.137,.046),(.407,.049),(.407,.071),(.139,.075)],.012,1)
    plate("Blade",[(.349,.067),(.378,.067),(.371,.096),(.364,.098)],.006,1)
    plate("Rear sight",[(-.055,.081),(-.022,.081),(-.025,.10),(-.044,.10)],.011,1)
    for i,shape in enumerate([[(-.046,.028),(-.052,-.015),(-.045,-.022),(-.035,.027)],[(-.048,-.022),(.028,-.022),(.036,-.013),(-.049,-.014)],[(.026,-.018),(.04,.032),(.032,.032),(.018,-.015)]]):
        plate("Guard rim",shape,.008,1)
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE/(name+".blend")),compress=True)
    # Keep separate editable profiles in the .blend. Batch the static runtime
    # exterior by material, after applying each profile's edge bevel.
    solids=list(bpy.context.scene.objects)
    for obj in solids:
        bpy.context.view_layer.objects.active=obj
        bpy.ops.object.modifier_apply(modifier="Edge wear")
        obj.select_set(True)
    bpy.ops.object.join()
    bpy.context.object.name=name
    bpy.ops.export_scene.gltf(filepath=str(OUT/(name+".glb")))

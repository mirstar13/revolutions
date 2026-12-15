"""Audit the runtime GLBs and render the actual UV islands over their atlases."""
import json
from pathlib import Path
import struct
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
MODELS = ROOT / "frontends/godot/assets/characters"
MEDIA = ROOT / "docs/media/character-art"
RESIDENTS = ("Ren","Mara","Orra","Rigger")
PROPS = ("SlipCarbine","WatchCarbine")


def read_glb(path):
    data = path.read_bytes()
    size = struct.unpack_from("<I",data,12)[0]
    return json.loads(data[20:20+size]), data[28+size:]


def values(doc, binary, index):
    field = doc["accessors"][index]
    view = doc["bufferViews"][field["bufferView"]]
    components = {"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4,"MAT4":16}[field["type"]]
    types = {5121:"B",5123:"H",5125:"I",5126:"f"}
    record = struct.Struct("<"+types[field["componentType"]]*components)
    start = view.get("byteOffset",0)+field.get("byteOffset",0)
    stride = view.get("byteStride",record.size)
    return [record.unpack_from(binary,start+i*stride) for i in range(field["count"])]


def rig_names(doc):
    return [doc["nodes"][i]["name"] for i in doc["skins"][0]["joints"]]


def main():
    old, _ = read_glb(MODELS/"workwear.glb")
    clips = {a["name"] for a in old["animations"]}
    strip = Image.new("RGB",(4*320,2*320+36),"#d8dcdb")
    label = ImageDraw.Draw(strip)
    for i,name in enumerate(RESIDENTS+PROPS):
        doc, binary = read_glb(MODELS/(name+".glb"))
        resident = name in RESIDENTS
        atlas = Image.open(HERE/((name if resident else "hardware")+".png")).convert("RGB")
        uv = Image.blend(atlas,Image.new("RGB",atlas.size,"#111918"),0.6)
        lines = ImageDraw.Draw(uv)
        if resident:
            assert len(doc["skins"]) == 1 and rig_names(doc) == rig_names(old), name
            assert {a["name"] for a in doc["animations"]} == clips, name
        triangles = 0
        for mesh in doc["meshes"]:
            for primitive in mesh["primitives"]:
                attr = primitive["attributes"]
                points = values(doc,binary,attr["TEXCOORD_0"])
                assert all(0<=u<=1 and 0<=v<=1 for u,v in points)
                if resident:
                    assert "JOINTS_0" in attr
                    weights = values(doc,binary,attr["WEIGHTS_0"])
                    assert all(abs(sum(w)-1)<0.001 for w in weights)
                indices = values(doc,binary,primitive["indices"])
                triangles += len(indices)//3
                for j in range(0,len(indices),3):
                    face = [points[index] for (index,) in indices[j:j+3]]
                    xy = [(u*(uv.width-1),v*(uv.height-1)) for u,v in face]
                    lines.line(xy+[xy[0]],fill="#b1d6c6")
        print(f"{name}: {triangles} triangles; {len(doc['meshes'])} mesh parts; {atlas.size} atlas")
        if resident:
            strip.paste(atlas.resize((320,320)),(320*i,36))
            strip.paste(uv.resize((320,320)),(320*i,356))
            label.text((320*i+12,9),name,fill="#162223",font=ImageFont.load_default(size=18))
    strip.save(MEDIA/"atlases-and-uv.png")


if __name__=="__main__":
    main()

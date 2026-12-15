"""Audit the new export using the comparison rig's GLB reader."""

from pathlib import Path
import sys
from PIL import Image, ImageDraw

here = Path(__file__).resolve().parent
sys.path.insert(0, str(here.parent / "salt"))
from check_exports import MODELS, read_glb, values, rig_names

old, _ = read_glb(MODELS / "Ren.glb")
doc, data = read_glb(MODELS / "RenV2.glb")
assert len(doc["skins"]) == 1
assert set(rig_names(old)) | {
    "Wrist.L",
    "Wrist.R",
    "Spine",
    "Neck",
    "Clavicle.L",
    "Clavicle.R",
    "Toe.L",
    "Toe.R",
} == set(rig_names(doc))
assert {a["name"] for a in old["animations"]} | {"SitDown"} == {a["name"] for a in doc["animations"]}
atlas = Image.open(here / "RenV2.png").convert("RGB")
sheet = Image.new("RGB", (1024, 512))
sheet.paste(atlas)
sheet.paste(Image.blend(atlas, Image.new("RGB", atlas.size, "black"), 0.7), (512, 0))
lines = ImageDraw.Draw(sheet)
tri = 0
for mesh in doc["meshes"]:
    for prim in mesh["primitives"]:
        attrs = prim["attributes"]
        uv = values(doc, data, attrs["TEXCOORD_0"])
        assert all(0 <= u <= 1 and 0 <= t <= 1 for u, t in uv), mesh["name"]
        assert all(abs(sum(w) - 1) < 0.001 for w in values(doc, data, attrs["WEIGHTS_0"]))
        idx = values(doc, data, prim["indices"])
        tri += len(idx) // 3
        for offset in range(0, len(idx), 3):
            pts = [(512 + uv[i][0] * 511, uv[i][1] * 511) for i, in idx[offset : offset + 3]]
            lines.line(pts + pts[:1], fill="#d1bb89")
print(tri, len(doc["meshes"]), len(rig_names(doc)), len(doc["animations"]))
sheet.save(here.parents[2] / "docs/media/foundation/uv.png")

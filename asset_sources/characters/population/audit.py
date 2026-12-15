"""Check the part bank against the approved V2 rest skin, including reduced cuts."""
from pathlib import Path
import sys
from math import isfinite

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "salt"))
from check_exports import MODELS, read_glb, values, rig_names

base, source = read_glb(MODELS / "RenV2.glb")
bank, blob = read_glb(MODELS.parent / "people/Fittings.glb")
assert len(bank["skins"]) == 1
assert rig_names(bank) == rig_names(base)
assert values(bank, blob, bank["skins"][0]["inverseBindMatrices"]) == values(
    base, source, base["skins"][0]["inverseBindMatrices"]
)
counts = {}
for node in bank["nodes"]:
    if "mesh" not in node:
        continue
    name = node["name"]
    assert node["skin"] == 0 and name not in counts
    primitive, = bank["meshes"][node["mesh"]]["primitives"]
    attributes = primitive["attributes"]
    def read(key):
        return values(bank, blob, attributes[key])
    assert all(0 <= u <= 1 and 0 <= v <= 1 for u, v in read("TEXCOORD_0")), name
    assert all(isfinite(x) for xyz in read("POSITION") for x in xyz), name
    assert all(abs(sum(w)-1) < .001 for w in read("WEIGHTS_0")), name
    assert all(max(j) < 21 for j in read("JOINTS_0")), name
    counts[name] = bank["accessors"][primitive["indices"]]["count"] // 3
for key in counts:
    if "Level" not in key:
        assert counts[key] >= counts[key+"Level1"] >= counts[key+"Level2"] > 0, key
print(len(counts), "skinned parts checked")

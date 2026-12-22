"""Check the part bank against the approved V2 rest skin, including reduced cuts."""

from pathlib import Path
import struct
import sys
from math import isfinite

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "salt"))
from check_exports import MODELS, read_glb, values, rig_names

base, source = read_glb(MODELS / "RenV2.glb")


def audit(filename):
    bank, blob = read_glb(MODELS.parent / "people" / filename)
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
        (primitive,) = bank["meshes"][node["mesh"]]["primitives"]
        attributes = primitive["attributes"]

        def read(key):
            return values(bank, blob, attributes[key])

        assert all(0 <= u <= 1 and 0 <= v <= 1 for u, v in read("TEXCOORD_0")), name
        assert all(isfinite(x) for xyz in read("POSITION") for x in xyz), name
        assert all(abs(sum(w) - 1) < 0.001 for w in read("WEIGHTS_0")), name
        assert all(max(j) < 21 for j in read("JOINTS_0")), name
        if name.startswith(("HandLBase", "HandRBase")) and (
            "Level" not in name or filename == "Mira.glb"
        ):
            names = ["Grip", "Cradle"] if filename == "Mira.glb" else ["Grip"]
            assert bank["meshes"][node["mesh"]]["extras"]["targetNames"] == names
            assert len(primitive["targets"]) == len(names)
            for target in primitive["targets"]:
                index = target["POSITION"]
                field = bank["accessors"][index]
                assert field["count"] == len(read("POSITION"))
                assert field["type"] == "VEC3" and field["componentType"] == 5126
                if "sparse" in field:
                    sparse = field["sparse"]
                    entries = sparse["values"]
                    view = bank["bufferViews"][entries["bufferView"]]
                    start = view.get("byteOffset", 0) + entries.get("byteOffset", 0)
                    delta = list(struct.iter_unpack("<3f", blob[start : start + 12 * sparse["count"]]))
                else:
                    delta = values(bank, blob, index)
                assert all(isfinite(x) for v in delta for x in v)
                assert any(abs(x) > 0.001 for v in delta for x in v)
        counts[name] = bank["accessors"][primitive["indices"]]["count"] // 3
    for key in counts:
        if "Level" not in key:
            assert counts[key] >= counts[key + "Level1"] >= counts[key + "Level2"] > 0, key
    print(filename, len(counts), "skinned parts checked")
    return set(counts)


shared = audit("Fittings.glb")
mira = audit("Mira.glb")
assert mira < shared, mira - shared
assert mira == {
    key + level
    for level in ("", "Level1", "Level2")
    for key in (
        "Heart",
        "HandLBase",
        "HandRBase",
        "EyesBase",
        "Bob",
        "Bangs",
        "WillowRibKnit",
        "WillowSleeveL",
        "WillowSleeveR",
        "WillowTrousersAndBoots",
        "WillowWaist",
        "WillowDockJacket",
        "WillowFacings",
    )
}

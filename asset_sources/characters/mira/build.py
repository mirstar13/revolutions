"""Blender 4.3.2, starting from the shared, read-only Fittings.blend."""

import bpy
import subprocess
import sys
import tempfile
from pathlib import Path
from math import sin, cos, exp, tau

here = Path(__file__).resolve().parent
sys.path.insert(0, str(here.parent / "salt"))
from residents import Panel, joint, OUT
sys.path.insert(0, str(here))
from hands import build_hand

source = {o.name: o for o in bpy.context.scene.objects if o.type == "MESH"}
rig = source["Heart"].parent
material = source["Heart"].data.materials[0]
parts = []


# Preserve Sculta's Z-up section loops and quads for tailoring and weighting.
def patterns():
    forms = {}
    offset = 1
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "cut.obj"
        subprocess.run(
            ["sculta", "eval", "--strict", "--scene", "--out", path, here / "dock.sculta"], check=True
        )
        for line in path.read_text().splitlines():
            op, *args = line.split()
            if op == "o":
                start = offset
                vertices, faces = forms[args[0]] = [], []
            elif op == "v":
                vertices.append(tuple(map(float, args)))
                offset += 1
            elif op == "f":
                faces.append([int(i) - start for i in args])
    return forms


forms = patterns()
canvas = (0, 256, 128, 128)
knit = (128, 256, 128, 128)


def uv(tile, u, v):
    x, y, w, h = tile
    return ((x + 2 + u * (w - 4)) / 512, 1 - (y + 2 + v * (h - 4)) / 512)


def panel(name):
    return Panel(name, rig, material)


def finish(p):
    ob = p.finish()
    parts.append(ob)
    return ob


def apply(ob, mod):
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_move_up(modifier=mod.name)
    bpy.ops.object.modifier_apply(modifier=mod.name)


def cut(name):
    ob = source.pop(name)
    parts.append(ob)
    return ob


def clamp(t):
    return max(0, min(1, t))


def chest(z):
    if z < 1.132:
        return joint(z, 1.076, 0.112, "Hips", "Spine")
    return joint(z, 1.188, 0.112, "Spine", "Chest")


def jacket():
    p = panel("WillowDockJacket")
    verts, faces = forms["dock"]
    for i, (x, y, z) in enumerate(verts):
        a = i % 32 * tau / 32
        # The opening widens over the sternum. Draw in under the blades.
        if i % 32 in (7, 9):
            x = (8 - i % 32) * (0.030 + 0.042 * clamp((z - 1.29) / 0.17))
            y += 0.003
        elif i % 32 in (6, 10):
            x = (8 - i % 32) * max(0.036, abs(x) * 0.5)
            y += 0.005
        ripple = (0.002 + 0.009 * exp(-(((z - 1.055) / 0.052) ** 2))) * sin(a * 5 + z * 38)
        x += ripple * cos(a)
        y += ripple * sin(a) - 0.009 * exp(
            -(((abs(x) - 0.087) / 0.046) ** 2) - ((z - 1.35) / 0.09) ** 2
        ) * max(0, -sin(a))
        p.points.append((x, y, z + ripple * 0.62))
        side = ".L" if x < 0 else ".R"
        w = clamp((abs(x) - 0.105) / 0.094) * clamp((z - 1.31) / 0.08)
        p.weights.append({"Chest": 1 - w, "Clavicle" + side: w} if w else chest(z))
    for f in faces:
        if len(f) != 4 or f[0] % 32 in (7, 8):
            continue
        p.faces.append(f)
        back = f[0] % 32 >= 16
        tile = (240 * back, 0, 240, 256)
        p.uv.append(
            [uv(tile, (f[0] % 16 + (j in (1, 2))) / 16, (1.47 - verts[i][2]) / 0.50) for j, i in enumerate(f)]
        )
    tailor(p)
    ob = finish(p)
    mod = ob.modifiers.new("Folded hem", "SOLIDIFY")
    mod.thickness = 0.006
    apply(ob, mod)


def sleeve(s, side):
    p = panel("WillowSleeve" + side[-1])
    for name, tile in [("sleeve", (256 if s < 0 else 384, 256, 128, 256)), ("rib", knit)]:
        verts, faces = forms[name]
        start = len(p.points)
        for i, (x, y, z) in enumerate(verts):
            a = i % 16 * tau / 16
            fold = exp(-(((z - 1.132) / 0.06) ** 2)) + 0.55 * exp(-(((z - 1.015) / 0.032) ** 2))
            ridge = 0.0065 * fold * sin(a * 3 + z * 52 + s)
            ridge += .004 * exp(-((z-1.27)/.057)**2) * sin(4*a+64*z)
            x -= .010*exp(-((z-1.154)/.132)**2)
            p.points.append(
                (s * (x + ridge * cos(a)), y + ridge * sin(a), z + fold * (0.012 * cos(a + 0.4) + ridge))
            )
            w = clamp((z - 1.287) / 0.113) * clamp((0.278 - x) / 0.115)
            if w:
                weights = {"UpperArm" + side: 1 - w, "Clavicle" + side: w * 0.76, "Chest": w * 0.24}
            else:
                weights = joint(z, 1.135, 0.119, "Forearm" + side, "UpperArm" + side)
            p.weights.append(weights)
        for f in faces:
            seam = (f[0] + 8) % 16
            u = [seam / 16, (seam + 1) / 16, (seam + 1) / 16, seam / 16] if len(f) == 4 else [0.5] * len(f)
            if s < 0:
                f = f[::-1]
                u.reverse()
            p.faces.append([start + i for i in f])
            p.uv.append(
                [
                    uv(tile, t, (verts[-1][2] - verts[i][2]) / (verts[-1][2] - verts[0][2]))
                    for t, i in zip(u, f)
                ]
            )
    finish(p)


def swatch(n):
    return (5 + 40 * n, 396, 28, 30)


def ribbon(p, rows, tile, s=1, bind=chest):
    """Two rails, bottom to top, on the outside of the garment."""
    base = len(p.points)
    for row in rows:
        for x, y, z in row:
            p.points.append((s * x, y, z))
            p.weights.append(bind(z))
    for j in range(len(rows) - 1):
        ids = [2 * j, 2 * j + 2, 2 * j + 3, 2 * j + 1]
        if s < 0:
            ids.reverse()
        p.faces.append([base + i for i in ids])
        p.uv.append([uv(tile, i % 2, 1 - (i // 2) / (len(rows) - 1)) for i in ids])


def tailor(dock):
    p = panel("WillowFacings")
    # Keep the open zip on the actual cut edge through the spine blend.
    for s in (-1, 1):
        edge = [dock.points[i * 32 + 8 - s] for i in range(14)]
        for a, b, col, lift in [
            (-0.004, 0.012, 0, 0.005),
            (-0.003, 0.002, 2, 0.007),
            (0.009, 0.011, 1, 0.007),
        ]:
            ribbon(p, [[(abs(x) + t, y + lift, z) for t in (a, b)] for x, y, z in edge], swatch(col), s)
        ribbon(
            p,
            [
                [(0.044, 0.168, 1.294), (0.056, 0.172, 1.307)],
                [(0.052, 0.182, 1.34), (0.114, 0.141, 1.368)],
                [(0.066, 0.133, 1.41), (0.135, 0.095, 1.417)],
                [(0.077, 0.098, 1.467), (0.126, 0.082, 1.446)],
            ],
            canvas,
            s,
        )
        # Contents drag the left mouth down and away from the seam.
        sag = .017 if s < 0 else 0
        ribbon(
            p,
            [
                [(0.059, 0.145, 1.035), (0.149, 0.095, 1.060)],
                [(0.058, 0.125+sag*.72, 1.104-sag), (0.131, 0.072+sag*.52, 1.137-sag*.48)],
                [(0.058, 0.127+sag*.65, 1.146-sag), (0.137, 0.075+sag*.5, 1.184-sag*.52)],
            ],
            canvas,
            s,
        )
        ribbon(
            p,
            [[(0.055, 0.134+sag, 1.122-sag), (0.138, 0.078+sag*.66, 1.151-sag*.52)], [(0.052, 0.132+sag*.54, 1.151-sag), (0.142, 0.076+sag*.44, 1.187-sag*.52)]],
            canvas,
            s,
        )
    # One continuous raised band, with a folded edge behind the neck.
    start = len(p.points)
    for z, w, d in [(1.422, 0.129, 0.113), (1.468, 0.108, 0.096), (1.490, 0.101, 0.092)]:
        for i in range(-11, 12):
            a = i * 0.207
            p.points.append((w * sin(a), -d * cos(a), z - 0.013 * (abs(i) / 11) ** 3))
            p.weights.append({"Chest": 1})
    for row in range(2):
        for j in range(22):
            p.faces.append([start + row * 23 + j + k for k in (0, 1, 24, 23)])
            p.uv.append(
                [uv(canvas, (j + x) / 22, 1 - (row + y) / 2) for x, y in [(0, 0), (1, 0), (1, 1), (0, 1)]]
            )
    ribbon(
        p,
        [[(-0.033, 0.159, 0.979), (-0.015, 0.159, 0.979)], [(-0.034, 0.159, 1.014), (-0.016, 0.159, 1.014)]],
        swatch(4),
    )
    # Pencil welt under the right lapel.
    ribbon(
        p,
        [[(-0.148, 0.111, 1.284), (-0.079, 0.163, 1.281)], [(-0.148, 0.116, 1.303), (-0.079, 0.169, 1.3)]],
        canvas,
    )
    ob = finish(p)
    mod = ob.modifiers.new("Turned cloth", "SOLIDIFY")
    mod.thickness = 0.004
    apply(ob, mod)


def lower():
    # Keep the pelvis inside the waistband, narrow the calf below the knee.
    for v in cut("WillowTrousersAndBoots").data.vertices:
        x, y, z = v.co
        tuck = clamp((z - 0.895) / 0.095)
        v.co.x *= 1 - 0.14 * tuck
        v.co.y *= 1 - 0.19 * tuck
        taper = 0.14 * exp(-(((z - 0.30) / 0.18) ** 2)) + 0.052 * exp(-(((z - 0.675) / 0.14) ** 2))
        v.co.x -= (x - (0.111 if x > 0 else -0.111)) * taper
        v.co.y *= 1 - taper
        # Cloth stacks against the leather shaft. Offset each knee fold.
        leg = 1 if x > 0 else -1
        break_line = .218 + .14*y + .005*leg
        crease = .16*exp(-((z-break_line)/.033)**2) - .055*exp(-((z-.277)/.023)**2)
        crease += .084*exp(-((z-.49)/.065)**2)*sin(107*z+leg+x*21)
        v.co.x += (x-.111*leg)*crease
        v.co.y += y*crease
        v.co.z -= .016*exp(-((z-.202)/.055)**2)
    for v in cut("WillowWaist").data.vertices:
        v.co.x *= 0.964
        v.co.y *= 0.925
    knit = cut("WillowRibKnit")
    for v in knit.data.vertices:
        x, y, z = v.co
        if z < 1.445:
            # The shirt must follow the reaching clavicle under the yoke.
            shoulder = clamp((z-1.27)/.10) * clamp((abs(x)-.06)/.09)
            v.co.x *= .925 - .18*shoulder
            v.co.y *= .949 - .16*shoulder
            if shoulder:
                side = ".L" if x < 0 else ".R"
                bone = "Clavicle" + side
                group = knit.vertex_groups.get(bone) or knit.vertex_groups.new(name=bone)
                group.add([v.index], shoulder*.82, "REPLACE")
                knit.vertex_groups["Chest"].add([v.index], 1-shoulder*.82, "REPLACE")


def bob():
    p = panel("Bob")
    hair = (192, 288, 192, 180)
    for name, n in [("crown", 32), ("nape", 28)]:
        start = len(p.points)
        verts, faces = forms[name]
        for i, (x, y, z) in enumerate(verts):
            a = tau * i / n
            if name == "crown":
                z += clamp((1.70 - z) / 0.1) * max(0, sin(a)) ** 2 * (0.079 - 0.015 * cos(a))
                x += 0.003 * sin(4 * a)
            else:
                z += clamp((1.625 - z) / 0.115) * (0.008 * sin(3 * a) + 0.014 * (-sin(a)))
            p.points.append((x, y, z))
            p.weights.append({"Head": 1})
        for f in faces:
            if len(f) != 4 or (name == "nape" and 2 <= f[0] % n < 12):
                continue
            p.faces.append([start + i for i in f])
            p.uv.append(
                [
                    uv(hair, (f[0] % n + (j in (1, 2))) / n, clamp((1.76 - p.points[start + i][2]) / 0.28))
                    for j, i in enumerate(f)
                ]
            )
    # Broad locks, turning inward beneath the jaw and overlapping at the back.
    for s in (-1, 1):
        for j in range(7):
            a = 0.91 + j * 0.36
            length = 1.5 + 0.018 * cos(a) + 0.008 * sin(j * 4 + s) + 0.011 * s
            rows = []
            for z, w, d, t in [
                (length, 0.16, 0.22, -0.08),
                (length + 0.026, 0.85, 0.77, -0.04),
                (1.593, 1, 1, 0),
                (1.66, 1, 0.96, 0.08),
                (1.702, 0.87, 0.75, 0.12),
                (1.733, 0.34, 0.29, 0.11),
            ]:
                x = s * ((0.082 if z < 1.69 else (0.070 if z < 1.72 else 0.043)) * sin(a + t))
                y = 0.009 + (0.104 if z < 1.69 else (0.088 if z < 1.72 else 0.064)) * cos(a + t)
                if z < 1.56:
                    y += 0.007
                    x *= 0.94
                if s > 0 and j < 2:
                    y -= 0.035 * clamp((1.66 - z) / 0.067)
                    z += 0.032 * clamp((1.59 - z) / 0.07)
                rows.append((z, (0.013 + 0.011 * abs(cos(a))) * w, (0.014 + 0.012 * sin(a)) * d, x, y))
            p.shell(rows, "Head", (194 + j * 17, 291, 70, 169), 8)
    # A tucked ear, a thin temple lock and two offset tufts at the nape.
    for x, y, z, lean, drift, width in [
        (.076,.040,1.572,.010,.007,.008), (.064,.066,1.545,.007,.004,.006),
        (-.084,.030,1.537,.005,-.014,.009), (-.078,.047,1.512,-.003,-.020,.006),
        (-.044,-.087,1.471,-.020,.013,.012), (.033,-.086,1.493,.021,.003,.014),
        (.065,-.063,1.522,.012,.003,.010)
    ]:
        p.shell([(z,.002,.001,x,y), (z+.023,width*.66,.006,x+lean*.5,y+drift*.25),
                 (z+.062,width,.009,x+lean,y+drift), (1.667,.006,.008,x+lean*.64,y+drift*.56)],
                "Head",(252,303,55,140),8)
    finish(p)
    p = panel("Bangs")
    # Offset part. Sweep across the brow in overlapping wedges.
    for j, (x, z, y, w, bend) in enumerate(
        [
            (0.073, 1.609, 0.071, 0.009, 0.001),
            (0.073, 1.646, 0.088, 0.015, -0.008),
            (0.054, 1.656, 0.111, 0.019, -0.02),
            (0.034, 1.681, 0.123, 0.017, -0.014),
            (-0.069, 1.557, 0.09, 0.014, -0.011),
            (-0.079, 1.609, 0.086, 0.013, 0.001),
            (-0.063, 1.633, 0.11, 0.016, 0.018),
            (-0.052, 1.642, 0.113, 0.020, 0.027),
            (-0.033, 1.65, 0.123, 0.021, 0.041),
            (-0.012, 1.662, 0.123, 0.017, 0.033),
        ]
    ):
        p.shell(
            [
                (z, 0.002, 0.001, x, y),
                (z + (1.708 - z) * 0.37, w * 0.66, 0.008, x + bend * 0.23, y + 0.004),
                (z + (1.717 - z) * 0.74, w, 0.014, x + bend * 0.75, y - 0.005),
                (1.727 - 0.009 * (abs(x) / 0.08), w * 0.98, 0.017, (x + bend) * 0.91, y - 0.022),
                (1.745 - 0.012 * (abs(x) / 0.08), w * 0.65, 0.014, (x + bend) * 0.58, y * 0.42),
            ],
            "Head",
            (195 + (j % 6) * 17, 291, 79, 172),
            8,
        )
    finish(p)


def complexion(n):
    return (3 + 24 * n, 317, 15, 20)


def features():
    face = cut("Heart")
    for v in face.data.vertices:
        x, y, z = v.co

        def plane(cx, cz, rx, rz):
            return exp(-(((abs(x) - cx) / rx) ** 2) - ((z - cz) / rz) ** 2) * clamp((y - 0.062) / 0.035)

        # Bridge, tip, brow, cheek bones and submalar hollow.
        v.co.y += 0.006 * plane(0, 1.59, 0.013, 0.021) + 0.002 * plane(0.028, 1.651, 0.026, 0.009)
        v.co.y += 0.004 * plane(0.044, 1.61, 0.021, 0.018) - 0.003 * plane(0.045, 1.574, 0.022, 0.021)
        v.co.x *= 1 + 0.044 * plane(0.046, 1.61, 0.024, 0.021) - 0.03 * plane(0.039, 1.55, 0.024, 0.025)
    # Skin tone at the jaw and temples instead of the old sideburn island.
    layer = face.data.uv_layers.active.data
    for f in face.data.polygons:
        if f.center.z < 1.521 or f.center.y < 0.009 or (f.center.y < 0.072 and f.center.z < 1.584):
            for i in f.loop_indices:
                x, y, z = face.data.vertices[face.data.loops[i].vertex_index].co
                layer[i].uv = uv((390, 390, 112, 114), 0.5 + x * 5, clamp((1.64 - z) / 0.19))
    eyes = panel("EyesBase")
    for s in (-1, 1):
        # Set the outer canthus back into the socket. Lid folds roll over
        # the sclera and taper at both ends, with a much thinner lower lip.
        def arc(t):
            arch = 1 - t*t
            x = .030 + .014*t
            z = 1.6315 + .0013*t
            y = .109 - .0028*t + .0059*arch
            top = z + .00265*arch*(1-.19*t)
            low = z - .00325*arch*(1+.10*t)
            return [
                (x,y-.003,low-.0020*arch),
                (x,y+.0003,low-.00052*arch),
                (x,y,low),
                (x,y+.0006,top),
                (x,y+.0010,top+.0010*arch),
                (x,y,top+.0028*arch),
                (x,y-.002,top+.0042*arch),
            ]

        for j in range(12):
            left, right = arc(j/6-1), arc((j+1)/6-1)
            for k, colour in enumerate([1, 6, None, 7, 8, 0]):
                start = len(eyes.points)
                pts = [left[k], left[k+1], right[k+1], right[k]]
                if s < 0:
                    pts.reverse()
                for x,y,z in pts:
                    eyes.points.append((s*x,y,z))
                    eyes.weights.append({"Head": 1})
                eyes.faces.append(list(range(start,start+4)))
                eyes.uv.append([
                    uv((0,260,116,44), .5 + s*(x-.0296)*32, .5-(z-1.6322)*80)
                    if colour is None else uv((0,345+(colour-6)*11,116,10), (x-.016)/.028, .5)
                    if colour >= 6 else uv(complexion(colour),.5,.5)
                    for x,y,z in pts
                ])
        # Auricle with a recessed inner plane at the temple.
        eyes.shell(
            [
                (1.57, 0.004, 0.006, s * 0.070, 0.035),
                (1.581, 0.009, 0.012, s * 0.074, 0.033),
                (1.613, 0.010, 0.017, s * 0.077, 0.026),
                (1.628, 0.006, 0.011, s * 0.075, 0.023),
            ],
            "Head",
            (291, 96, 39, 43),
            10,
        )
    finish(eyes)


lower()
for ob in list(source.values()):
    if ob.name in (
        "HandLBase",
        "HandRBase",
        "EyesBase",
        "Bob",
        "Bangs",
        "WillowSleeveL",
        "WillowSleeveR",
        "WillowDockJacket",
        "WillowFacings",
    ):
        bpy.data.objects.remove(source.pop(ob.name), do_unlink=True)
features()
bob()
jacket()
for sign, side in [(-1, ".L"), (1, ".R")]:
    sleeve(sign, side)
    for level, suffix in enumerate(["", "Level1", "Level2"]):
        hand = panel("Hand" + side[-1] + "Base" + suffix)
        build_hand(hand, forms["palm"][0], side, level, uv)
for ob in source.values():
    bpy.data.objects.remove(ob, do_unlink=True)

for ob in parts:
    for level, ratio in [(1, 0.48), (2, 0.23)]:
        low = ob.copy()
        low.data = ob.data.copy()
        bpy.context.scene.collection.objects.link(low)
        low.name = ob.name + "Level" + str(level)
        mod = low.modifiers.new("Reduce", "DECIMATE")
        mod.ratio = (0.71 if level == 1 else 0.39) if ob.name == "WillowFacings" else ratio
        if ob.name == "WillowWaist":
            mod.ratio = 0.96 if level == 1 else 0.91
        if ob.name in ("Bob", "Bangs", "Heart"):
            mod.ratio = 0.33 if level == 1 else 0.12
        if ob.name == "Bob" and level == 2:
            mod.ratio = 0.19
        apply(low, mod)
for ob in rig.children:
    if ob.type == "MESH":
        ob.data.materials.clear()
        assert len(ob.data.polygons) and not ob.data.validate(), ob.name
bpy.ops.export_scene.gltf(
    filepath=str(OUT.parent / "people/Mira.glb"), export_animations=False, export_materials="NONE"
)

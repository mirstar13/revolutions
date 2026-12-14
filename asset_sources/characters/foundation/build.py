from pathlib import Path
import sys

here = Path(__file__).resolve().parent
sys.path.insert(0, str(here))
from base import v, groups, np, arm
import bpy
from mathutils import Vector
from math import sin, cos, tau, pi, exp, degrees, atan2

out = here.parents[2] / "docs/media/foundation"
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene


def obj(name, verts, faces):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    ob = bpy.data.objects.new(name, mesh)
    sc.collection.objects.link(ob)
    return ob


def part(name, faces, verts=v):
    used = sorted(set(i for f in faces for i in f))
    idx = {i: k for k, i in enumerate(used)}
    ob = obj(name, verts[used].tolist(), [[idx[i] for i in reversed(f)] for f in faces])
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob, used


def render(label, views, height=0.88, width=0.86, pixels=320, h=710, y=0):
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 14
    sc.cycles.use_denoising = False
    sc.render.resolution_x = pixels
    sc.render.resolution_y = h
    sc.world = bpy.data.worlds.new("Studio")
    sc.world.color = (0.28, 0.30, 0.32)
    bpy.ops.object.camera_add()
    cam = sc.camera = bpy.context.object
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = width * max(1, h / pixels)
    lights = []
    for a in views:
        for l in lights:
            bpy.data.objects.remove(l, do_unlink=True)
        lights = []
        center = Vector((0, y, height))

        def place(ob, x, y, z):
            ob.location = center + Vector((x * cos(a) + y * sin(a), y * cos(a) - x * sin(a), z))
            ob.rotation_euler = (center - ob.location).to_track_quat("-Z", "Y").to_euler()

        place(cam, 0, 4, 0.09)
        for x, d, z, power in [(2, 2, 3, 290), (-1, -2, 2, 170), (-2, 3, 1, 25)]:
            bpy.ops.object.light_add(type="AREA")
            lamp = bpy.context.object
            lights.append(lamp)
            lamp.data.energy = power
            lamp.data.size = 2
            place(lamp, x, d, z)
        sc.render.filepath = str(out / f"{label}{round(degrees(a))}.png")
        bpy.ops.render.render(write_still=True)
    for l in lights + [cam]:
        bpy.data.objects.remove(l, do_unlink=True)


def clay():
    # Smooth pelvic shell from the garment cage, omit covered anatomy.
    def keep(f):
        x, y, z = v[f].mean(0)
        return z > 1.01 or z < 0.715 or min(arm[f]) > 0.2

    body, _ = part(
        "Form", [f for f in groups["body"] if keep(f)] + groups["helper-l-eye"] + groups["helper-r-eye"]
    )
    shell, _ = part(
        "Modesty",
        [
            f
            for f in groups["helper-tights"]
            if 0.65 < v[f, 2].mean() < 1.045 and abs(v[f, 0].mean()) < 0.212
        ],
    )
    clay_mat = bpy.data.materials.new("Stone")
    clay_mat.diffuse_color = (0.36, 0.34, 0.31, 1)
    for ob in (body, shell):
        ob.data.materials.append(clay_mat)
    render("base", [0, pi / 2, pi, pi / 4])
    bpy.ops.wm.save_as_mainfile(filepath=str(here / "Form.blend"), compress=True)


if "clay" in sys.argv:
    clay()

sys.path.insert(0, str(here.parent / "salt"))
import residents as old
import workwear


def textile():
    m = workwear.material("Salt canvas", (0.42, 0.3, 0.2))
    t = m.node_tree.nodes.new("ShaderNodeTexImage")
    t.image = bpy.data.images.load(str(here / "RenV2.png"))
    t.image.pack()
    t.interpolation = "Closest"
    m.node_tree.links.new(t.outputs["Color"], m.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    return m


def map_uv(ob, fn):
    mesh = ob.data
    mesh.materials.append(mat)
    layer = mesh.uv_layers.new(name="Cut")
    for p in mesh.polygons:
        for i in p.loop_indices:
            u, t = fn(*mesh.vertices[mesh.loops[i].vertex_index].co, p.center)
            layer.data[i].uv = (u / 512, 1 - t / 512)


def portrait(x, y, z, c):
    h = np.interp(
        z, [1.49, 1.518, 1.561, 1.582, 1.593, 1.63, 1.647, 1.707], [432, 374, 307, 271, 251, 198, 177, 73]
    )
    if c.z < 1.522 or c.y < -0.008 or (c.y < 0.044 and c.z < 1.579):
        return 52 + x * 257, 433 - (z - 1.48) * 122
    if c.y < 0.069 or abs(c.x) > 0.064:
        return np.clip(312 + (y - 0.025) * 830, 291, 368), np.clip(h * 0.49 + 4, 52, 174)
    return 126 - 810 * x, h * 0.5


def skin(ob, fn):
    for i, vert in enumerate(ob.data.vertices):
        for name, w in fn(*vert.co).items():
            if w <= 0:
                continue
            g = ob.vertex_groups.get(name) or ob.vertex_groups.new(name=name)
            g.add([i], w, "REPLACE")
    ob.parent = rig
    ob.modifiers.new("Deform", "ARMATURE").object = rig


def face():
    for i in np.unique(groups["body"]):
        x, y, z = v[i]
        if y > 0.086 and 1.63 < z < 1.65:
            v[i, 2] -= 0.0032 * exp(-(((abs(x) - 0.03) / 0.017) ** 4) - ((z - 1.637) / 0.006) ** 2)
    head, _ = part(
        "FaceAndHair", [f for f in groups["body"] if min(v[f, 2]) > 1.449 and max(abs(v[f, 0])) < 0.078]
    )
    map_uv(head, portrait)
    skin(head, lambda x, y, z: old.joint(z, 1.535, 0.06, "Neck", "Head"))
    eye, _ = part("Eyes", groups["helper-l-eye"] + groups["helper-r-eye"])
    map_uv(eye, lambda x, y, z, c: (468 + (abs(x) - 0.03) * 1600, 88 - (z - 1.633) * 1600))
    skin(eye, lambda *p: {"Head": 1})
    locks = old.Panel("Crop", rig, mat)
    hair = (384, 256, 128, 128)
    locks.shell(
        [
            (1.636, 0.078, 0.061, 0, -0.009),
            (1.669, 0.082, 0.107, 0, 0.017),
            (1.708, 0.076, 0.102, 0, 0.018),
            (1.742, 0.054, 0.072, 0, 0.021),
            (1.756, 0.022, 0.035, 0, 0.025),
        ],
        "Head",
        hair,
        28,
    )
    for i, (x, y, z) in enumerate(locks.points[:28]):
        a = tau * i / 28 - pi
        locks.points[i] = (x, y + 0.045 * max(0, cos(a)), z + 0.054 * cos(a) + 0.008 * sin(4 * a))

    def lock(path, r):
        rows = [(z, r * w, r * w * 0.84, x, y) for (x, y, z), w in zip(path, [0.07, 0.71, 1, 0.6])]
        locks.shell(rows, "Head", hair, 7)

    for i in range(-4, 5):
        x = i * 0.015
        z = 1.682 - 0.012 * sin(i * 1.6) - 0.019 * (i == 1) + 0.003 * i
        y = 0.129 - 0.035 * (i / 4) ** 2
        lock(
            [
                (x + 0.009 * sin(i + 1), y, z),
                (x - 0.002, y + 0.004, z + 0.026),
                (x - 0.016, y - 0.017, 1.737 - abs(i) * 0.005 + 0.006 * sin(i * 4)),
                (x - 0.005, 0.052, 1.758 - abs(i) * 0.005 + 0.003 * cos(i * 2)),
            ],
            0.021 + 0.005 * sin(4 * i),
        )
    for s in (-1, 1):
        for i in range(7):
            y = 0.059 - 0.021 * i
            x = s * (0.077 - 0.002 * (i - 2) ** 2)
            z = 1.606 + 0.031 * sin(i * 0.88)
            lock(
                [
                    (x, y, z),
                    (x * 1.04, y - 0.012, z + 0.04),
                    (x * 0.95, y - 0.009, 1.688),
                    (x * 0.73, y + 0.019, 1.724),
                ],
                0.016,
            )
    locks.finish()


if "clay" not in sys.argv:
    rig = workwear.armature()
    mat = textile()
    face()
    if "face" in sys.argv:
        render("face", [0, pi / 4, pi / 2], 1.626, 0.31, 390, 410, 0.026)

canvas, knit, denim, hair, hide, brass, boot, leather = [
    (128 * (i % 4), 256 + 128 * (i // 4), 128, 128) for i in range(8)
]


def panel(name):
    return old.Panel(name, rig, mat)


def torso(z):
    return old.joint(z, 1.126, 0.21, "Hips", "Chest")


def fold(p, start, n, amp):
    for i in range(start, len(p.points)):
        x, y, z = p.points[i]
        a = tau * (i - start) / n
        t = amp * (0.55 * sin(3 * a + z * 28) + 0.45 * sin(5 * a + z * 63))
        p.points[i] = (x - t * sin(a), y - t * cos(a), z + 0.9 * t)


def patch(p, points, bone, tile, thickness=0.006):
    # Projected facing with turned edge.
    n = len(p.points)
    for d in (0, -thickness):
        for x, y, z in points:
            p.points.append((x, y + d, z))
            p.weights.append(torso(z) if not bone else {bone: 1})
    for f in [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]:
        p.faces.append(tuple(n + i for i in f))
        x, y, w, h = tile
        p.uv.append(
            [
                ((x + 1 + u * (w - 2)) / 512, 1 - (y + 1 + v * (h - 2)) / 512)
                for u, v in [(0, 1), (0, 0), (1, 0), (1, 1)]
            ]
        )


def front(p, x1, x2, z1, z2, y1, y2, tile, dy=0):
    pts = [(x1, y1, z1), (x1, y1, z2), (x2, y2, z2 + dy), (x2, y2, z1 + dy)]
    if x1 > x2:
        pts.reverse()
    patch(p, pts, None, tile)


def outfit():
    k = panel("RibKnit")
    k.shell(
        [
            old.ring(z, w, d, 0, y)
            for z, w, d, y in [
                (0.978, 0.166, 0.12, 0),
                (1.04, 0.159, 0.119, 0),
                (1.18, 0.15, 0.11, 0),
                (1.335, 0.178, 0.128, 0.012),
                (1.40, 0.17, 0.114, 0.008),
                (1.459, 0.099, 0.085, 0.007),
                (1.478, 0.073, 0.072, 0.012),
            ]
        ],
        None,
        knit,
        24,
        knit,
        weights=torso,
    )
    k.shell(
        [
            (1.448, 0.086, 0.089, 0, 0.009),
            (1.469, 0.081, 0.082, 0, 0.009),
            (1.496, 0.076, 0.083, 0, 0.004),
        ],
        "Chest",
        knit,
        24,
    )
    k.finish()
    p = panel("DockJacket")
    rows = [
        (0.989, 0.188, 0.139, 0, 0),
        (1.023, 0.187, 0.136, 0, 0),
        (1.035, 0.18, 0.13, 0, 0),
        (1.062, 0.194, 0.146, 0, 0),
        (1.132, 0.18, 0.128, 0, 0.002),
        (1.203, 0.184, 0.131, 0, 0.004),
        (1.265, 0.193, 0.145, 0, 0.009),
        (1.343, 0.206, 0.151, 0, 0.008),
        (1.386, 0.216, 0.139, 0, 0.004),
        (1.421, 0.207, 0.12, 0, 0),
        (1.451, 0.165, 0.099, 0, 0),
        (1.469, 0.099, 0.09, 0, 0.004),
    ]
    p.shell(rows, None, canvas, 32, canvas, weights=torso)
    fold(p, 64, 32, 0.006)
    for i in reversed(range(len(p.faces))):
        if i >= 32 * (len(rows) - 1) or i % 32 in (15, 16):
            del p.faces[i], p.uv[i]
    for i, (z, w, d, x, y) in enumerate(rows):
        for s in (-1, 1):

            gap = 0.041 + 0.026 * max(0, (z - 1.3) / 0.17)
            p.points[32 * i + 16 + s] = (gap * s, d + y, z)
            p.points[32 * i + 16 + 2 * s] = (s * max(gap + 0.02, w * 0.39), d * 0.952 + y, z)

    coat = p.finish()
    thick = coat.modifiers.new("Turned edges", "SOLIDIFY")
    thick.thickness = 0.008
    bpy.context.view_layer.objects.active = coat
    bpy.ops.object.modifier_move_up(modifier=thick.name)
    bpy.ops.object.modifier_apply(modifier=thick.name)
    p = panel("Facings")
    # Turned standing band behind the lapels.
    p.shell(
        [(1.431, 0.122, 0.109, 0, 0), (1.468, 0.108, 0.099, 0, 0), (1.489, 0.098, 0.091, 0, 0)],
        "Chest",
        canvas,
        24,
    )
    for i in reversed(range(len(p.faces))):
        if i >= 48 or 9 <= i % 24 <= 14:
            del p.faces[i], p.uv[i]
    for s in (-1, 1):
        pts = [
            (0.055 * s, 0.157, 1.311),
            (0.066 * s, 0.103, 1.464),
            (0.146 * s, 0.085, 1.441),
            (0.111 * s, 0.145, 1.403),
        ]
        patch(p, pts if s > 0 else pts[::-1], "Chest", canvas, 0.012)
        front(p, 0.066 * s, 0.153 * s, 1.056, 1.155, 0.145, 0.096, canvas, 0.026)
        front(p, 0.065 * s, 0.155 * s, 1.131, 1.158, 0.152, 0.106, canvas, 0.027)
    front(p, -0.136, -0.078, 1.303, 1.317, 0.136, 0.164, canvas)
    front(p, -0.108, -0.103, 1.28, 1.329, 0.154, 0.155, leather)
    front(p, -0.116, -0.094, 1.264, 1.298, 0.159, 0.16, brass, 0.003)
    for z, d in [(1.012, 0.143), (1.112, 0.141), (1.212, 0.148), (1.311, 0.166)]:
        front(p, 0.048, 0.062, z, z + 0.014, d, d, brass)
    p.finish()
    p = panel("Waist")
    p.shell([(0.929, 0.174, 0.132, 0, 0.006), (0.994, 0.176, 0.136, 0, 0.006)], "Hips", leather, 28)
    front(p, -0.029, 0.029, 0.938, 0.975, 0.145, 0.145, brass)
    front(p, -0.02, 0.02, 0.944, 0.969, 0.148, 0.148, leather)
    p.finish()
    for s, side in [(-1, ".L"), (1, ".R")]:
        p = panel("Sleeve" + side)

        def limb(z):
            return old.joint(z, 1.135, 0.145, "Forearm" + side, "UpperArm" + side)

        for tile, rows in [
            (knit, [(0.903, 0.041, 0.045, 0.268, 0.009), (0.962, 0.045, 0.046, 0.265, 0.008)]),
            (
                canvas,
                [
                    (0.943, 0.053, 0.054, 0.265, 0.008),
                    (0.981, 0.055, 0.057, 0.264, 0.006),
                    (0.985, 0.047, 0.05, 0.264, 0),
                    (1.005, 0.068, 0.071, 0.264, 0.003),
                    (1.041, 0.061, 0.071, 0.263, 0.004),
                    (1.088, 0.072, 0.075, 0.259, 0.004),
                    (1.119, 0.061, 0.071, 0.26, 0),
                    (1.146, 0.074, 0.083, 0.253, -0.009),
                    (1.167, 0.067, 0.077, 0.251, 0),
                    (1.243, 0.075, 0.089, 0.242, 0),
                    (1.326, 0.08, 0.096, 0.221, 0),
                    (1.381, 0.076, 0.099, 0.203, 0),
                    (1.42, 0.061, 0.079, 0.193, 0),
                    (1.434, 0.034, 0.05, 0.18, 0),
                ],
            ),
        ]:
            start = len(p.points)
            p.shell([(z, w, d, s * x, y) for z, w, d, x, y in rows], None, tile, 16, weights=limb)
            if tile == canvas:
                fold(p, start + 48, 16, 0.006)
        p.finish()
        hand, ids = part(
            "Hand" + side,
            [
                f
                for f in groups["body"]
                if min(arm[f]) > 0.8 and max(v[f, 2]) < 0.957 and v[f[0], 0] * s > 0
            ],
        )
        map_uv(hand, lambda x, y, z, c: (62 + 620 * y, 391 + (0.957 - z) * 507))
        skin(hand, lambda x, y, z: old.joint(z, 0.931, 0.036, "Wrist" + side, "Forearm" + side))
        hand.shape_key_add(name="Basis")
        grip = hand.shape_key_add(name="Grip")
        for q in grip.data:
            x, y, z = q.co
            bend = max(0, 0.847 - z)
            q.co.x -= s * 0.057 * sin(bend * 21)
            q.co.z += bend - 0.045 * sin(bend * 21)
    trousers()
    boots()


def trousers():
    pts = v.copy()
    for i in np.unique(groups["helper-tights"]):
        x, y, z = v[i]
        s = 1 if x > 0 else -1
        a = atan2(abs(x) - 0.11, y)
        extra = 0.019 + 0.005 * sin(z * 67 + cos(a) * 2) + 0.0025 * sin(5 * a + z * 20)
        t = np.clip((0.78 - z) / 0.22, 0, 1)
        pts[i, 0] = x + s * (t * extra * sin(a) + (1 - t) * abs(x) * 0.06)
        pts[i, 1] = y + t * extra * cos(a) + (1 - t) * 0.006
    faces = [
        f
        for f in groups["helper-tights"]
        if 0.133 < v[f, 2].mean() < 1.001 and abs(v[f, 0].mean()) < 0.214
    ]
    ob, _ = part("TrousersAndBoots", faces, pts)
    map_uv(
        ob, lambda x, y, z, c: (319 + min(59, max(-59, (abs(x) - 0.106) * 510)), 260 + (0.999 - z) * 134)
    )

    def leg(x, y, z):
        side = ".L" if x < 0 else ".R"
        if z > 0.7:
            return old.joint(z, 0.889, 0.159, "Thigh" + side, "Hips")
        return old.joint(z, 0.52, 0.155, "Shin" + side, "Thigh" + side)

    skin(ob, leg)


def boots():
    p = panel("Footwear")
    for s, side in [(-1, ".L"), (1, ".R")]:
        for tile, rows in [
            (
                leather,
                [(0.004, 0.064, 0.143, 0.062), (0.027, 0.071, 0.148, 0.062), (0.04, 0.071, 0.148, 0.062)],
            ),
            (
                boot,
                [
                    (0.034, 0.068, 0.146, 0.062),
                    (0.064, 0.066, 0.14, 0.059),
                    (0.083, 0.064, 0.127, 0.051),
                    (0.092, 0.061, 0.096, 0.023),
                    (0.13, 0.058, 0.078, 0),
                    (0.184, 0.063, 0.071, -0.004),
                ],
            ),
        ]:
            p.shell([(z, w, d, s * 0.111, y) for z, w, d, y in rows], "Foot" + side, tile, 20, tile)
    p.finish()


if "dress" in sys.argv:
    outfit()
    render("coat", [0, pi / 4, pi / 2, pi])


def bind_edges():
    for ob in rig.children:
        if ob.type != "MESH":
            continue
        for vert in ob.data.vertices:
            x, y, z = vert.co
            side = ".L" if x < 0 else ".R"
            if ob.name == "Footwear" and y > 0.12:
                names = old.joint(y, 0.157, 0.075, "Foot" + side, "Toe" + side)
            elif ob.name.startswith("Sleeve") and z > 1.323:
                names = old.joint(z, 1.409, 0.158, "UpperArm" + side, "Clavicle" + side)
            elif ob.name in ("DockJacket", "Facings", "RibKnit") and 1.02 < z < 1.244:
                names = (
                    old.joint(z, 1.076, 0.112, "Hips", "Spine")
                    if z < 1.132
                    else old.joint(z, 1.188, 0.112, "Spine", "Chest")
                )
            else:
                continue
            for g in ob.vertex_groups:
                g.remove([vert.index])
            for name, w in names.items():
                group = ob.vertex_groups.get(name) or ob.vertex_groups.new(name=name)
                group.add([vert.index], w, "REPLACE")


if "export" in sys.argv:
    import motion

    outfit()
    motion.extend(rig)
    bind_edges()
    sc.render.fps = 24
    workwear.clips(rig, motion.refine, ("SitDown",))
    bpy.context.preferences.filepaths.save_version = 0
    for track in rig.animation_data.nla_tracks:
        track.mute = True
    sc.frame_set(0)
    for b in rig.pose.bones:
        b.matrix_basis.identity()
    bpy.ops.wm.save_as_mainfile(filepath=str(here / "RenV2.blend"), compress=True)
    for track in rig.animation_data.nla_tracks:
        track.mute = False
    bpy.ops.export_scene.gltf(
        filepath=str(old.OUT / "RenV2.glb"),
        export_animation_mode="NLA_TRACKS",
        export_force_sampling=True,
    )
    if "poses" in sys.argv:
        for name, frame in [("Walk", 3), ("Carry", 6), ("Crouch", 0), ("Run", 8), ("SitDown", 24)]:
            for track in rig.animation_data.nla_tracks:
                track.mute = track.name != name
            sc.frame_set(frame)
            render(name, [pi / 3], width=1.38, pixels=510, h=705, y=0.045)

if "compare" in sys.argv:
    outfit()
    render("after", [0, pi / 3])
    for ob in list(sc.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    with bpy.data.libraries.load(str(here.parent / "salt/Ren.blend")) as (src, dst):
        dst.objects = src.objects
    for ob in dst.objects:
        sc.collection.objects.link(ob)
        if ob.type == "ARMATURE":
            ob.data.pose_position = "REST"
    render("before", [0, pi / 3])

if "wire" in sys.argv:
    outfit()
    clay_mat = bpy.data.materials.new("Slip")
    clay_mat.diffuse_color = (0.42, 0.39, 0.33, 1)
    ink = bpy.data.materials.new("Ink")
    ink.diffuse_color = (0.012, 0.013, 0.018, 1)
    for ob in rig.children:
        ob.data.materials[0] = clay_mat
        ob.data.materials.append(ink)
        wire = ob.modifiers.new("Edges", "WIREFRAME")
        wire.thickness = 0.00048 if ob.name == "FaceAndHair" else 0.0013
        wire.use_replace = False
        wire.material_offset = 1
    render("wire", [pi / 6], width=0.91, pixels=585, h=1220)
    render("loops", [pi / 4], height=1.62, width=0.31, pixels=600, h=630, y=0.02)

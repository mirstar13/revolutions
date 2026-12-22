"""Rest, stock and rim shapes. Millimetres around each wrist, +Y up, -Z forward."""

from math import cos, sin, tau
from mathutils import Vector

SKIN = (0, 384, 128, 128)


def build_hand(p, form, side, level, uv):
    s = -1 if side == ".L" else 1
    wrist = Vector((s * 0.269, 0.009, 0.932))
    shapes = {"Grip": [], "Cradle": []}

    def vertex(rest, stock, rim):
        p.points.append(wrist + Vector(rest) * .001)
        for key, point in [("Grip", stock), ("Cradle", rim)]:
            shapes[key].append(wrist + Vector(point) * .001)
        w = min(1, max(0, (rest[2] + 9) / 30))
        p.weights.append({"Wrist" + side: 1 - w, "Forearm" + side: w})

    def join(start, count, n, tile):
        for row in range(count - 1):
            for i in range(n):
                j = (i + 1) % n
                k = start + row * n
                p.faces.append([k+i, k+j, k+n+j, k+n+i])
                p.uv.append([uv(tile, u/n, 1-v/(count-1))
                             for u,v in [(i,row),(i+1,row),(i+1,row+1),(i,row+1)]])
        for end in (0, count - 1):
            ring = [start + end*n + i for i in range(n)]
            p.faces.append(ring if end else ring[::-1])
            p.uv.append([uv(tile, .5, .5)]*n)

    # Stock wrist sockets are (-59,-25,-2) and (65,-30,144).
    # At the case, brace each rear corner, fingertips under the overhanging lip.
    rows = [list(range(9)), [0,1,3,5,6,8], [0,2,5,8]][level]
    step = (1, 2, 3)[level]
    for row in rows:
        for i in range(0, 12, step):
            x, y, z = (v * 1000 for v in form[row*12+i])
            t = min(1, max(0, -z/92))
            if s < 0:
                # Palm rolls upward under the fore-end, from the left.
                a = t * 1.31
                stock = (45*t + x*cos(a) - y*sin(a), 22*t + x*sin(a) + y*cos(a), z + 31*t - y*.50*t)
            else:
                stock = (x - 22*t, y + 26*t, z + 21*t - y*.25*t)
            rim = (s*40*t + x, y-18*t, z + 39*t - s*x*.60*t)
            vertex((x, y, z), stock, rim)
    join(0, len(rows), 12//step, SKIN)

    def digit(paths, radii, thumb=False):
        start = len(p.points)
        count = (8, 6, 4)[level]
        rings = [list(range(7)), [0,1,3,4,6], [0,2,4,6]][level]
        points = []
        for path in paths:
            curve = [Vector(v) for v in path]
            # Parallel transport gives each knuckle a cross section even on tight curls.
            normal = Vector((1, 0, 0))
            loops = []
            for j in rings:
                tangent = (curve[min(j+1, 6)] - curve[max(0,j-1)]).normalized()
                normal = (normal - tangent * normal.dot(tangent)).normalized()
                minor = tangent.cross(normal)
                loops.append([curve[j] + radii[j]*(normal*cos(tau*i/count) +
                              minor*.93*sin(tau*i/count)) for i in range(count)])
            points.append(sum(loops, []))
        for rest, stock, rim in zip(*points):
            vertex(rest, stock, rim)
        join(start, len(rings), count, (14 if thumb else 63, 400, 40, 100))

    for f, (y, length) in enumerate([(30,77),(10,84),(-10,78),(-29,62)]):
        curl = 15 + f*5
        rest = [(s*(3 - curl*t*t), y*(1+.20*t), -82-t*length + 4*max(f-1,0))
                for t in (0, .21, .46, .52, .78, .95, 1)]
        if s < 0:
            # From the underside up the opposite cheek of the stock.
            z = -90 + 19*f
            stock = [(x,y,z) for x,y in [(40,19),(61,26),(77,28),(89,31),
                                           (95,44),(95,59-3*f),(94,65-3*f)]]
        else:
            z = -112 + f*19
            stock = [(x,y,z) for x,y in [(-22,19),(-24,8),(-27,-1),(-37,-6),
                                           (-57,-6),(-75,0),(-79,4)]]
            if f == 0:
                stock = [(-22,46,-70),(-25,38,-94),(-28,32,-109),(-28,29,-116),
                         (-31,28,-133),(-39,27,-143),(-43,27,-146)]
        h = 0 - f*19
        rim = [(s*x,h+dy,z) for x,dy,z in [(33,2,-47),(45,0,-61),(49,0,-75),
                                            (48,1,-85),(46,2,-102),(44,1,-115),(42,0,-118)]]
        r = (10.4,10.6,10,8.5)[f]
        digit([rest, stock, rim], [r*k for k in (1.13,.97,.99,.86,.81,.68,.39)])
    thumb = [(s*x,y,z) for x,y,z in [(0,13,-30),(-6,27,-44),(-12,39,-53),(-17,44,-59),
                                      (-23,50,-69),(-29,53,-80),(-31,52,-84)]]
    if s < 0:
        stock = [(12,21,-21),(16,30,-32),(19,40,-43),(20,48,-50),
                 (21,54,-63),(22,60,-78),(22,60,-83)]
    else:
        stock = [(-12,29,-26),(-20,41,-35),(-23,56,-47),(-25,61,-56),
                 (-26,66,-67),(-28,71,-79),(-30,72,-84)]
    rim = [(s*x,y,z) for x,y,z in [(18,1,-29),(20,21,-34),(19,42,-42),(15,59,-51),
                                     (10,68,-65),(2,67,-83),(-2,64,-89)]]
    digit([thumb, stock, rim], [18,17,14,12,11,10,6], True)
    obj = p.finish()
    obj.shape_key_add(name="Basis")
    for name, points in shapes.items():
        key = obj.shape_key_add(name=name)
        for v, point in zip(key.data, points):
            v.co = point
    return obj

"""Variation sheets of Luminary engine glows on the rear of each cap. User rules:
round caps (1.x) take rings and circles in circular patterns; long caps (2.x, 3.x) take bars and circles in one line,
one bar along the long axis or up to 3 across it; lobed caps (4.x) take 4.1 a to d, and on the point 4.2a.
Run:  Blender -b --python thrusters_rear.py    Writes journal/thrusters_rear_{round,long}.png, thrusters_rear_sheet.json."""
import json, math, os
import bpy, mathutils
from mathutils.bvhtree import BVHTree
D = os.path.dirname(os.path.abspath(__file__)) + "/"
V = mathutils.Vector
exec(open(D + "caps_rear.py").read().replace("\nmain()\n", "\n").replace('D = os.path.dirname(os.path.abspath(__file__)) + "/"\n', ""))

RISE, RIM = 0.04, 0.17      # m the glow and the rim stand behind the surface
WALL, FLAT, SKIRT = 0.05, 0.11, 0.17     # m out from the glow edge
GAP = 0.3                   # m least distance between two glows
SMALLEST = 0.16             # m radius
TAPERED = {"1.3", "1.4", "1.5", "2.4", "3.2", "4.2"}       # small rear end: a flat, a point or an edge


def circle(x, z, r):
    return (x, z, x, z, r)


def ring(radius, r):
    return (0, 0, 0, 0, r, radius)


def three(radius, r):
    return [circle(radius * math.cos(a), radius * math.sin(a), r) for a in (math.radians(d) for d in (90, 210, 330))]


END = {"1.3": 0.78, "1.4": 0.46, "1.5": 0.22, "2.4": 0.3, "3.2": 0.0, "4.2": 0.3}   # half size of the rear end


def layouts(vid):
    """Thruster sets a, b, c ... of one cap, seen from behind."""
    mid = max(0.2, END[vid] - 0.14) if vid in END else None
    if vid[0] == "1":
        if vid in END:
            c = min(mid, 0.3)
            return [[circle(0, 0, mid)], [ring(max(END[vid] - 0.16, 0.55), 0.13)],
                    [circle(0, 0, c), ring(c + 0.45, 0.13)], three(0.55, 0.23)]
        W = 0.72 * 1.47
        return [[circle(0, 0, 0.7 * W)], [ring(0.68 * W, 0.16 * W)],
                [circle(0, 0, 0.32 * W), ring(0.75 * W, 0.12 * W)], three(0.58 * W, 0.3 * W)]
    if vid[0] in "23":
        upright = vid[0] == "2"
        at = lambda u, v: (v, u) if upright else (u, v)                  # u along the long axis, v across
        dot = lambda u, r: circle(*at(u, 0), r)
        bar = lambda u0, v0, u1, v1, r: (*at(u0, v0), *at(u1, v1), r)
        if vid in END:
            return [[dot(0, 0.3)], [bar(-0.5, 0, 0.5, 0, 0.18)], [dot(-0.5, 0.25), dot(0.5, 0.25)],
                    [dot(u, 0.2) for u in (-0.72, 0, 0.72)], [bar(u, -0.32, u, 0.32, 0.16) for u in (-0.65, 0, 0.65)]]
        w, h = (0.72 * v for v in ((0.96, 1.9) if upright else (1.83, 1.0)))
        a, c = max(w, h), min(w, h)
        return [[dot(0, 0.75 * c)], [bar(-(a - 0.6 * c), 0, a - 0.6 * c, 0, 0.5 * c)],
                [dot(-0.55 * a, 0.65 * c), dot(0.55 * a, 0.65 * c)], [dot(u * a, 0.42 * c) for u in (-0.68, 0, 0.68)],
                [bar(u * a, -l * c, u * a, l * c, 0.2 * c) for u, l in ((-0.62, 0.45), (0, 0.65), (0.62, 0.45))]]
    if vid == "4.2":
        return [[circle(0, 0, mid)]]
    W = 0.72 * 1.83
    lobes = lambda d, r: [circle(d * x, d * z, r) for x, z in ((1, 0), (-1, 0), (0, 1), (0, -1))]
    return [[circle(0, 0, 0.42 * W)],
            [circle(0, 0, 0.32 * W)] + lobes(0.78 * W, 0.17 * W),
            lobes(0.6 * W, 0.24 * W),
            [(0.38 * W * x, 0.38 * W * z, 0.82 * W * x, 0.82 * W * z, 0.13 * W) for x, z in ((1, 0), (-1, 0), (0, 1), (0, -1))]]


def between(a, b):
    """Least distance between the two centre lines (they never cross)."""
    def to(p, s):
        a0, a1 = V((s[0], s[1])), V((s[2], s[3]))
        d = a1 - a0
        t = 0 if d.length_squared < 1e-9 else max(0, min(1, (p - a0).dot(d) / d.length_squared))
        return (p - (a0 + d * t)).length
    if len(a) == 6 or len(b) == 6:
        hoop, other = (a, b) if len(a) == 6 else (b, a)
        return abs(V((other[0], other[1])).length - hoop[5])
    return min([to(V(a[i:i + 2]), b) for i in (0, 2)] + [to(V(b[i:i + 2]), a) for i in (0, 2)])


def fitted(shapes):
    """Shrink all radii together until no two rims touch."""
    for _ in range(40):
        if all(between(a, b) >= a[4] + b[4] + GAP - 1e-6 for i, a in enumerate(shapes) for b in shapes[i + 1:]):
            return shapes, True
        shapes = [(*s[:4], max(SMALLEST, s[4] * 0.95), *s[5:]) for s in shapes]
    return shapes, False


def stations(x0, z0, x1, z1):
    """(point on the centre line, outward direction) around a stadium."""
    a, b = V((x0, z0)), V((x1, z1))
    along = b - a
    heading = math.atan2(along.y, along.x) if along.length > 1e-6 else 0.0
    out = []
    for end, first, start in ((b, -90, a), (a, 90, b)):
        for i in range(17):
            h = heading + math.radians(first + 180 * i / 16)
            out.append((end, V((math.cos(h), math.sin(h)))))
        other = a if end == b else b
        steps = math.ceil(along.length / 0.15)
        for i in range(1, steps):
            h = heading + math.radians(first + 180)
            out.append((end.lerp(other, i / steps), V((math.cos(h), math.sin(h)))))
    return out


def thruster(shape, tree, verts, end, straight):
    """Verts, faces and a glow flag per face. The rear of the ship is -y."""
    r, hoop = shape[4], len(shape) == 6
    if hoop:
        path = [(d * shape[5], d) for d in (V((math.cos(a), math.sin(a))) for a in (math.radians(i * 5) for i in range(72)))]
    else:
        path = stations(*shape[:4])
    rows = [(r * 0.6, -RISE), (r, -RISE), (r + WALL, -RIM), (r + FLAT, -RIM), (r + SKIRT, None)]   # None: into the body
    if hoop:                                                        # both edges of the band
        rows = [(-o, lift) for o, lift in reversed(rows)] + [(0.0, -RISE)] + rows
    else:
        rows = [(0.0, -RISE)] + rows

    def surface(p):
        hit = tree.ray_cast(V((p.x, -40, p.y)), V((0, 1, 0)))[0]
        return hit.y if hit else None
    under = []
    for c, d in path:
        hits = [y for y in (surface(c + d * o) for o, lift in rows if lift is not None) if y is not None]
        under.append(min(hits) if hits else -end)
    if straight or hoop or (shape[0] == shape[2] and shape[1] == shape[3]):
        def covered(x, z):                                          # inside the face, a ring includes its hole
            if hoop:
                return math.hypot(x, z) <= shape[5] + r + FLAT
            return between((x, z, x, z, 0), shape) <= r + FLAT
        behind = [y for x, y, z in verts if covered(x, z)]          # a tip or an edge never pokes through
        under = [min(under + behind)] * len(under)                  # these face straight back
    loops = []
    for o, lift in rows:
        loop = []
        for (c, d), y in zip(path, under):
            p = c + d * o
            if lift is None:
                hit = surface(p)
                loop.append((p.x, min(hit if hit is not None else y + 0.6, y + 1.3) + 0.15, p.y))
            else:
                loop.append((p.x, y + lift, p.y))
        loops.append(loop)
    n = len(path)
    verts = [v for loop in loops for v in loop]
    faces, glow = [], []
    for i in range(len(loops) - 1):
        for k in range(n):
            a, b, j = i * n, (i + 1) * n, (k + 1) % n
            faces.append((a + k, a + j, b + j, b + k))
            glow.append(rows[i][1] == -RISE and rows[i + 1][1] == -RISE)
    return verts, faces, glow


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    view = V((0.3, -0.9, 0.3)).normalized()
    rot = view.to_track_quat("Z", "Y")
    right, up = rot @ V((1, 0, 0)), rot @ V((0, 1, 0))
    W, H, picks, crowded = 5.6, 5.8, {}, []
    cam = bpy.data.cameras.new("c")
    cam.type = "ORTHO"
    c = bpy.data.objects.new("c", cam)
    sc.collection.objects.link(c)
    sc.camera = c
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.color_type = "MATERIAL"
    sc.display.shading.show_cavity = True
    for sheet, groups in (("round", "14"), ("long", "23")):
        for o in list(sc.collection.objects):
            if o != c:
                bpy.data.objects.remove(o)
        ids = sorted((v for v in SIDE if v[0] in groups), key=lambda v: groups.index(v[0]))
        columns = max(len(layouts(v)) for v in ids)
        for row, vid in enumerate(ids):
            verts, faces = cap(vid)
            tree = BVHTree.FromPolygons(verts, faces)
            for col, shapes in enumerate(layouts(vid)):
                name = vid + "abcde"[col]
                at = right * (col * W) - up * (row * H)
                add("cap" + name, verts, faces, at, (0.3, 0.31, 0.34))
                shapes, ok = fitted(shapes)
                if not ok:
                    crowded.append(name)
                picks[name] = [[round(v, 3) for v in s] for s in shapes]
                for i, s in enumerate(shapes):
                    tv, tf, glow = thruster(s, tree, verts, SIDE[vid][1], vid in TAPERED)
                    ob = add(f"t{name}_{i}", tv, tf, at, (0.62, 0.64, 0.68))
                    m = bpy.data.materials.new("glow")
                    m.diffuse_color = (0.15, 0.75, 1.0, 1)
                    ob.data.materials.append(m)
                    for poly, lit in zip(ob.data.polygons, glow):
                        poly.material_index = int(lit)
                text = bpy.data.curves.new(name, "FONT")
                text.body, text.size, text.align_x = name, 0.65, "CENTER"
                t = bpy.data.objects.new("text" + name, text)
                t.location, t.rotation_euler = at - up * 2.65 + view * 9, rot.to_euler()
                sc.collection.objects.link(t)
        wide, tall = columns * W, len(ids) * H
        cam.ortho_scale = max(wide, tall)
        c.location = right * (wide / 2 - W / 2) - up * (tall / 2 - H / 2) + view * 300
        c.rotation_euler = rot.to_euler()
        width = 1600
        sc.render.resolution_x, sc.render.resolution_y = width, int(width * tall / wide)
        sc.render.filepath = D + f"journal/thrusters_rear_{sheet}.png"
        bpy.ops.render.render(write_still=True)
    json.dump(picks, open(D + "thrusters_rear_sheet.json", "w"))
    print("CROWDED", crowded, "COUNT", len(picks))


main()

"""Corsair Fleet hideout kit, two layouts: a skull-like rock with a cove, and a base bolted to the flank of a
plain rock. Both use the same pier. system-pirates.md "Corsair hideout".

  /Applications/Blender.app/Contents/MacOS/Blender -b --python-exit-code 1 \
      --python assets/blender/sitekit/build_corsair_station.py -- [--force] [--only <part>]

Same file rules as build_pirate_station.py (its helpers are used here). The rock is its own object
`<part>_rock` with real vertex colours: Station.gd leaves the material of a `_rock` mesh.
"""
import bpy, math, os, random, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_rust_station as rust          # crane, chain; also sets the smooth finish
from build_rust_station import chain
import build_pirate_station as kit
from build_pirate_station import P, S, GL, UP, Vector, ring2d
from mathutils import noise
from mathutils.geometry import delaunay_2d_cdt

kit.OUT = os.path.join(kit.ROOT, 'content', 'station_modules', 'corsair_fleet')
kit.COLL = 'Corsair Station Parts'
kit.MAX_TRIS = 14000                       # one landmark, not a repeated module

ROCK, ROCK_DARK, HOLE, BONE = 11, 12, 13, 14
kit.RGBA.update({ROCK: (0.072, 0.066, 0.064, 1), ROCK_DARK: (0.05, 0.045, 0.045, 1),
                 HOLE: (0.003, 0.002, 0.002, 1), BONE: (0.36, 0.32, 0.23, 1)})

# Plan outline (x, z) of the whole rock, and the convex pieces that are its collision.
OUTLINE = [(70, 34), (140, 8), (260, 8), (330, 34), (380, 86), (395, 158), (378, 208), (362, 236), (388, 264),
           (394, 335), (368, 420), (332, 446), (304, 428), (316, 380), (300, 330), (300, 250), (100, 250),
           (100, 330), (86, 384), (98, 430), (68, 447), (34, 424), (8, 335), (14, 264), (38, 236), (22, 208),
           (5, 158), (20, 86)]
PIECES = [[(70, 34), (140, 8), (260, 8), (330, 34), (380, 86), (395, 158), (362, 250), (38, 250), (5, 158), (20, 86)],
          [(300, 250), (362, 236), (388, 264), (394, 335), (368, 420), (332, 446), (304, 428), (300, 330)],
          [(38, 236), (100, 250), (100, 330), (98, 430), (68, 447), (34, 424), (8, 335), (14, 264)]]
EYES = [(124, 138, 54, 45, 0.22), (276, 140, 52, 44, -0.25)]   # cx, cz, rx, rz, tilt
NOSE = [(200, 160), (230, 214), (208, 205), (192, 218), (168, 211)]
FLOOR = -4.0                              # floor of the hollows


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def seg_dist(p, a, b):
    ax, az = b[0] - a[0], b[1] - a[1]
    t = max(0.0, min(1.0, ((p[0] - a[0]) * ax + (p[1] - a[1]) * az) / (ax * ax + az * az)))
    return math.hypot(p[0] - a[0] - ax * t, p[1] - a[1] - az * t)


def edge_dist(p, poly):
    return min(seg_dist(p, a, b) for a, b in zip(poly, poly[1:] + poly[:1]))


def inside(p, poly):
    hit = False
    for a, b in zip(poly, poly[1:] + poly[:1]):
        if (a[1] > p[1]) != (b[1] > p[1]) and p[0] < a[0] + (p[1] - a[1]) / (b[1] - a[1]) * (b[0] - a[0]):
            hit = not hit
    return hit


def eye_r(p, e):
    cx, cz, rx, rz, a = e
    u, v = p[0] - cx, p[1] - cz
    return math.hypot((u * math.cos(a) + v * math.sin(a)) / rx, (-u * math.sin(a) + v * math.cos(a)) / rz)


def top(x, z):
    """Height of the rock top at a plan point."""
    d = edge_dist((x, z), OUTLINE)
    cran = smooth((260 - z) / 40)                        # 1 on the cranium, 0 on the jaws
    h = 7 + (13 + 7 * cran) * smooth(d / 42)
    h += 14 * max(0.0, 1 - ((x - 200) / 190) ** 2 - ((z - 80) / 130) ** 2)          # dome
    h += 7 * noise.fractal((x * 0.021, z * 0.021, 1.3), 1.0, 2.0, 3) * smooth(d / 20)
    for e in EYES:
        r = eye_r((x, z), e)
        if z < e[1] + 8:                                 # brow ridge over each eye
            h += 9 * max(0.0, 1 - abs(r - 1.18) / 0.28)
        if r < 1.02:
            h = FLOOR + (h - FLOOR) * smooth((r - 0.74) / 0.28)
    if inside((x, z), NOSE):
        h = FLOOR + 3
    for cx in (48, 352):                                 # cheek bones
        h += 8 * max(0.0, 1 - math.hypot(x - cx, z - 196) / 34)
    return h


def bottom(x, z):
    d = edge_dist((x, z), OUTLINE)
    return -12 - 36 * smooth(d / 75) + 8 * noise.fractal((x * 0.03, z * 0.03, 7.1), 1.0, 2.0, 2) * smooth(d / 20)


def rock_mesh():
    rng = random.Random('corsair_skull')
    m = kit.Mesh()
    pts, edges = [], []

    def loop(poly, step, jitter):
        first = len(pts)
        for a, b in zip(poly, poly[1:] + poly[:1]):
            n = max(1, round(math.dist(a, b) / step))
            for i in range(n):
                t = i / n
                j = jitter if i else 0.0
                pts.append((a[0] + (b[0] - a[0]) * t + rng.uniform(-j, j), a[1] + (b[1] - a[1]) * t + rng.uniform(-j, j)))
        ids = list(range(first, len(pts)))
        edges.extend(zip(ids, ids[1:] + ids[:1]))
        return ids

    rim = loop(OUTLINE, 13.0, 2.5)
    loops = [NOSE]
    for cx, cz, rx, rz, a in EYES:                       # rings give the hollows a crisp edge
        for k in (0.74, 1.02):
            ring = [(cx + k * rx * math.cos(t) * math.cos(a) - k * rz * math.sin(t) * math.sin(a),
                     cz + k * rx * math.cos(t) * math.sin(a) + k * rz * math.sin(t) * math.cos(a))
                    for t in (2 * math.pi * i / 16 for i in range(16))]
            loops.append(ring)
    for ring in loops:
        loop(ring, 20.0, 0.0)
    fixed = list(pts)
    z = 14.0
    row = 0
    while z < 446:
        x = 10.0 + 7 * (row % 2)
        while x < 394:
            p = (x + rng.uniform(-4, 4), z + rng.uniform(-4, 4))
            if inside(p, OUTLINE) and min(math.dist(p, q) for q in fixed) > 8:
                pts.append(p)
            x += 15.0
        z += 13.0
        row += 1
    verts, _, faces, orig, _, _ = delaunay_2d_cdt([Vector(p) for p in pts], edges, [rim], 1, 0.01)

    on_rim = {i for i, o in enumerate(orig) if any(j < len(rim) for j in o)}
    tv = [m.V((v.x, v.y, top(v.x, v.y))) for v in verts]
    bv = [m.V((v.x, v.y, bottom(v.x, v.y))) for v in verts]
    use = {}
    for f in faces:
        for a, b in zip(f, f[1:] + f[:1]):
            use[frozenset((a, b))] = use.get(frozenset((a, b)), 0) + 1
    for f in faces:
        c = (sum(verts[i].x for i in f) / 3, sum(verts[i].y for i in f) / 3)
        col = ROCK
        if any(eye_r(c, e) < 0.99 for e in EYES) or inside(c, NOSE):
            col = HOLE
        elif any(eye_r(c, e) < 1.34 and c[1] < e[1] for e in EYES):
            col = BONE if rng.random() < 0.25 else ROCK
        elif noise.fractal((c[0] * 0.035, c[1] * 0.035, 3.0), 1.0, 2.0, 2) > 0.18:
            col = ROCK_DARK
        m.face([tv[i] for i in f], col)
        m.face([bv[i] for i in reversed(f)], ROCK_DARK)
    mid = {}
    for i in on_rim:
        v = verts[i]
        t = rng.uniform(0.3, 0.7)
        # a ledge that steps a little into the rock; never out of the footprint
        dx, dz = (200 - v.x), ((125 - v.y) if v.y < 250 else 0.0)
        L = math.hypot(dx, dz) or 1.0
        k = rng.uniform(-1.0, 4.0) if 14 < v.x < 386 and 14 < v.y < 440 else rng.uniform(0, 3.0)
        mid[i] = m.V((v.x + dx / L * max(k, 0), v.y + dz / L * max(k, 0), top(v.x, v.y) * (1 - t) + bottom(v.x, v.y) * t))
    for f in faces:
        for a, b in zip(f, f[1:] + f[:1]):
            if use[frozenset((a, b))] == 1:
                m.face([tv[a], mid[a], mid[b], tv[b]], ROCK_DARK)
                m.face([mid[a], bv[a], bv[b], mid[b]], ROCK)

    # teeth: a row along the upper lip, and two rows on the jaws that face into the cove
    def tooth(x, z, dx, dz, w, length):
        side = (-dz, dx)
        base = [(x + side[0] * w / 2, z + side[1] * w / 2), (x - side[0] * w / 2, z - side[1] * w / 2)]
        tip = (x + dx * length, z + dz * length)
        h = max(top(x, z), top(*tip)) - 2
        ring = lambda u, lift: [Vector((base[0][0], base[0][1], h + u)), Vector((base[1][0], base[1][1], h + u)),
                                Vector((tip[0] - side[0] * w * 0.16, tip[1] - side[1] * w * 0.16, h + u + lift)),
                                Vector((tip[0] + side[0] * w * 0.16, tip[1] + side[1] * w * 0.16, h + u + lift))]
        m.loft([ring(-6, 0), ring(6, -2)], BONE)

    for x, w, length in ((113, 17, 22), (136, 21, 28), (163, 18, 20), (187, 20, 26), (213, 20, 27), (264, 22, 29),
                         (288, 16, 18), (240, 17, 11)):                        # the last one is broken
        tooth(x, 222 + abs(x - 200) * 0.1, 0, 1, w, length)
    for z, w, length in ((276, 24, 28), (306, 18, 21), (334, 22, 26), (394, 19, 22), (418, 14, 17)):
        tooth(72, z, 1, 0, w, length)
    for z, w, length in ((282, 19, 22), (314, 23, 28), (358, 17, 14), (388, 21, 25), (416, 15, 18)):
        tooth(328, z, -1, 0, w, length)
    return m


# ---------------------------------------------------------------- corsair structures
ground = top                               # what the structures stand on; a part may replace it
def mast(m, x, z, h, boom, yaw, rng):
    """Mast with a yard and a stretched lateen sail (tan canvas, two cloths) that reads from above."""
    g = ground(x, z) - 2
    ca, sa = math.cos(yaw), math.sin(yaw)
    foot, head = Vector((x, z, g)), Vector((x, z, g + h))
    end = Vector((x + ca * boom, z + sa * boom, g + 14))
    m.cyl(foot, head, 2.6, S, n=7)
    m.beam((x, z, g + 12), end, 1.8, S)
    m.beam((x - sa * 16, z + ca * 16, g + h - 5), (x + sa * 16, z - ca * 16, g + h - 5), 1.6, S)
    side = Vector((-sa, ca, 0))
    for a, b, col in ((0.0, 0.5, S), (0.52, 1.0, P)):
        def pt(t, u):   # t along the boom, u up the sail
            base = Vector((x, z, g + 13)).lerp(end + UP, t)
            return base.lerp(head - UP * 3, u) + side * (9 * math.sin(math.pi * t) * (1 - u))
        for u0, u1 in ((0.0, 0.5), (0.5, 0.92)):
            q = [pt(a * (1 - u0), u0), pt(b * (1 - u0), u0), pt(b * (1 - u1), u1), pt(a * (1 - u1), u1)]
            m.loft([q, [p + side * 0.8 for p in q]], col)
    m.lamp((x, z, g + h + 3), 2.0)


def gun_tower(m, x, z, r, aim):
    g = ground(x, z) - 4
    m.prism([(x + a, z + b) for a, b in ring2d(r, 8)], g, g + 20, P, cap=S, k=0.82)
    m.cyl((x, z, g + 20), (x, z, g + 23), r * 0.95, S, n=10)
    for i in range(8):
        a = 2 * math.pi * (i + 0.5) / 8
        m.box((x + r * 0.85 * math.cos(a), z + r * 0.85 * math.sin(a), g + 25), (2.6, 5.0, 4.0), P, yaw=a)
    m.cyl((x, z, g + 23), (x, z, g + 28), r * 0.45, P, n=10)
    d = Vector((math.cos(aim), math.sin(aim), 0))
    side = Vector((-d.y, d.x, 0))
    for s in (-2.6, 2.6):
        a = Vector((x, z, g + 27)) + side * s
        m.cyl(a, a + d * (r + 9), 1.5, S, n=7)
        m.cyl(a + d * (r + 7), a + d * (r + 10), 2.1, S, n=7)
    m.lamp((x - d.x * r * 0.5, z - d.y * r * 0.5, g + 31), 1.6)


def shack(m, x, z, w, d, yaw, roof, rng):
    """Scrap house: a plated box, a pitched plank roof, lit windows and a stovepipe."""
    g = min(ground(x + u, z + v) for u in (-w / 2, 0, w / 2) for v in (-d / 2, 0, d / 2)) - 2
    h = ground(x, z) + 9
    m.box((x, z, (g + h) / 2), (w, d, h - g), S if roof == P else P, yaw=yaw)
    ca, sa = math.cos(yaw), math.sin(yaw)

    def pt(u, v, up):
        return Vector((x + u * ca - v * sa, z + u * sa + v * ca, h + up))
    for s in (-1, 1):
        m.loft([[pt(u, s * (d / 2 + 2.5), -0.5), pt(u, 0, d * 0.34), pt(u, 0, d * 0.34 + 1.6), pt(u, s * (d / 2 + 2.5), 1.1)]
                for u in (-w / 2 - 2, w / 2 + 2)], roof)
    m.beam(pt(-w / 2 - 3, 0, d * 0.34 + 1.6), pt(w / 2 + 3, 0, d * 0.34 + 1.6), 1.6, S)
    for u in (-w / 4, w / 4):
        for s in (-1, 1):
            m.box(tuple(pt(u, s * (d / 2 + 0.4), -3.5)), (4.0, 1.0, 2.6), GL, yaw=yaw)
    m.cyl(pt(w / 2 - 3, d / 4, 0), pt(w / 2 - 3, d / 4, d * 0.34 + 6), 1.6, S, n=7)


def lantern(m, x, z, h=9.0):
    g = ground(x, z)
    m.cyl((x, z, g - 3), (x, z, g + h), 0.8, S, n=6)
    m.lamp((x, z, g + h + 3), 2.4)


def skull_core():
    """8 x 9 cells, U shaped: the cranium (rows 0-4) and the two jaws round the cove (rows 5-8)."""
    p = kit.Part('corsair_skull', 'skull_core-8x9', 8, 9)
    m, rng = p.m, p.rng
    p.extra = [('_rock', rock_mesh())]
    mast(m, 200, 52, 62, 58, 0.45, rng)
    mast(m, 62, 112, 48, 44, -1.9, rng)
    mast(m, 340, 100, 52, 46, -1.1, rng)
    mast(m, 40, 300, 40, 34, 1.3, rng)
    for x, z, r, aim in ((58, 58, 15, -2.4), (348, 56, 15, -0.8), (48, 420, 14, 2.2), (352, 420, 14, 0.9)):
        gun_tower(m, x, z, r, aim)
    # the village on the crown
    shack(m, 142, 50, 34, 22, 0.25, P, rng)
    shack(m, 170, 86, 26, 18, -0.4, S, rng)
    shack(m, 256, 48, 38, 24, -0.2, P, rng)
    shack(m, 232, 90, 24, 18, 0.5, P, rng)
    shack(m, 293, 76, 28, 18, 0.9, S, rng)
    shack(m, 108, 76, 26, 18, -0.7, P, rng)
    shack(m, 45, 370, 28, 20, 1.5, P, rng)
    shack(m, 354, 290, 30, 20, 1.65, S, rng)
    shack(m, 356, 375, 24, 18, 1.4, P, rng)
    # fires deep in the eyes
    for cx, cz, rx, rz, a in EYES:
        for dx, dz, r in ((0, 4, 8.0), (-13, -5, 3.5), (12, -9, 3.0)):
            m.cyl((cx + dx, cz + dz, FLOOR - 3), (cx + dx, cz + dz, FLOOR + 2), r * 1.5, S, n=9)
            m.cyl((cx + dx, cz + dz, FLOOR + 2), (cx + dx, cz + dz, FLOOR + 4), r, GL, n=9, r1=r * 0.5)
    # lanterns round the crown and along the cove
    for x, z in ((130, 22), (270, 22), (26, 110), (376, 110), (42, 215), (358, 215), (172, 232), (228, 232),
                 (84, 260), (316, 260), (84, 350), (316, 350), (80, 425), (320, 425), (200, 130), (22, 330), (378, 330)):
        lantern(m, x, z)
    # jetties: plank decks under the play plane, out from the jaws
    for x0, x1, z in ((96, 128, 292), (96, 122, 372), (304, 272, 322), (304, 278, 398)):
        for i in range(6):
            u = x0 + (x1 - x0) * (i + 0.5) / 6
            m.box((u, z, -9), (abs(x1 - x0) / 6 - 0.8, 13 + rng.uniform(-1.5, 1.5), 2.0), S if i % 3 else P)
        for u in (x0 + (x1 - x0) * 0.55, x1):
            for dz in (-5.5, 5.5):
                m.cyl((u, z + dz, -24), (u, z + dz, -5), 1.3, S, n=6)
        m.lamp((x1, z - 5.5, -1.5), 1.6)
    chain(m, (62, 250, 36), (8, 330, 24), 6.0, r=2.0)
    chain(m, (338, 250, 36), (392, 330, 24), 6.0, r=2.0)
    p.socks += [(3, 4, 'pz'), (4, 4, 'pz')]
    for poly in PIECES:
        h = kit.Mesh()
        h.prism(poly, -14, 14, P)
        p.hits.append(h)
    return p


# ---------------------------------------------------------------- the second layout: a base on a rock
# The rock is not made here: it is a generated asteroid (StationRock.gd). This file makes the deck, and the
# two parts that reach from the base to whatever surface the generator gives.
DECK = 2.0                                 # top of the flank deck


def build_brace():
    """`brace_segment` / `brace_walk`: 10 m of lattice / gangway from the origin toward -Z.
    `brace_anchor`: a bolted plate, outward +Z."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    seg, plate = kit.Mesh(), kit.Mesh()
    seg.girder((0, 0, 0), (0, -10, 0), w=7, h=5, t=1.3, bay=5)
    plate.box((0, -0.5, 0), (15, 7, 15), S)                  # plate, half sunk in the rock
    plate.box((0, 3.6, 0), (9, 1.6, 9), P)
    for u in (-5.5, 5.5):
        for h in (-5.5, 5.5):
            plate.cyl((u, 2.0, h), (u, 5.5, h), 1.4, S, n=6)
    walk = kit.Mesh()                                        # 34 m of plank gangway, top at the origin
    for u in (-11, 0, 11):
        walk.box((u, -5, -1.2), (10.2, 10.0, 2.4), P)
    for u in (-17, 17):
        walk.box((u, -5, -0.4), (2.0, 10.0, 3.2), S)
        walk.lamp((u, -5, 4.2), 1.5)
    walk.beam((-16, -8, -3.6), (16, -8, -3.6), 2.6, S)
    plate.lamp((0, 1.0, 12.5), 2.6)
    path = os.path.join(kit.OUT, 'flank_brace', 'flank_brace')
    os.makedirs(os.path.dirname(path), exist_ok=True)
    for mesh, name in ((seg, 'brace_segment'), (plate, 'brace_anchor'), (walk, 'brace_walk')):
        bpy.context.scene.collection.objects.link(kit.finish(mesh, name, True))
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=path + '.blend')
    bpy.ops.export_scene.gltf(filepath=path + '.glb', export_format='GLB', export_yup=True)
    print('MADE flank_brace')


def flank_deck():
    """6 x 2. The base on the flank: a braced deck, houses that jut out into space, a cargo crane."""
    global ground
    ground = lambda x, z: DECK
    p = kit.Part('corsair_flank_deck', 'flank_deck-6x2', 6, 2)
    m, rng = p.m, p.rng
    for x0, x1, zmax in ((4, 100, 98), (100, 200, 62), (200, 296, 98)):      # planks, a notch in the middle
        x = x0
        while x < x1 - 1:
            w = min(rng.uniform(9, 13), x1 - x)
            m.box((x + w / 2, zmax / 2 + 1, DECK - 1.5), (w - 0.8, zmax - 2, 3.0), P)
            x += w
        m.box(((x0 + x1) / 2, zmax - 2, DECK + 0.6), (x1 - x0 - 2, 3.0, 1.6), S)   # edge beam
    for x in (6, 78, 150, 222, 294):                        # frames, with struts back into the rock face
        m.girder((x, 1, -6), (x, 96 if x != 150 else 60, -6), w=6, h=6, bay=14)
    # houses: two wings and a stacked master house, on a line, roofs across the flank
    for x, z, w, d, roof in ((34, 34, 40, 30, P), (86, 30, 30, 24, S), (214, 30, 30, 24, S), (266, 34, 40, 30, P)):
        shack(m, x, z, w, d, 0.0, roof, rng)
    shack(m, 150, 28, 58, 36, 0.0, P, rng)
    ground = lambda x, z: DECK + 22
    shack(m, 150, 22, 32, 22, 0.0, S, rng)                  # upper floor
    ground = lambda x, z: DECK
    mast(m, 150, 14, 62, 40, math.pi / 2, rng)
    for x, aim in ((24, 2.2), (276, 0.95)):                 # a watch gun at each outer corner
        gun_tower(m, x, 74, 11, aim)
    # cargo crane over the notch
    m.cyl((150, 54, DECK - 2), (150, 54, DECK + 24), 3.0, S, n=8)
    m.girder((150, 54, DECK + 24), (150, 94, DECK + 28), w=5, h=4, bay=9)
    chain(m, (150, 54, DECK + 34), (150, 92, DECK + 30), 1.5, r=1.4)
    m.cyl((150, 92, DECK - 4), (150, 92, DECK + 27), 0.7, S, n=6)
    m.box((150, 92, DECK - 8), (15, 13, 9), P)
    for u in (-5, 5):
        m.box((150 + u, 92, DECK - 3), (1.6, 14, 1.2), S)
    for x in (42, 64, 236, 258):                            # barrels by each pier head
        m.cyl((x, 76, DECK), (x, 76, DECK + 8), 4.0, P, n=9)
        m.cyl((x, 76, DECK + 3), (x, 76, DECK + 4.4), 4.4, S, n=9)
    for x in (5, 50, 96, 204, 250, 295):
        lantern(m, x, 96 if x != 5 and x != 295 else 60, 7.0)
    for x in (103, 197):
        lantern(m, x, 60, 7.0)
    p.socks += [(2, 0, 'nz'), (3, 0, 'nz'), (0, 1, 'pz'), (1, 1, 'pz'), (4, 1, 'pz'), (5, 1, 'pz')]
    for x, w, zmax in ((50, 100, 98), (150, 100, 62), (250, 100, 98)):
        p.hbox((x, zmax / 2, 0), (w - 1, zmax - 1, 24))
    ground = top
    return p


def cove_pier():
    """2 x 3. A timber and scrap jetty into the cove. Ships hold over the deck, under the plane."""
    p = kit.Part('corsair_cove_pier', 'cove_pier-2x3', 2, 3)
    m, rng = p.m, p.rng
    for x in (26, 74):
        m.girder((x, 1, -13), (x, 146, -13), w=7, h=5, bay=18)
    z = 2.0
    while z < 144:
        d = rng.uniform(7.5, 11)
        w = rng.uniform(54, 64)
        m.box((50 + rng.uniform(-3, 3), z + d / 2, -7.6), (w, d - 1.0, 2.6), P if rng.random() < 0.65 else S,
              yaw=rng.uniform(-0.025, 0.025))
        z += d
    m.box((50, 4.2, -7), (86, 8, 4), S)                      # root beam against the rock
    for x, ex in ((14, 20), (86, 80)):                      # side fingers with mooring posts
        for z in (34, 80, 128):
            m.beam((ex, z, -9), (x, z, -9), 5, P, b=2.5)
            m.cyl((x, z, -24), (x, z, 2), 2.8, S, n=8)
            m.cyl((x, z, 0), (x, z, 1.5), 3.6, P, n=8)
            m.lamp((x, z, 5.5), 2.0)
    for a in (0.75, -0.75):                                 # a painted landing cross
        m.box((50, 92, -5.9), (38, 3.0, 0.7), GL, yaw=a)
    for x, z, s in ((26, 14, 10), (37, 12, 8), (29, 25, 7), (72, 16, 9)):
        m.box((x, z, -6.3 + s / 2), (s, s, s), S if s % 2 else P, yaw=rng.uniform(-0.5, 0.5))
    for x, z in ((76, 30), (68, 29), (73, 39)):
        m.cyl((x, z, -6.3), (x, z, 2), 3.6, P, n=9)
        m.cyl((x, z, -3), (x, z, -1.8), 4.0, S, n=9)
    for x in (22, 78):
        m.cyl((x, 146, -20), (x, 146, 8), 2.2, S, n=7)
        m.lamp((x, 146, 12), 2.6)
    p.socks += [(0, 0, 'nz'), (1, 0, 'nz')]
    p.hbox((50, 75, -11), (64, 146, 10))
    return p


kit.PARTS = {'skull_core-8x9': skull_core, 'cove_pier-2x3': cove_pier, 'flank_deck-6x2': flank_deck}

if __name__ == '__main__':
    for folder in kit.PARTS:
        if kit.ONLY is None or folder.startswith(kit.ONLY):
            kit.build(folder)
    if kit.ONLY in (None, 'flank_brace'):
        build_brace()

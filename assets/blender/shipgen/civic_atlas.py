"""Civic Transit Union Atlas (frigate road train: cab, spine, loads, rig, 36 to 42 m).
Builds content/ships/civic_atlas/kit.blend from nothing and writes ship.tres. Safe to run again.
Plan: docs/spec/system-shipgen/system-shipgen.md, "Civic Transit Union classes".
    Blender -b --python civic_atlas.py
Slots (kit order): hull (thin spine with four load seats and a roof seat), cab (fore), engine (stern),
forehold L/R (fore load pair), afthold L/R (aft load pair), rig (roof seat, amidships).
A part id is <shape A-C><tier 01-03>; the shape is one role in every slot: A freighter, B tug, C express.
+Y forward, +Z up, metres. Vertex colour: red primary, green secondary, yellow glass, blue engine point.

Seats (the same on every hull shape): the four load seats are saddles whose outer face is the plane x = +-S0, centred
at y = +-SEAT_Y, SEAT_LEN x SEAT_H. A load part starts at that face (its origin is the face centre). The roof seat is
the flat top (z = ROOF) of the spine; a rig part starts there. Loads stay below LOAD_TOP, the rig is clear of them.
"""
import json, math, os
import bpy, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

DIR = os.path.abspath(os.path.dirname(__file__) + "/../../../content/ships/civic_atlas") + "/"
RED, GREEN, YELLOW, BLUE = (1, 0, 0, 1), (0, 1, 0, 1), (1, 1, 0, 1), (0, 0, 1, 1)
SHARP = 35
SIZES = ("small", "medium", "large")
TURRET_W = {"small": 1.2, "medium": 2.0, "large": 3.2}     # turret width

# The joint section of cab, spine and stern: right half, top to bottom (x, z). Top flat = the green strip (+-0.65).
HALF = [(0, 1.4), (0.65, 1.4), (1.35, 1.15), (1.7, 0.6), (1.7, -0.6), (1.35, -1.15), (0.65, -1.4), (0, -1.4)]
BOXY = [(0, 1.4), (0.65, 1.4), (1.65, 1.4), (1.7, 0.9), (1.7, -0.9), (1.65, -1.4), (0.65, -1.4), (0, -1.4)]
ROUND = [(0, 1.4), (0.65, 1.4), (1.2, 1.1), (1.45, 0.45), (1.45, -0.45), (1.2, -1.1), (0.65, -1.4), (0, -1.4)]
ANGLES = [0, 24, 50, 76, 104, 130, 156, 180]               # where each point goes on a round section
TOP = (13, 0)                                              # green segments of a ring: the top strip, every part
END = 9.5                                                  # spine end (joint of cab and stern)
ROOF = 1.4                                                 # spine top
S0, SEAT_Y, SEAT_LEN, SEAT_H = 2.3, 4.6, 1.8, 1.15         # saddle face x, centre y, half length, half height
LOAD_TOP = 1.7                                             # no load is higher than this (z)


def size_of(base, tier):
    """Tier 3 makes the main gun mount one size larger (not above large)."""
    return SIZES[min(SIZES.index(base) + (tier == 3), 2)]


def mirror_half(right):
    return right + [(-x, z) for x, z in right[-2:0:-1]]


JOINT = mirror_half(HALF)


# ── mesh helpers ─────────────────────────────────────────────────────────────
def start():
    bm = bmesh.new()
    return bm, bm.loops.layers.color.new("Color")


def paint(color, faces, col):
    for f in faces:
        for loop in f.loops:
            loop[color] = col


def body(bm, color, rings, col, cap0=RED, cap1=RED):
    """Closed tube through rings of equal size. col(row, segment) gives the colour. Returns {(row, segment): face};
    "verts" holds the vertex rings, "cap0" and "cap1" the end faces."""
    verts = [[bm.verts.new(p) for p in r] for r in rings]
    n = len(rings[0])
    seg = {}
    for s in range(len(rings) - 1):
        for i in range(n):
            a, b = verts[s], verts[s + 1]
            f = seg[s, i] = bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
            paint(color, [f], col(s, i))
    caps = bm.faces.new(verts[0][::-1]), bm.faces.new(verts[-1])
    paint(color, caps[:1], cap0)
    paint(color, caps[1:], cap1)
    bmesh.ops.recalc_face_normals(bm, faces=list(seg.values()) + list(caps))
    seg["cap0"], seg["cap1"] = caps
    seg["verts"] = verts
    return seg


def recess(bm, color, faces, frame=0.14, depth=0.12, pane=YELLOW, edge=GREEN):
    """A frame, then a steep step down to a pane (glass, or a door). A list of faces becomes one wide window."""
    if not faces:
        return
    for thickness, deep in ((frame, 0.0), (0.025, -depth)):
        paint(color, faces, edge)
        bm.normal_update()
        bmesh.ops.inset_region(bm, faces=faces, thickness=thickness, depth=deep, use_even_offset=True)
    paint(color, faces, pane)


def grow(bm, color, faces, col, move):
    """Extrude a region of faces; move(co) places each new vertex. Returns the new cap faces (the new walls get col)."""
    geom = bmesh.ops.extrude_face_region(bm, geom=faces)["geom"]
    verts = {g for g in geom if isinstance(g, bmesh.types.BMVert)}
    caps = [g for g in geom if isinstance(g, bmesh.types.BMFace) and all(v in verts for v in g.verts)]
    bmesh.ops.delete(bm, geom=[f for f in faces if f.is_valid], context="FACES")
    for v in verts:
        v.co = move(v.co.copy())
    paint(color, {f for v in verts for f in v.link_faces if f not in caps}, col)
    return caps


def pull(bm, color, faces, col, move):
    grow(bm, color, faces, col, move)


def centre_of(faces):
    vs = {v for f in faces for v in f.verts}
    return sum((v.co for v in vs), Vector()) / len(vs)


def step(bm, color, caps, col, off=(0, 0, 0), scale=(1, 1, 1)):
    """Grow caps by off, scaled about their own centre."""
    c, o = centre_of(caps), Vector(off)
    return grow(bm, color, caps, col, lambda co: c + o + Vector([(co[i] - c[i]) * scale[i] for i in range(3)]))


def oval(faces, kx=0.8, kz=0.8, flat=False):
    """Reshape a region of faces to an ellipse in the XZ plane (square to circle map, same count of points)."""
    vs = {v for f in faces for v in f.verts}
    c = centre_of(faces)
    ex = max(abs(v.co.x - c.x) for v in vs)
    ez = max(abs(v.co.z - c.z) for v in vs)
    for v in vs:
        a, b = (v.co.x - c.x) / ex, (v.co.z - c.z) / ez
        v.co.x = c.x + kx * ex * a * math.sqrt(1 - b * b / 2)
        v.co.z = c.z + kz * ez * b * math.sqrt(1 - a * a / 2)
        if flat:
            v.co.y = c.y


def nozzle(bm, color, faces, kx, kz, cowl, depth, flare=1.12, taper=1.0):
    """A nozzle out of a region of the stern wall (plane y = const): rim, cowl, lip, throat to a blue bottom."""
    bmesh.ops.inset_region(bm, faces=faces, thickness=0.16, depth=0, use_even_offset=True)
    oval(faces, kx, kz, flat=True)
    caps = step(bm, color, faces, RED, (0, -cowl * 0.6, 0), (taper, 1, taper))
    caps = step(bm, color, caps, RED, (0, -cowl * 0.4, 0), (flare, 1, flare))
    bmesh.ops.inset_region(bm, faces=caps, thickness=0.14, depth=0, use_even_offset=True)
    paint(color, {f for v in {v for c in caps for v in c.verts} for f in v.link_faces if f not in caps}, GREEN)
    caps = step(bm, color, caps, GREEN, (0, depth, 0), (0.8, 1, 0.8))
    paint(color, caps, BLUE)


def cut(bm, a, b):
    return bmesh.ops.connect_verts(bm, verts=[a, b])["edges"][0]


def split_edge(bm, a, b, n):
    """n - 1 evenly spaced points on the edge a-b (the faces on both sides take them). Returns the points in order."""
    out, v = [], a
    for i in range(n - 1):
        v = bmesh.utils.edge_split(bm.edges.get((v, b)), v, 1.0 / (n - i))[1]
        out.append(v)
    return out


def plate(bm, y):
    """The big faces that lie flat in the plane y (the stern wall cells)."""
    return [f for f in bm.faces if len(f.verts) >= 6 and all(abs(v.co.y - y) < 1e-4 for v in f.verts)]


def circle12(face, c, r):
    """Put the 12 points of a face on an even circle (centre c = (x, z), radius r), keeping their order round the face.
    A cell left of the middle is solved as its mirror image, so that both sides of a part match."""
    vs = list(face.verts)
    assert len(vs) == 12, len(vs)
    m = -1 if c[0] < -0.5 else 1
    ang = lambda v: math.atan2(v.co.z - c[1], m * (v.co.x - c[0]))
    vs.sort(key=ang)
    a = [ang(v) for v in vs]
    tar = [-math.pi + math.pi / 12 + k * math.pi / 6 for k in range(12)]

    def err(s):
        return sum(abs((a[k] - tar[(k + s) % 12] + math.pi) % (2 * math.pi) - math.pi) for k in range(12))
    s = min(range(12), key=lambda s: (round(err(s), 6), s))
    for k, v in enumerate(vs):
        t = tar[(k + s) % 12]
        v.co.x, v.co.z = c[0] + m * r * math.cos(t), c[1] + r * math.sin(t)


def nozzle12(bm, color, face, r, cowl, bell, depth):
    """A cell of the stern wall (12 points) becomes an even round ring, a short cowl that wraps the nozzle, the bell
    lip that shows out of the cowl, and the throat down to a blue floor."""
    vs = face.verts
    xs, zs = [v.co.x for v in vs], [v.co.z for v in vs]
    c = ((min(xs) + max(xs)) / 2, (min(zs) + max(zs)) / 2)
    bmesh.ops.inset_region(bm, faces=[face], thickness=0.08, depth=0, use_even_offset=True)
    circle12(face, c, r)
    caps = step(bm, color, [face], RED, (0, -cowl * 0.55, 0), (0.98, 1, 0.98))
    caps = step(bm, color, caps, RED, (0, -cowl * 0.45, 0), (0.95, 1, 0.95))
    caps = step(bm, color, caps, RED, (0, -bell, 0), (1.1, 1, 1.1))
    bmesh.ops.inset_region(bm, faces=caps, thickness=0.1, depth=0, use_even_offset=True)
    paint(color, {f for v in {v for c_ in caps for v in c_.verts} for f in v.link_faces if f not in caps}, GREEN)
    caps = step(bm, color, caps, GREEN, (0, depth, 0), (0.85, 1, 0.85))
    paint(color, caps, BLUE)


def pick(bm, seg, rows, vec, dot=0.6):
    """Faces of rows whose normal looks along vec."""
    bm.normal_update()
    vec = Vector(vec).normalized()
    return [f for k, f in seg.items() if isinstance(k, tuple) and k[0] in rows and f.is_valid and f.normal.dot(vec) > dot]


def ring(y, sx=1.0, sz=1.0, zc=0.0, to=None, t=0.0, share=0.0):
    """The joint section at y, scaled; `to` (BOXY or ROUND) blended by t; `share` blends it toward an ellipse."""
    pts = HALF if not t else [(x + (u - x) * t, z + (w - z) * t) for (x, z), (u, w) in zip(HALF, to)]
    pts = [(x * sx, zc + z * sz) for x, z in pts]
    if share:
        a, b = 1.75 * sx, 1.4 * sz
        pts = [(x + (a * math.sin(math.radians(d)) - x) * share, z + (zc + b * math.cos(math.radians(d)) - z) * share)
               for (x, z), d in zip(pts, ANGLES)]
    return [(x, y, z) for x, z in mirror_half(pts)]


def hring(y, sxu, sxl, szl, to, t):
    """A spine ring: the roof flat (x to 0.65, z = ROOF) is the same everywhere; the shoulder and wall scale by sxu, the
    belly by sxl and szl (pivot at the roof)."""
    pts = [(x + (u - x) * t, z + (w - z) * t) for (x, z), (u, w) in zip(HALF, to)]
    out = []
    for i, (x, z) in enumerate(pts):
        if i < 2:
            out.append((x, z))
        elif i < 4:
            out.append((x * sxu, z))
        else:
            out.append((x * sxl, ROOF - (ROOF - z) * szl))
    return [(x, y, z) for x, z in mirror_half(out)]


def trim(s, i):
    return GREEN if i in TOP else RED


def top_segs(n):
    k = n // 4 - 1
    return {k - 1, k, k + 1} if n >= 16 else {k}


def sweep(bm, color, stations, n=12, p=0.5, col=None, cap0=RED, cap1=RED):
    """A tube along a path. A station is (x, y, z, a, b[, p]): half size a sideways, b up; p < 1 is boxier.
    Rings stand across the path (bends are mitred). Returns the faces like body()."""
    pts = [Vector(s[:3]) for s in stations]
    rings = []
    for i, s in enumerate(stations):
        d0 = (pts[i] - pts[i - 1]).normalized() if i else None
        d1 = (pts[i + 1] - pts[i]).normalized() if i < len(pts) - 1 else None
        t = (d0 + d1).normalized() if d0 is not None and d1 is not None else (d0 if d0 is not None else d1)
        u = t.cross(Vector((0, 0, 1)))
        u = u.normalized() if u.length > 1e-3 else Vector((1, 0, 0))
        v = u.cross(t)
        a, b = s[3], s[4]
        if d0 is not None and d1 is not None:
            a /= max(t.dot(d1), 0.5)
        e = s[5] if len(s) > 5 else p
        f = lambda c: math.copysign(abs(c) ** e, c)
        rings.append([pts[i] + u * (a * f(math.cos(th))) + v * (b * f(math.sin(th)))
                      for th in (math.pi / n + k * 2 * math.pi / n for k in range(n))])
    green = top_segs(n)
    return body(bm, color, rings, col or (lambda s, i: GREEN if i in green else RED), cap0, cap1)


# ── cab ──────────────────────────────────────────────────────────────────────
# (y, sx, sz, zc, box, share) per station; the first is the joint section itself
CABS = {
    "A": [(0, 1, 1, 0, 0, 0), (2.4, 1.45, 1.5, .05, 0, .55), (3.8, 1.55, 1.55, .05, 0, .92),
          (5.2, 1.5, 1.5, 0, 0, 1), (6.7, 1.35, 1.3, -.1, 0, 1), (8.2, 1.05, 1.0, -.2, 0, 1), (9.4, .7, .65, -.3, 0, 1),
          (10.4, .32, .3, -.35, 0, 1)],
    "B": [(0, 1, 1, 0, 0, 0), (2.2, 1.7, 1.55, .35, 0, 0), (3.4, 1.85, 1.75, .55, 0, 0), (5.4, 1.85, 1.75, .55, 0, 0),
          (6.6, 1.85, 1.75, .55, 0, 0)],
    "C": [(0, 1, 1, 0, 0, 0), (3.2, 1.2, 1.1, .1, 0, .5), (5.0, 1.15, 1.05, .05, 0, .85),
          (7.0, 1.0, .95, 0, 0, 1), (9.0, .82, .78, -.05, 0, 1), (11.0, .58, .55, -.1, 0, 1), (12.3, .3, .28, -.12, 0, 1)],
}


def cab(shape, tier, side):
    bm, color = start()
    rings = [ring(y, sx, sz, zc, BOXY, bx, sh) for y, sx, sz, zc, bx, sh in CABS[shape]]
    seg = body(bm, color, rings, trim)
    mounts = []

    def panes(rows, cols, d=0.08):
        """Glass panes on the right, mirrored to the left."""
        for c in (cols, [13 - i for i in cols]):
            recess(bm, color, [seg[s, i] for s in rows for i in c], 0.09, d)

    def across(rows, cols=(13, 0)):
        recess(bm, color, [seg[s, i] for s in rows for i in cols], 0.09, 0.08)

    if shape == "A":        # B-29 glasshouse: large panes, and the glass runs to the tip (at most 10 panes)
        for rows in ((2, 3), (4, 5)):
            across(rows)
            panes(rows, (1, 2))
        recess(bm, color, [seg[6, i] for i in range(14)] + [seg["cap1"]], 0.09, 0.07)       # the whole nose is glass
        if tier >= 2:       # long side windows
            panes((1, 2, 3), (3,))
        if tier >= 3:       # roof skylights
            across((0, 1), (13, 0, 1, 12))
    elif shape == "B":      # wheelhouse: wide windscreen on the sloped front, side windows; a push bumper below
        R = seg["verts"][-1]
        ye = CABS["B"][-1][0]
        W, A = 1.7 * CABS["B"][-1][1], 0.65 * CABS["B"][-1][1]
        e = cut(bm, R[3], R[11])               # the lower half of the front is the bumper
        va = bmesh.utils.edge_split(e, R[3], (W - A) / (2 * W))[1]
        vb = bmesh.utils.edge_split(bm.edges.get((R[11], va)), R[11], (W - A) / (W + A))[1]
        bm.normal_update()
        for u, v in ((va, R[6]), (vb, R[8])):
            f = [f for f in bm.faces if u in f.verts and v in f.verts and len(f.verts) > 5 and f.normal.y > 0.9][0]
            bmesh.utils.face_split(f, u, v)
        cells = [f for f in bm.faces if all(abs(v.co.y - ye) < 1e-4 for v in f.verts) and f.calc_center_median().z < 0.5]
        bm.normal_update()
        wind = [f for f in bm.faces if all(abs(v.co.y - ye) < 1e-4 for v in f.verts) and f.calc_center_median().z >= 0.5]
        recess(bm, color, wind + [seg[3, i] for i in (1, 2, 11, 12)], 0.28, 0.25)     # one wide wrap windscreen
        panes((2,), (2, 3))
        panes((3,), (3,))
        base = step(bm, color, cells, RED, (0, 0.9, 0), (1.06, 1, 1.12))              # the bumper base
        mid = [f for f in base if abs(f.calc_center_median().x) < 0.1][0]
        pads = [f for f in base if f is not mid]
        for pad in pads:                                  # rubber pads: forward, chamfered corners
            c = step(bm, color, [pad], GREEN, (0, 0.5, 0), (0.92, 1, 0.94))
            c = step(bm, color, c, GREEN, (0, 0.14, 0), (0.8, 1, 0.86))
            paint(color, c, GREEN)
        bmesh.ops.inset_region(bm, faces=[mid], thickness=0.25, depth=0, use_even_offset=True)
        paint(color, [mid], RED)
        oval([mid], 0.3, 0.3, flat=True)                              # the gun port: a round socket between the pads
        zc = centre_of([mid]).z
        caps = step(bm, color, [mid], GREEN, (0, 0.3, 0), (1, 1, 1))
        bmesh.ops.inset_region(bm, faces=caps, thickness=0.12, depth=0, use_even_offset=True)
        paint(color, caps, RED)
        step(bm, color, caps, GREEN, (0, -0.25, 0), (0.9, 1, 0.9))
        mounts.append(dict(id="cab_gimbal", type="gimbal", size=size_of("small", tier), pos=(0, ye + 0.9 + 0.3, zc)))
        if tier >= 2:
            panes((0, 1), (3,))
        if tier >= 3:
            across((2, 3), (13, 0))
    else:                   # long bullet: glass tip and a flight deck canopy
        for r in (3, 4):
            across((r,))
            panes((r,), (1, 2))
        across((5,))
        panes((5,), (1, 2))
        recess(bm, color, [seg["cap1"]], 0.05, 0.05)
        if tier >= 2:
            panes((0, 1, 2), (3,))
        if tier >= 3:
            panes((1, 2), (5,))
    return bm, (0.0,), mounts


# ── hull: the spine ──────────────────────────────────────────────────────────
# (y, sxu, sxl, szl, to, t): stations only where the form changes
HULLS = {
    "A": [(-9.5, 1, 1, 1, BOXY, 0), (-8.5, 1, 1, 1, BOXY, .6), (-6.4, 1, 1, 1, BOXY, 1), (-2.8, 1, 1, 1.08, BOXY, 1),
          (2.8, 1, 1, 1.08, BOXY, 1), (6.4, 1, 1, 1, BOXY, 1), (8.5, 1, 1, 1, BOXY, .6), (9.5, 1, 1, 1, BOXY, 0)],
    "B": [(-9.5, 1, 1, 1, BOXY, 0), (-8.5, 1.2, 1.2, 1.1, BOXY, .3), (-6.4, 1.3, 1.3, 1.15, BOXY, .3),
          (-2.8, 1.3, 1.32, 1.22, BOXY, .3), (0, 1.3, 1.36, 1.3, BOXY, .3), (2.8, 1.3, 1.32, 1.22, BOXY, .3),
          (6.4, 1.3, 1.3, 1.15, BOXY, .3), (8.5, 1.2, 1.2, 1.1, BOXY, .3), (9.5, 1, 1, 1, BOXY, 0)],
    "C": [(-9.5, 1, 1, 1, ROUND, 0), (-8.5, .8, .85, .96, ROUND, 1), (-6.4, .72, .76, .94, ROUND, 1),
          (-2.8, .7, .66, .88, ROUND, 1), (0, .66, .6, .8, ROUND, 1), (2.8, .7, .66, .88, ROUND, 1),
          (6.4, .72, .76, .94, ROUND, 1), (8.5, .8, .85, .96, ROUND, 1), (9.5, 1, 1, 1, ROUND, 0)],
}


def hull(shape, tier, side):
    bm, color = start()
    st = HULLS[shape]
    Y = [s[0] for s in st]
    seg = body(bm, color, [hring(*s) for s in st], trim)
    rows = lambda lo, hi: [r for r in range(len(Y) - 1) if Y[r] >= lo - 1e-6 and Y[r + 1] <= hi + 1e-6]
    if tier >= 2:           # service windows in the wall between the saddles
        for i in (3, 10):
            recess(bm, color, [seg[s, i] for s in rows(-2.8, 2.8)])
    if tier >= 3:           # roof hatches fore and aft of the rig seat
        for r in (1, len(Y) - 3):
            recess(bm, color, [seg[r, i] for i in TOP], 0.14, 0.1, GREEN)
    for lo, hi in ((-6.4, -2.8), (2.8, 6.4)):      # saddles: the same outer face on every hull shape
        for cols, sign in (((2, 3, 4), 1), ((9, 10, 11), -1)):
            faces = [seg[s, i] for s in rows(lo, hi) for i in cols]
            zs = [v.co.z for f in faces for v in f.verts]
            z0, z1 = min(zs), max(zs)
            pull(bm, color, faces, RED, lambda c, sign=sign, z0=z0, z1=z1:
                 Vector((sign * S0, c.y, -SEAT_H + (c.z - z0) / (z1 - z0) * 2 * SEAT_H)))
    return bm, (-END, END), []


# ── engine: the stern ────────────────────────────────────────────────────────
# (y, sx, sz, box)
STERNS = {
    "A": [(0, 1, 1, 0), (-2.6, 1.55, 1.08, 0), (-4.0, 1.78, 1.1, 0), (-5.0, 1.75, 1.02, 0)],
    "B": [(0, 1, 1, 0), (-2.8, 1.45, 1.5, .8), (-5.2, 1.5, 1.55, 1)],
    "C": [(0, 1, 1, 0), (-2.5, 1.1, .95, 0), (-4.5, 1.45, .9, 0), (-6.0, 1.5, .76, 0)],     # the last ring: END_C
}
END_C = [(0, 1.35), (.9, 1.35), (1.6, .72), (2.7, .62), (2.7, -.62), (1.6, -.72), (.9, -1.35), (0, -1.35)]


def engine(shape, tier, side):
    bm, color = start()
    rings = [ring(y, sx, sz, 0, BOXY, bx) for y, sx, sz, bx in STERNS[shape]]
    if shape == "C":        # the last ring is its own shape: a tall centre for the bell, low wings for the jets
        rings[-1] = [(x, STERNS[shape][-1][0], z) for x, z in mirror_half(END_C)]
    seg = body(bm, color, rings, trim)
    R = seg["verts"][-1]
    ye = STERNS[shape][-1][0]
    bm.verts.ensure_lookup_table()
    bm.edges.ensure_lookup_table()

    def halve_all(cells):       # every edge of the cells once: 6 points become 12
        pairs = {frozenset(e.verts) for f in cells for e in f.edges}
        for p in pairs:
            a, b = tuple(p)
            bmesh.utils.edge_split(bm.edges.get((a, b)), a, 0.5)

    if shape == "A":        # two bells, each 45 percent of the stern width, one in each half of the wall
        cut(bm, R[0], R[7])
        split_edge(bm, R[0], R[7], 5)
        for f in plate(bm, ye):
            nozzle12(bm, color, f, 1.3, 1.0, 0.5, 1.6)
    elif shape == "B":      # four, in a square, they fill the stern
        mr = split_edge(bm, R[3], R[4], 2)[0]
        ml = split_edge(bm, R[10], R[11], 2)[0]
        cut(bm, R[0], R[7])
        c = split_edge(bm, R[0], R[7], 2)[0]
        for m in (mr, ml):
            f = [f for f in plate(bm, ye) if m in f.verts and c in f.verts][0]
            bmesh.utils.face_split(f, c, m)
        cells = plate(bm, ye)
        halve_all(cells)
        for f in plate(bm, ye):
            nozzle12(bm, color, f, 1.0, 1.0, 0.5, 1.5)
    else:                   # one bell (2.4 m) and two jets (1.2 m), all in one fairing
        cuts = []
        for a, b, near in ((R[1], R[2], R[1]), (R[6], R[5], R[6]), (R[13], R[12], R[13]), (R[8], R[9], R[8])):
            fac = (1.3 - abs(near.co.x)) / abs(a.co.x - b.co.x)
            cuts.append(bmesh.utils.edge_split(bm.edges.get((a, b)), near, fac)[1])
        for u, v in ((cuts[0], cuts[1]), (cuts[2], cuts[3])):
            f = [f for f in plate(bm, ye) if u in f.verts and v in f.verts][0]
            bmesh.utils.face_split(f, u, v)
        cells = plate(bm, ye)
        halve_all([f for f in cells if abs(sum(v.co.x for v in f.verts) / len(f.verts)) > 1.3])
        for f in plate(bm, ye):
            big = abs(sum(v.co.x for v in f.verts) / len(f.verts)) < 1.3
            nozzle12(bm, color, f, 1.2 if big else 0.6, 1.2 if big else 0.9, 0.6 if big else 0.4, 1.8 if big else 1.2)
    if tier >= 2:           # stern wings out of the side walls
        span, sweep_ = {2: (2.2, 1.6), 3: (3.8, 2.8)}[tier]
        y0 = STERNS[shape][1][0]
        for sign, i in ((1, 3), (-1, 10)):
            pull(bm, color, [seg[1, i]], GREEN,
                 lambda c, sign=sign: Vector((c.x + sign * span, y0 - sweep_ + (c.y - y0) * 0.4, c.z * 0.35)))
    return bm, (0.0,), []


# ── holds: the load pairs (built on the right; the left one is mirrored) ─────
ROOT = (-0.1, 0, 0, SEAT_LEN, SEAT_H)      # every sweep load starts with this ring, 10 cm inside the saddle


def arm_path():
    """The folded tow arm: out of the saddle, then forward past the cab, the claw turns in."""
    return [ROOT, (1.5, 0.5, 0, 1.4, 1.1), (3.0, 2.2, 0, 1.0, 1.05),
            (3.1, 5.0, 0, .95, 1.0), (3.05, 9.4, 0, .85, .9), (2.7, 11.8, 0, .8, .85), (2.15, 12.8, 0, .72, .78)]


def hold(shape, tier, side, aft):
    bm, color = start()
    mounts = []
    sgn = 1 if side == "R" else -1
    sid = side.lower()
    if shape == "A":                    # containers: square fore, long aft
        L = 4.6 if aft else 3.4                     # half length (along the spine); the gap between the pair is 1.2 m
        H = 1.45 if aft else 1.5
        seg = sweep(bm, color, [ROOT, (1.1, 0, 0, L, H), (4.6, 0, 0, L, H), (5.1, 0, 0, L - .35, H - .22)], n=16, p=0.3)
        for i, k in ((5, 0.86), (4, 0.95), (6, 0.95)):    # the front top edge (toward the cab) is rounded more
            for r in (1, 2, 3):
                v = seg["verts"][r][i]
                v.co.y, v.co.z = v.co.y * k, v.co.z * k
        recess(bm, color, [seg[1, 15], seg[1, 0]], 0.2, 0.1, RED)                   # a door panel in the aft face
        if tier >= 2:
            recess(bm, color, [seg["cap1"]], 0.22, 0.16, RED)
        if tier >= 3:
            recess(bm, color, [seg[1, i] for i in (1, 2)], 0.2, 0.1, RED)
        if aft:
            mounts.append(dict(id=f"afthold_{sid}_partial", type="partial_turret", size=size_of("small", tier),
                               at=(sgn * 2.4, -2.4), yaw=180))
    elif shape == "B" and not aft:      # folded tow arm with a grapple claw
        path = arm_path()
        if tier >= 3:
            path = path[:-1] + [(2.5, 12.4, 0, .85, .85), (2.2, 13.4, 0, .8, .8), (2.1, 14.1, 0, .72, .75)]
        seg = sweep(bm, color, path, n=16, p=0.45)
        recess(bm, color, [seg["cap1"]], 0.22, 0.2, GREEN, RED)       # the cutter port
        last = path[-1]
        mounts.append(dict(id=f"forehold_{sid}_fixed", type="fixed", size=size_of("medium", tier),
                           pos=(sgn * last[0], last[1] + 0.05, last[2])))
        if tier >= 2:
            recess(bm, color, [seg[r, 15] for r in (3, 4)], 0.18, 0.1)
    elif shape == "B":                  # big swivel drive pod: a drum with a nozzle out of its stern, collar out of its side
        c = (3.3, 0.0)
        z = [-1.2, -0.8, -0.2, 0.8, 1.3, 1.6]
        r = [2.0, 2.7, 2.9, 2.9, 2.5, 1.7]
        seg = sweep(bm, color, [(c[0], c[1], zz, rr, rr, 1) for zz, rr in zip(z, r)], n=20, col=lambda s, i: GREEN if s >= 3 else RED)
        # root: the faces of the inner flank, pulled to the saddle plane
        pull(bm, color, [seg[rw, i] for rw in (1, 2, 3) for i in (8, 9, 10)], RED,
             lambda co: Vector((-0.1, max(-SEAT_LEN, min(SEAT_LEN, co.y)), max(-SEAT_H, min(SEAT_H, co.z)))))
        aftf = [seg[rw, i] for rw in (1, 2, 3) for i in (3, 4, 5)]
        ys = [v.co.y for f in aftf for v in f.verts]
        y0 = sum(ys) / len(ys)
        for f in aftf:
            for v in f.verts:
                v.co.y = y0
        nozzle(bm, color, aftf, 0.7, 0.62, 2.4, 1.0)
        if tier >= 3:       # a tail fin on the pod roof, out of its rear
            pull(bm, color, [seg[4, i] for i in (3, 4, 5)], GREEN, lambda co: Vector((co.x, co.y * 0.9 - 0.9, co.z + 0.8)))
        if tier >= 2:       # the swivel ring on the pod roof
            recess(bm, color, [seg[4, i] for i in range(20) if not (tier >= 3 and i in (3, 4, 5))], 0.1, 0.08, GREEN, RED)
    else:                               # slim tanks (forehold short, afthold long with fins), collar out of the inner flank
        half = 4.4 if aft else 4.0
        x = 1.4
        st = [(x, -half, 0, .3, .3), (x, -half + 1.0, 0, .95, 1.0), (x, -1.4, 0, 1.1, 1.15), (x, 1.4, 0, 1.1, 1.15),
              (x, half - 1.0, 0, .95, 1.0), (x, half, 0, .3, .3)]
        seg = sweep(bm, color, st, n=12, p=0.8)
        flank = [seg[rw, i] for rw in (1, 2, 3) for i in (4, 5, 6)]       # the inner flank grows into a pylon on the saddle
        ys = [abs(v.co.y) for f in flank for v in f.verts]
        zs = [abs(v.co.z) for f in flank for v in f.verts]
        ky, kz = SEAT_LEN / max(ys), SEAT_H / max(zs)
        pull(bm, color, flank, RED, lambda co: Vector((-0.1, co.y * ky, co.z * kz)))
        if aft:
            span = 1.1 + 0.4 * (tier - 1)
            pull(bm, color, [seg[1, i] for i in (0, 11)], GREEN, lambda co: Vector((co.x + span, co.y - 0.9, co.z * 0.3)))
            mounts.append(dict(id=f"afthold_{sid}_partial", type="partial_turret", size=size_of("small", tier),
                               at=(sgn * x, -2.9), yaw=180))
        if tier >= 2:
            recess(bm, color, [seg[2, 1]], 0.1, 0.08, RED)
        if tier >= 3:
            recess(bm, color, [seg[3, 1]], 0.1, 0.08, RED)
    return bm, (), mounts


def forehold(shape, tier, side):
    return hold(shape, tier, side, False)


def afthold(shape, tier, side):
    return hold(shape, tier, side, True)


# ── rig: on the roof seat (local z = 0 is the spine top, parts start 5 cm inside it) ─────────────────────
def rig(shape, tier, side):
    bm, color = start()
    mounts = []
    if shape == "A":        # gantry crane: a post on the roof seat; the beam grows out of its sides over the loads
        post = sweep(bm, color, [(0, 0, -0.05, .5, 2.0), (0, 0, .9, .8, 1.3), (0, 0, 1.9, 1.0, 1.1)], n=12, p=0.5,
                     col=lambda s, i: RED)
        for f in pick(bm, post, (0,), (0, 1, .3), 0.3) + pick(bm, post, (0,), (0, -1, .3), 0.3):
            paint(color, [f], GREEN)
        if tier >= 2:       # an operator booth: a window on the post front and back
            recess(bm, color, pick(bm, post, (1,), (0, 1, 0), 0.5), 0.08, 0.06)
            recess(bm, color, pick(bm, post, (1,), (0, -1, 0), 0.5), 0.08, 0.06)
        if tier >= 3:       # and a lower one
            recess(bm, color, pick(bm, post, (0,), (0, 1, 0), 0.3), 0.08, 0.06)
            recess(bm, color, pick(bm, post, (0,), (0, -1, 0), 0.3), 0.08, 0.06)
        ends = []
        for sign in (1, -1):    # the beam tapers toward both ends (the loads are 7.2 m out); a hoist block hangs under each
            caps = pick(bm, post, (1,), (sign, 0, 0), 0.6)
            for off, scale in ((1.8, (1, .92, .92)), (1.8, (1, .88, .88)), (1.4, (1, .82, .8)), (1.2, (1, .74, .7)), (.4, (1, .55, .5))):
                caps = step(bm, color, caps, RED, (off * sign, 0, 0), scale)
            ends.append(sign)
        bm.normal_update()
        for sign in ends:
            low = [f for f in bm.faces if f.normal.z < -0.5 and 5.0 < sign * f.calc_center_median().x < 7.4]
            for f in low:
                c = step(bm, color, [f], GREEN, (0, 0, -0.5), (0.6, 0.5, 1))
                step(bm, color, c, RED, (0, 0, -0.15), (0.8, 0.8, 1))
        mounts.append(dict(id="rig_full", type="full_turret", size=size_of("medium", tier), at=(0, 0)))
    elif shape == "B":      # winch house on the spine; the mast grows out of its roof
        st = [(0, -2.6, .55, .5, .6), (0, -2.1, .9, 1.2, .95), (0, -1.3, 1.0, 1.5, 1.05), (0, 1.2, 1.0, 1.5, 1.05),
              (0, 2.0, .85, 1.2, .9), (0, 2.5, .6, .6, .65)]
        seg = sweep(bm, color, [(x, y, zc, a, b) for x, y, zc, a, b in st], n=12, p=0.45)
        recess(bm, color, pick(bm, seg, (3, 4), (0, 1, .5), 0.4), 0.1, 0.08)          # windscreen
        if tier >= 2:       # side windows
            recess(bm, color, [seg[2, 11]], 0.1, 0.08)
            recess(bm, color, [seg[2, 5]], 0.1, 0.08)
        if tier >= 3:       # a second pair at the rear
            recess(bm, color, [seg[1, 11]], 0.1, 0.08)
            recess(bm, color, [seg[1, 5]], 0.1, 0.08)
        top = [f for f in pick(bm, seg, (2,), (0, 0, 1), 0.7)]
        bmesh.ops.inset_region(bm, faces=top, thickness=0.2, depth=0, use_even_offset=True)
        h = 1.0 if tier < 3 else 1.3          # the mast folds back at 45 degrees out of a winch drum
        caps = step(bm, color, top, RED, (0, -0.5, 0.12), (1.0, 0.5, 1))                # the drum bed
        caps = step(bm, color, caps, GREEN, (0, 0, 0.55), (1.0, 1.0, 1))                 # the drum
        caps = step(bm, color, caps, RED, (0, 0, 0.08), (1.25, 1.25, 1))                 # its flange
        bmesh.ops.inset_region(bm, faces=caps, thickness=0.12, depth=0, use_even_offset=True)
        caps = step(bm, color, caps, GREEN, (0, 0, 0.12), (0.85, 0.8, 1))                  # the hub the mast stands on
        for k, sc in enumerate(((.95, .95), (.92, .92), (.9, .9))):                          # 45 degrees: as far back as up
            caps = step(bm, color, caps, RED, (0, -h, h), (sc[0], sc[1], 1))
        caps = step(bm, color, caps, RED, (0, -0.2, 0.2), (2.2, 2.2, 1))                  # crown block
        caps = step(bm, color, caps, RED, (0, -0.25, 0.25), (0.8, 0.8, 1))
        mounts.append(dict(id="rig_full", type="full_turret", size=size_of("small", tier), at=(0, 1.2)))
    else:                   # crew deck: a glazed lounge on the spine
        st = [(0, -3.5, .35, .4, .4), (0, -2.8, .7, 1.2, .75), (0, -1.4, .85, 1.75, .9), (0, 1.6, .85, 1.8, .9),
              (0, 2.9, .7, 1.3, .75), (0, 3.6, .45, .55, .5)]
        seg = sweep(bm, color, st, n=16, p=0.55)
        for r in (1, 2, 3):          # wrap-around side glass
            recess(bm, color, [seg[r, i] for i in (1, 2)], 0.08, 0.07)
            recess(bm, color, [seg[r, i] for i in (5, 4)], 0.08, 0.07)
        recess(bm, color, pick(bm, seg, (4,), (0, 1, .3), 0.4), 0.08, 0.07)           # windscreen
        if tier >= 2:       # a roof skylight
            recess(bm, color, [seg[r, 3] for r in (2, 3)], 0.1, 0.08)
        if tier >= 3:       # a lower window line
            recess(bm, color, [seg[r, 0] for r in (2, 3)], 0.07, 0.06)
            recess(bm, color, [seg[r, 6] for r in (2, 3)], 0.07, 0.06)
        mounts.append(dict(id="rig_partial", type="partial_turret", size=size_of("medium", tier), at=(0, -1.9), yaw=180))
    return bm, (), mounts


# ── turret ───────────────────────────────────────────────────────────────────
def turret(width):
    """Low sleek turret: ring, then a wedge head. No barrels. Returns the mesh and the hardpoint place."""
    bm, color = start()
    ringf = lambda r, z: [(r * math.cos(a), r * math.sin(a), z)
                          for a in (math.pi / 10 + i * math.pi / 5 for i in range(10))]
    body(bm, color, [ringf(1.5, -0.3), ringf(1.5, 0.02), ringf(1.2, 0.14), ringf(1.1, 0.22), ringf(0.95, 0.34)], lambda s, i: GREEN if s == 1 else RED)
    head = [[(-w, y, lo), (w, y, lo), (w * 0.7, y, hi), (-w * 0.7, y, hi)]
            for y, w, lo, hi in ((-0.95, 0.6, 0.3, 0.75), (-0.4, 0.8, 0.3, 0.95), (0.5, 0.6, 0.3, 0.85), (1.15, 0.28, 0.4, 0.62))]
    body(bm, color, head, lambda s, i: RED)
    k = width / 3.0       # the low ring is the full width
    bmesh.ops.scale(bm, verts=bm.verts, vec=(k, k, k))
    return bm, (0, 1.5 * k, 0.7 * k)


# ── finishing ────────────────────────────────────────────────────────────────
def to_mesh(name, bm, color, flip=False):
    if flip:
        for v in bm.verts:
            v.co.x = -v.co.x
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    open_edges = [e for e in bm.edges if len(e.link_faces) != 2]
    assert not open_edges, f"{name}: {len(open_edges)} open edges"
    bm.normal_update()
    bent = [f for f in bm.faces if len(f.verts) > 3 and
            max(abs((v.co - f.calc_center_median()).dot(f.normal)) for v in f.verts) > 0.04]
    if bent:        # a quad that is not flat becomes two triangles
        bmesh.ops.triangulate(bm, faces=bent, quad_method="SHORT_EDGE")
        bm.normal_update()
    tint = {f: tuple(round(c) for c in f.loops[0][color]) for f in bm.faces}
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        a, b = e.link_faces
        angle = e.calc_face_angle(math.pi)
        soft = tint[a] == tint[b] and tint[a] in (GREEN, YELLOW) and angle < math.radians(50)
        e.smooth = soft or angle < math.radians(SHARP)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(MATERIAL)
    me.color_attributes.active_color_index = me.color_attributes.render_color_index = 0
    return me


def joint_normals(me, planes):
    """The same normals on every joint face edge, so that the shading does not break between parts."""
    edge_n = []
    for i, (x, z) in enumerate(JOINT):
        x2, z2 = JOINT[(i + 1) % len(JOINT)]
        n = Vector((-(z2 - z), 0, x2 - x)).normalized()
        if n.x * (x + x2) + n.z * (z + z2) < 0:
            n = -n
        edge_n.append(n)
    normals = [Vector(n.vector) for n in me.corner_normals]
    for p in me.polygons:
        if abs(p.normal.y) > 0.9:
            continue
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            if not any(abs(co.y - y) < 0.01 for y in planes):
                continue
            for i, (x, z) in enumerate(JOINT):
                if abs(co.x - x) < 0.01 and abs(co.z - z) < 0.01:
                    a, b = edge_n[i - 1], edge_n[i]
                    normals[li] = (a + b).normalized() if a.angle(b) < math.radians(SHARP) else \
                        max((a, b), key=Vector(p.normal).dot)
    me.normals_split_custom_set(normals)


def link(name, data=None, parent=None, loc=(0, 0, 0), yaw=0):
    ob = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent, ob.location = parent, loc
    ob.rotation_euler = (0, 0, math.radians(yaw))
    return ob


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    global MATERIAL
    MATERIAL = bpy.data.materials.new("kit")
    MATERIAL.use_nodes = True
    attr = MATERIAL.node_tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Color"
    MATERIAL.node_tree.links.new(attr.outputs["Color"], MATERIAL.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    turrets = {}
    for size, width in TURRET_W.items():
        bm, hp = turret(width)
        turrets[size] = (to_mesh(f"turret_{size}", bm, bm.loops.layers.color["Color"]), hp)
    made = {}
    for vid in IDS:
        shape, tier = vid[0], int(vid[1:])
        for part, make, sides in (("hull", hull, ("",)), ("cab", cab, ("",)), ("engine", engine, ("",)),
                                  ("forehold", forehold, ("L", "R")), ("afthold", afthold, ("L", "R")),
                                  ("rig", rig, ("",))):
            for side in sides:
                name = f"{part}_{side + '_' if side else ''}{vid}"
                bm, planes, mounts = make(shape, tier, side or "R")
                me = to_mesh(name, bm, bm.loops.layers.color["Color"], flip=side == "L")
                if planes:
                    joint_normals(me, planes)
                ob = link(name, me)
                made[name] = [(m["id"], m["size"]) for m in mounts]
                if part == "hull":
                    for mark, loc in (("cab", (0, END, 0)), ("engine", (0, -END, 0)), ("hold_fl", (-S0, SEAT_Y, 0)),
                                      ("hold_fr", (S0, SEAT_Y, 0)), ("hold_al", (-S0, -SEAT_Y, 0)),
                                      ("hold_ar", (S0, -SEAT_Y, 0)), ("rig", (0, 0, ROOF))):
                        link(f"Mount_{mark}__{name}", None, ob, loc)
                else:
                    link(f"Mount_hull__{name}", None, ob)
                tree = BVHTree.FromPolygons([v.co for v in me.vertices], [p.vertices for p in me.polygons])
                for m in mounts:
                    msize = m["size"]
                    mesh, hp = turrets[msize]
                    if "pos" in m:          # fixed and gimbal mounts: a port on the outline, not on a turret
                        link(f"HardpointEmpty_{m['id']}_{msize}__{name}", None, ob, (-m["pos"][0] if side == "L" else m["pos"][0],
                                                                                   m["pos"][1], m["pos"][2]))
                        continue
                    x, y = m["at"]
                    z = tree.ray_cast(Vector((x, y, 40)), Vector((0, 0, -1)))[0].z + 0.3 * TURRET_W[msize] / 3.0
                    t = link(f"turret_{m['id']}__{name}", mesh, ob, (x, y, z), m.get("yaw", 0))
                    link(f"HardpointEmpty_{m['id']}_{msize}__{name}", None, t, hp)
    os.makedirs(DIR, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=DIR + "kit.blend")
    tris = {}
    for o in bpy.data.objects:
        if o.type == "MESH" and not o.name.startswith("turret_"):
            tris[o.name] = sum(len(p.vertices) - 2 for p in o.data.polygons)
    print("TRIS max per part", max(tris.values()), "tier 3 sum of one ship", {s: sum(
        v for k, v in tris.items() if k.endswith(f"{s}03") and not k.split("_")[-2] == "R") for s in "ABC"})
    return made


IDS = [f"{s}{t:02d}" for s in "ABC" for t in (1, 2, 3)]


# ── ship data ────────────────────────────────────────────────────────────────
def slot(name, categories, size="medium"):
    return {"id": name, "categories": categories.split(), "size": size}


# part -> shape: (kind, hp, mass, power, price of tier 1, stats, [slots of tier 1, added at 2, added at 3])
# A pair: one side. Module slots and the pair price are split as in the Runabout.
PARTS = {
    "hull": {
        "A": ("freighter", 220, 1800, 6, 14000, {"cargo_volume": 120},
              [[slot("hull_shield", "shield", "large"), slot("hull_cargo", "cargo", "large")],
               [slot("hull_utility", "utility")], [slot("hull_cargo_2", "cargo", "large")]]),
        "B": ("tug", 280, 2200, 7, 16000, {"cargo_volume": 40, "thruster_force": 20000, "max_torque": 2000},
              [[slot("hull_shield", "shield", "large"), slot("hull_utility", "utility")],
               [slot("hull_cargo", "cargo")], [slot("hull_utility_2", "utility")]]),
        "C": ("express", 180, 1500, 8, 17000,
              {"cargo_volume": 60, "max_speed": 20, "power_capacity": 60, "power_regen": 8},
              [[slot("hull_shield", "shield", "large"), slot("hull_utility", "utility")],
               [slot("hull_sensor", "sensor")], [slot("hull_utility_2", "utility")]]),
    },
    "cab": {
        "A": ("freighter", 60, 350, 4, 5000, {}, [[slot("cab_sensor", "sensor")], [slot("cab_utility", "utility")], []]),
        "B": ("tug", 80, 450, 5, 6000, {"max_torque": 1500},
              [[slot("cab_sensor", "sensor"), slot("cab_utility", "utility")], [], []]),
        "C": ("express", 50, 300, 5, 6500, {"power_regen": 6, "max_speed": 10},
              [[slot("cab_sensor", "sensor")], [slot("cab_sensor_2", "sensor")], [slot("cab_cargo", "cargo")]]),
    },
    "engine": {
        "A": ("freighter", 90, 500, 16, 9000, {"thruster_force": 80000},
              [[slot("engine_boost", "boost", "large")], [], [slot("engine_utility", "utility")]]),
        "B": ("tug", 110, 700, 20, 13000, {"thruster_force": 130000, "max_torque": 5000, "max_speed": -20},
              [[slot("engine_boost", "boost", "large")], [slot("engine_utility", "utility")], []]),
        "C": ("express", 80, 450, 14, 11000, {"thruster_force": 60000, "max_speed": 30},
              [[slot("engine_boost", "boost", "large")], [], [slot("engine_boost_2", "boost")]]),
    },
    "forehold": {
        "A": ("freighter", 80, 500, 2, 3500, {"cargo_volume": 150},
              [[slot("forehold_cargo", "cargo", "large")], [slot("forehold_cargo_2", "cargo")], [slot("forehold_utility", "utility")]]),
        "B": ("tug", 90, 450, 3, 5000, {"max_torque": 1200},
              [[slot("forehold_utility", "utility")], [slot("forehold_sensor", "sensor")], [slot("forehold_cargo", "cargo")]]),
        "C": ("express", 45, 250, 2, 4500, {"cargo_volume": 70, "max_speed": 10},
              [[slot("forehold_utility", "utility")], [slot("forehold_sensor", "sensor")], [slot("forehold_cargo", "cargo")]]),
    },
    "afthold": {
        "A": ("freighter", 90, 600, 3, 4000, {"cargo_volume": 180},
              [[slot("afthold_cargo", "cargo", "large")], [slot("afthold_cargo_2", "cargo")], [slot("afthold_utility", "utility")]]),
        "B": ("tug", 120, 650, 6, 6000, {"cargo_volume": 20, "thruster_force": 25000, "max_torque": 1500},
              [[slot("afthold_boost", "boost")], [slot("afthold_utility", "utility")], [slot("afthold_cargo", "cargo")]]),
        "C": ("express", 50, 300, 3, 5000, {"cargo_volume": 60, "max_speed": 10, "max_torque": 1200},
              [[slot("afthold_utility", "utility")], [slot("afthold_sensor", "sensor")], [slot("afthold_cargo", "cargo")]]),
    },
    "rig": {
        "A": ("freighter", 70, 400, 4, 7000, {"cargo_volume": 40},
              [[slot("rig_cargo", "cargo")], [slot("rig_utility", "utility")], [slot("rig_cargo_2", "cargo")]]),
        "B": ("tug", 90, 450, 5, 8000, {"max_torque": 2000},
              [[slot("rig_utility", "utility")], [slot("rig_boost", "boost")], [slot("rig_utility_2", "utility")]]),
        "C": ("express", 60, 350, 5, 8500, {"power_regen": 8, "power_capacity": 20},
              [[slot("rig_sensor", "sensor")], [slot("rig_utility", "utility")], [slot("rig_sensor_2", "sensor")]]),
    },
}
TIER_PRICE = (1, 1.8, 3)
HP_TYPE = {"cab_gimbal": "gimbal", "forehold_l_fixed": "fixed", "forehold_r_fixed": "fixed",
           "afthold_l_partial": "partial_turret", "afthold_r_partial": "partial_turret",
           "rig_full": "full_turret", "rig_partial": "partial_turret"}


def entry(part, shape, tier, side, mounts):
    kind, hp, mass, power, price, stats, slots = PARTS[part][shape]
    up = tier - 1
    out = {"kind": kind, "tier": tier, "hp": round(hp * (1 + 0.15 * up)), "mass": round(mass * (1 + 0.05 * up)),
           "power_draw": power + (up * 0.5 if side else up), "price": round(price * TIER_PRICE[up])}
    for name, value in stats.items():      # a higher tier makes the good side of the role stronger
        out[name] = round(value * (1 + 0.25 * up) if value > 0 else value)
    found = [s for group in slots[:tier] for s in group]
    if found and side != "R_":
        out["module_slots"] = found
    if mounts:
        out["hardpoints"] = dict(mounts)
    return out


def write(made):
    part_stats, worst = {}, 0
    for part, shapes in PARTS.items():
        sides = ("L_", "R_") if part in ("forehold", "afthold") else ("",)
        worst += max(sum(entry(part, s, 3, side, made.get(f"{part}_{side}{s}03", []))["power_draw"] for side in sides)
                     for s in shapes)
        for vid in IDS:
            for side in sides:
                name = f"{part}_{side}{vid}"
                part_stats[name] = entry(part, vid[0], int(vid[1:]), side, made[name])
    ids = sorted(HP_TYPE)
    assert worst + 20 <= 240, worst
    data = {
        "base_stats": {"cargo_volume": 100, "hp": 150, "mass": 2000, "max_speed": 200, "linear_drag": 0.3, "angular_drag": 2,
                       "steering_brake": 0.7, "alignment_drag_base": 0.3, "thruster_force": 200000,
                       "torque_thrust_ratio": 0.28, "gyration_radius": 2.2, "max_torque": 14000, "power_capacity": 350,
                       "power_regen": 55},
        "part_stats": part_stats,
        "core_size": "large",
        "hardpoint_types": dict(HP_TYPE),
        "turret_arcs": {i: (360 if t == "full_turret" else 120) for i, t in HP_TYPE.items() if t.endswith("turret")},
        "default_loadout": {"weapons": {i: "pulse_laser" for i in ids}, "fire_groups": {i: [1] for i in ids},
                            "core": "core_civic_large", "modules": {"hull_shield": "shield_standard"}},
        "kit": {"parts_file": "kit.blend",
                "slots": [{"parts": p, "ids": IDS} for p in
                          ({"hull": "hull_%s"}, {"cab": "cab_%s"}, {"engine": "engine_%s"},
                           {"forehold_l": "forehold_L_%s", "forehold_r": "forehold_R_%s"},
                           {"afthold_l": "afthold_L_%s", "afthold_r": "afthold_R_%s"}, {"rig": "rig_%s"})],
                "joins": [["cab", "hull", "Mount_cab", "Mount_hull"], ["engine", "hull", "Mount_engine", "Mount_hull"],
                          ["forehold_l", "hull", "Mount_hold_fl", "Mount_hull"], ["forehold_r", "hull", "Mount_hold_fr", "Mount_hull"],
                          ["afthold_l", "hull", "Mount_hold_al", "Mount_hull"], ["afthold_r", "hull", "Mount_hold_ar", "Mount_hull"],
                          ["rig", "hull", "Mount_rig", "Mount_hull"]],
                "centre": True},
        "variants": {"civic_atlas_a": {"display_name": "Atlas", "rarity": "common", "kit_id": "kit:" + "-".join(["A01"] * 6)}},
        "assets": {},
        "effects": {"explosion": {"id": "explosion", "scale": 1.8}, "shield_hit": "shield_ripple"},
    }
    head = '''[gd_resource type="Resource" load_steps=2 format=3]

[ext_resource type="Script" path="res://core/resources/ShipDefinition.gd" id="1"]

[resource]
script = ExtResource("1")
ship_class = "civic_atlas"
display_name = "Atlas"
class_type = "frigate"
size_class = &"frigate"
description = "Civic Transit Union road train built from the kit (hull spine, cab, engine, fore and aft load pairs, roof rig). Part roles: freighter, tug, express. Numbers from assets/blender/shipgen/civic_atlas.py."
'''
    with open(DIR + "ship.tres", "w") as f:
        f.write(head + "".join(f"{k} = {json.dumps(v)}\n" for k, v in data.items()))
    print("BUILT", len(IDS) * 8 + len(IDS) * 0, "meshes; highest part power", worst)


write(build())

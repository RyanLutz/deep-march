"""Civic Transit Union Grand Tourer (corvette). Builds content/ships/civic_grand_tourer/kit.blend and ship.tres from
nothing. Safe to run again. Plan: docs/spec/system-shipgen/system-shipgen.md, "Civic Transit Union classes".
Slots (kit order): hull (lower hull), deck (upper hull), engine, prong L/R (fore sides), quarter L/R (aft sides).
Shapes A, B, C; tiers 01-03. A shape letter is one role on every part: A = patrol, B = courier, C = service.
    Blender -b --python civic_grand_tourer.py
Kit frame: +Y forward, +Z up. Parts are built in ship coordinates and moved so that their joint is at the origin.
Colour: red = primary, green = secondary (one stripe along the top of deck, hull and engine), yellow = glass,
blue = engine point.
One seat: the deck stands on the hull in the outline LOOP (same for every deck and hull) at the plane ZS. The hull
carries that outline as an edge loop, so the two layers meet in one crease. Every hull has the same aft section
(the engine seat) and the same half width at the prong seat; every engine begins with the hull's aft section.
"""
import json, math, os
import numpy as np
import bpy, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

DIR = os.path.abspath(os.path.dirname(__file__) + "/../../../content/ships/civic_grand_tourer") + "/"
RED, GREEN, YELLOW, BLUE = (1, 0, 0, 1), (0, 1, 0, 1), (1, 1, 0, 1), (0, 0, 1, 1)

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
MATERIAL = bpy.data.materials.new("civic_paint")

G0 = 0.9                     # half width of the green stripe at every joint (deck, hull aft, engine); 1.8 m across
ZS = 0.5                     # seat plane of the deck
ZB = -0.6                    # flat floor
CH = -0.05                   # chine height: the widest line of the ship, on hull, prongs and quarters
JOINT_Y = -6.0               # hull aft section = engine seat
ENGINE_Y = -12.0             # engine face = tail of the quarters
PRONG_AT = (3.3, 4.0, CH)    # origin of a prong part (hull coordinates)
QUARTER_AT = (3.3, -2.0, CH)
# The seat of the deck: these stations carry the same outline LOOP on the hull and on every deck.
SEAT_YS = [-5.4, -4.6, -3.4, -1.6, 0.6, 2.0, 4.2, 5.6, 6.4]
LOOP = {-5.4: 1.3, -4.6: 1.8, -3.4: 2.2, -1.6: 2.4, -0.6: 2.4, 0.6: 2.4, 1.2: 2.4, 2.0: 2.4, 3.1: 2.35, 4.2: 2.15,
        5.6: 1.7, 6.4: 1.3}
HW = [(-6.0, 2.6), (-4.5, 3.4), (-2.5, 3.45), (0.6, 3.0), (3.5, 3.4), (6.4, 3.4)]     # hull half width, all shapes
ENG_HW = [(-6.0, 2.6), (-9.5, 2.45), (-12.0, 2.2)]                                      # side line of every engine
FORE_SEAT, AFT_SEAT = 6.4, -5.4


def hw_of(y):
    pts = HW if y >= JOINT_Y else ENG_HW
    return float(np.interp(y, [p[0] for p in pts], [p[1] for p in pts]))


def lift_of(y):        # shoulder over the rear
    return float(np.interp(y, [-6, -5, -3.4, -2, -1], [0, 0.15, 0.28, 0.15, 0]))


def stripe(y, tip):    # green stripe half width: full to the end of the seat, then tapering to the bow tip
    return G0 if y <= FORE_SEAT else float(np.interp(y, [FORE_SEAT, tip], [G0, 0.2]))


def table(rows, y):
    """Linear interpolation of rows (y, v1, v2, ...) at y."""
    ys = [r[0] for r in rows]
    return [float(np.interp(y, ys, [r[k] for r in rows])) for k in range(1, len(rows[0]))]


# ── helpers ──────────────────────────────────────────────────────────────────
def paint(bm, color, faces, col):
    for f in faces:
        for loop_ in f.loops:
            loop_[color] = col


def ring_bm(rings, painter=None, back=True):
    """Closed tube through rings of equal size. Returns bm, colour layer, {(row, i): face, "front"/"back": cap, "v": rings}."""
    bm = bmesh.new()
    color = bm.loops.layers.color.new("Color")
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    n = len(vs[0])
    seg = {"v": vs}
    for s in range(len(vs) - 1):
        for i in range(n):
            f = seg[s, i] = bm.faces.new((vs[s][i], vs[s][(i + 1) % n], vs[s + 1][(i + 1) % n], vs[s + 1][i]))
            paint(bm, color, [f], (painter and painter(s, i)) or RED)
    seg["front"] = bm.faces.new(vs[0])
    paint(bm, color, [seg["front"]], RED)
    if back:
        seg["back"] = bm.faces.new(vs[-1][::-1])
        paint(bm, color, [seg["back"]], RED)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.normal_update()
    return bm, color, seg


def recess(bm, color, faces, frame=0.1, depth=0.07, pane=YELLOW, rim=GREEN):
    """A frame, then a steep step down to a pane (glass, door or vent). The faces are inset as one region."""
    for thickness, deep in ((frame, 0.0), (0.02, -depth)):
        paint(bm, color, faces, rim)
        bm.normal_update()
        bmesh.ops.inset_region(bm, faces=faces, thickness=thickness, depth=deep, use_even_offset=True)
    paint(bm, color, faces, pane)


def grow(bm, color, faces, move, col=RED):
    """Extrude a region of faces and move the new points: move(co, centre) -> co. Returns the new end faces.
    Fins, cowls, nozzles, tanks and radomes are made this way, so a part stays one shell."""
    bm.normal_update()
    geom = bmesh.ops.extrude_face_region(bm, geom=faces)["geom"]
    verts = [g for g in geom if isinstance(g, bmesh.types.BMVert)]
    new = [g for g in geom if isinstance(g, bmesh.types.BMFace)]
    bmesh.ops.delete(bm, geom=[f for f in faces if f.is_valid], context="FACES")
    c = sum((v.co for v in verts), Vector()) / len(verts)
    for v in verts:
        v.co = move(v.co.copy(), c)
    vset = set(verts)
    paint(bm, color, new, col)
    return [f for f in new if all(v in vset for v in f.verts)]


def scaled(s, off=(0, 0, 0)):
    return lambda co, c: c + (co - c) * s + Vector(off)


def finish(name, bm, color, sharp=27):
    bm.verts.index_update()
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bent = [f for f in bm.faces if len(f.verts) >= 4 and
            max(abs((v.co - f.calc_center_median()).dot(f.normal)) for v in f.verts) > 0.04]
    if bent:   # a quad that is not flat becomes two triangles
        bmesh.ops.triangulate(bm, faces=bent)
    open_edges = [e for e in bm.edges if len(e.link_faces) != 2]
    assert not open_edges, f"{name}: {len(open_edges)} open edges"
    out = ([tuple(v.co) for v in bm.verts], [tuple(v.index for v in f.verts) for f in bm.faces],
           [tuple(f.loops[0][color]) for f in bm.faces], sharp)
    bm.free()
    return out


def loft(rings, col=RED, paint_=None, sharp=27, cap0=None, cap1=None):
    n = len(rings[0])
    verts = [p for r in rings for p in r]
    faces, cols = [], []
    for s in range(len(rings) - 1):
        for i in range(n):
            faces.append((s * n + i, s * n + (i + 1) % n, (s + 1) * n + (i + 1) % n, (s + 1) * n + i))
            cols.append((paint_ and paint_(s, i)) or col)
    faces += [tuple(range(n - 1, -1, -1)), tuple(range(len(verts) - n, len(verts)))]
    cols += [cap0 or col, cap1 or col]
    return verts, faces, cols, sharp


def pipe(points, radii, n=8, col=RED):
    """Round arm along a path (x, y, z) with a radius per point (the crane: the one thing that hangs apart)."""
    rings = []
    for k, p in enumerate(points):
        p = Vector(p)
        a, b = Vector(points[max(k - 1, 0)]), Vector(points[min(k + 1, len(points) - 1)])
        t = (b - a).normalized()
        side = t.cross(Vector((0, 0, 1)))
        if side.length < 0.1:
            side = t.cross(Vector((0, 1, 0)))
        u = side.normalized()
        v = t.cross(u).normalized()
        rings.append([tuple(p + u * radii[k] * math.cos(a_) + v * radii[k] * math.sin(a_))
                      for a_ in (math.pi / n + i * 2 * math.pi / n for i in range(n))])
    return loft(rings, col)


# ── lower hull: 12-point section [R0..R5, L5..L0]: stripe edge, seat loop, sheer, chine, floor edge, floor ──────────
def hull_ring(y, hw, zt, zb, tip=9.0, kw=0.6):
    g = stripe(y, tip)
    ws = min(LOOP[y] if y in LOOP else g + 0.35, hw * 0.8)
    g = min(g, ws * 0.55)
    ex = min(max(hw * 0.92, ws + 0.15), hw * 0.97)
    ch = min(CH, zt - 0.15)
    kw = min(kw, hw * 0.45)
    right = [(g, zt), (ws, zt), (ex, zt - 0.18 + lift_of(y)), (hw, ch), (max(hw - 0.5, kw + 0.05), zb), (kw, zb)]
    return [(x, y, z) for x, z in right + [(-x, z) for x, z in right[::-1]]]


# bow stations beyond the seat: y, half width, top. A pointed splitter, B rounded yacht stem, C wide flat work bow.
BOW = {
    "A": [(7.5, 2.7, 0.38), (9.0, 1.5, 0.08), (10.4, 0.7, -0.25)],
    "B": [(7.4, 3.05, 0.4), (8.6, 2.1, 0.28), (9.3, 1.3, 0.1), (9.7, 0.7, -0.1)],
    "C": [(7.0, 3.35, 0.48), (8.2, 3.1, 0.45), (8.8, 2.3, 0.4)],
}


def hull(shape, tier):
    bow = BOW[shape]
    tip = bow[-1][0]
    stations = [(JOINT_Y, 2.6, ZS)] + [(y, hw_of(y), ZS) for y in SEAT_YS] + bow
    rings = [hull_ring(y, hw, zt, ZB, tip) for y, hw, zt in stations]
    ys = [s[0] for s in stations]
    bm, color, seg = ring_bm(rings, lambda s, i: GREEN if i == 11 else None)
    row = lambda lo, hi: [s for s in range(len(ys) - 1) if ys[s] >= lo - 1e-6 and ys[s + 1] <= hi + 1e-6]
    if tier >= 2:      # a working hatch on each flank, a second pair at tier 3
        spans = {"A": ((-4.6, -1.6), (0.6, 3.1)), "B": ((-3.4, -1.6), (2.0, 4.2)), "C": ((-4.6, -1.6), (2.0, 5.6))}[shape]
        for lo, hi in spans[:tier - 1]:
            for i in (3, 7):
                recess(bm, color, [seg[r, i] for r in row(lo, hi)], 0.1, 0.08, RED)
    return [finish(f"hull_{shape}{tier}", bm, color)]


# ── deck: 8-point section [D0..D3, D3'..D0']; face 7 is the green stripe, face 3 the seat ──────────────────────────
def deck_ring(y, h, fw, fr, zwf):
    ws = LOOP[y]
    ww = max(ws * fw, G0 + 0.25)
    wr = G0 + max(ww - G0, 0.1) * fr
    rd = min(0.18, h * 0.3)
    right = [(G0, ZS + h), (wr, ZS + h - rd), (ww, ZS + h * zwf), (ws, ZS)]
    return [(x, y, z) for x, z in right + [(-x, z) for x, z in right[::-1]]]


# y, height above the seat, wall width / seat width, roof width share, wall height share
DECK = {
    "A": [(-5.4, 0.3, 0.9, 0.5, 0.5), (-4.6, 0.7, 0.97, 0.8, 0.55), (-3.4, 0.95, 0.98, 0.85, 0.6),
          (-1.6, 0.95, 0.98, 0.85, 0.6), (-0.6, 0.65, 0.85, 0.6, 0.5), (0.6, 0.55, 0.75, 0.6, 0.45),
          (4.2, 0.5, 0.7, 0.55, 0.45), (5.6, 0.32, 0.7, 0.5, 0.4), (6.4, 0.3, 0.8, 0.5, 0.4)],
    "B": [(-5.4, 0.3, 0.9, 0.5, 0.5), (-4.6, 0.5, 0.95, 0.7, 0.5), (-3.4, 0.8, 0.97, 0.75, 0.55),
          (-1.6, 1.1, 0.97, 0.75, 0.55), (0.5, 1.25, 0.95, 0.7, 0.55), (2.0, 1.1, 0.93, 0.65, 0.55),
          (4.2, 0.75, 0.85, 0.6, 0.5), (5.6, 0.42, 0.8, 0.55, 0.45), (6.4, 0.3, 0.85, 0.5, 0.4)],
    "C": [(-5.4, 0.3, 0.97, 0.9, 0.5), (-4.6, 0.38, 0.99, 0.92, 0.7), (-0.6, 0.38, 0.99, 0.92, 0.7),
          (0.6, 0.38, 0.99, 0.92, 0.7), (1.2, 0.95, 0.9, 0.7, 0.55), (2.0, 1.4, 0.85, 0.7, 0.6),
          (4.2, 1.3, 0.8, 0.7, 0.6), (5.6, 0.9, 0.75, 0.6, 0.6), (6.4, 0.3, 0.8, 0.5, 0.5)],
}
DECK_TURRET_Y = {"A": -2.5, "B": -3.3, "C": 3.1}


def deck(shape, tier):
    rows = DECK[shape]
    ys = SEAT_YS
    bm, color, seg = ring_bm([deck_ring(y, *table(rows, y)) for y in ys], lambda s, i: GREEN if i == 7 else None)
    row = lambda lo, hi: [s for s in range(len(ys) - 1) if ys[s] >= lo - 1e-6 and ys[s + 1] <= hi + 1e-6]
    right, left = (0, 1), (6, 5)

    def panes(spans, faces, frame=0.1, depth=0.07):
        for lo, hi in spans:
            for side in (right, left):
                recess(bm, color, [seg[r, i] for r in row(lo, hi) for i in side if i in faces], frame, depth)
    extra = []
    if shape == "A":          # one long wraparound visor of six panes; the gun drum behind it
        panes([(0.6, 2.0), (2.0, 4.2), (4.2, 5.6)], (0, 1, 5, 6))
        if tier >= 2:         # slits in the drum
            panes([(-3.4, -1.6)], (1, 5), 0.09, 0.06)
        if tier >= 3:         # rear glass of the drum
            panes([(-4.6, -3.4)], (1, 5), 0.08, 0.06)
    elif shape == "B":        # fastback: eight large panes, long axis fore and aft
        panes([(-3.4, -1.6), (-1.6, 0.6), (0.6, 4.2), (4.2, 5.6)], (0, 1, 5, 6))
        if tier >= 2:         # lower row of windows
            panes([(-3.4, 0.6), (0.6, 4.2)], (2, 4), 0.09, 0.06)
        if tier >= 3:
            panes([(-4.6, -3.4)], (1, 5), 0.08, 0.06)
    else:                     # bridge fore, open work deck aft with two wells beside the green spine
        panes([(0.6, 2.0), (2.0, 4.2)], (1, 5), 0.1, 0.07)
        panes([(4.2, 5.6), (5.6, 6.4)], (0, 1, 5, 6), 0.08, 0.06)
        for side in (right, left):    # the wells
            recess(bm, color, [seg[r, side[0]] for r in row(-4.6, 0.6)], 0.2, 0.14, GREEN, RED)
        if tier >= 2:         # hatches on the bridge walls
            for i in (2, 4):
                recess(bm, color, [seg[r, i] for r in row(2.0, 4.2)], 0.14, 0.1, RED)
        if tier >= 3:
            for i in (2, 4):
                recess(bm, color, [seg[r, i] for r in row(0.6, 2.0)], 0.12, 0.08, RED)
        # one crane arm, thick at the base, folded along the deck, two joints. It hangs apart from the deck mesh.
        h = ZS + 0.38
        extra = [pipe([(1.75, -0.9, h - 0.15), (1.75, -0.9, h + 0.75), (1.75, -3.0, h + 0.95), (1.7, -4.7, h + 0.4)],
                      [0.5, 0.42, 0.3, 0.2])]
    return [finish(f"deck_{shape}{tier}", bm, color)] + extra


# ── engines: begin with the hull's aft section; the tail ring has its own outline per shape, the nozzles grow out of it ──
ENGINE = {   # rows ahead of the tail: y, half width, top, bottom
    "A": [(-8.2, 2.55, 0.46, -0.6), (-9.4, 2.4, 0.42, -0.55)],
    "B": [(-8.5, 2.55, 0.46, -0.6), (-10.5, 2.45, 0.42, -0.55)],
    "C": [(-8.2, 2.55, 0.46, -0.6), (-9.6, 2.4, 0.4, -0.55)],
}
TAIL = {"A": (2.2, 0.45, -0.6), "B": (2.3, 0.45, -0.6), "C": (2.3, 0.45, -0.6)}      # tail ring: half width, top, bottom


def tail_y(shape, x, hw):
    """Plan outline of the tail: A a V (apex 1.5 m forward of the tips), B bowed aft, C straight."""
    if shape == "A":
        return -10.2 - 1.5 * max(x - 0.6, 0.0) / (hw - 0.6)
    if shape == "B":
        return -12.0 - 0.9 * (1 - (x / hw) ** 2)
    return -11.4


def nozzle(bm, color, face, cowl, sc, lip, depth, ts):
    """Cowl out of the tail face along its normal, a lip, then the throat inward with the BLUE engine-point face."""
    bm.normal_update()
    n = face.normal.copy()
    tip = grow(bm, color, [face], lambda co, c: c + (co - c) * sc + n * cowl, RED)
    bm.normal_update()
    bmesh.ops.inset_region(bm, faces=tip, thickness=lip, use_even_offset=True)
    paint(bm, color, tip, RED)
    yf = max(v.co.y for f in tip for v in f.verts)      # the throat floor is square to the ship axis: every engine point fires aft
    bottom = grow(bm, color, tip, lambda co, c: Vector((c.x + (co.x - c.x) * ts, yf + depth, c.z + (co.z - c.z) * ts)), GREEN)
    paint(bm, color, bottom, BLUE)


def engine(shape, tier):
    rows = [(JOINT_Y, 2.6, ZS, ZB)] + ENGINE[shape]
    rings = [hull_ring(r[0], r[1], r[2], r[3]) for r in rows]
    thw, tz, tb = TAIL[shape]
    rings.append([(x, tail_y(shape, abs(x), thw), z) for x, _, z in hull_ring(-12.0, thw, tz, tb)])
    bm, color, seg = ring_bm(rings, lambda s, i: GREEN if i == 11 else None, back=False)
    v = seg["v"][-1]       # tail ring R0..R5, L5..L0
    if shape == "B":       # one slot the full width of the tail, with a lip, bowed aft
        wall = bm.faces.new(v[::-1])
        bm.normal_update()
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bmesh.ops.inset_region(bm, faces=[wall], thickness=0.06, use_even_offset=True)
        jobs = [(wall, 0.3, 1.0, 0.05, 0.5, 0.92)]
    else:
        if shape == "A":   # two angular tails, one each side of the V
            parts = [[v[0], v[1], v[2], v[3], v[4], v[5]], [v[6], v[7], v[8], v[9], v[10], v[11]]]
            mid = [v[5], v[6], v[11], v[0]]
            cowls = (0.4, 0.4)
        else:              # a big nozzle in the middle that reaches 1.5 m past the two small ones on the flanks
            parts = [[v[0], v[1], v[4], v[5], v[6], v[7], v[10], v[11]], [v[1], v[2], v[3], v[4]], [v[7], v[8], v[9], v[10]]]
            mid = None
            cowls = (2.1, 0.6, 0.6)
        faces = [bm.faces.new(q) for q in parts]
        if mid:
            bm.faces.new(mid)
        bm.normal_update()
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        jobs = [(f, c, 1.0, 0.05, 0.5, 0.92) for f, c in zip(faces, cowls)]
    for job in jobs:
        nozzle(bm, color, *job)
    if tier >= 2:              # intake vents in the lower flanks
        for i in (3, 7):
            recess(bm, color, [seg[0, i], seg[1, i]], 0.1, 0.1, RED)
    if tier >= 3:              # heat vents beside the stripe
        for i in (0, 10):
            recess(bm, color, [seg[1, i], seg[2, i]], 0.08, 0.07, RED)
    return [finish(f"engine_{shape}{tier}", bm, color)]


# ── blade section, shared by prongs and quarters: knife chine outward, top panel, inner wall buried in the hull ─────
def blade_ring(y, xo, xi, zc, h, bump=0.0):
    w = xo - xi
    pts = [(xo, zc), (xo - 0.12 * w, zc + 0.38 * h + 0.3 * bump), (xo - 0.45 * w, zc + 0.52 * h + bump),
           (xi + 0.12 * w, zc + 0.58 * h + bump), (xi, zc + 0.45 * h + 0.25 * bump), (xi, zc - 0.45 * h), (xi + 0.45 * w, zc - 0.5 * h), (xo - 0.12 * w, zc - 0.3 * h)]
    return [(x, y, z) for x, z in pts]


def blade_bm(stations, green_from=None):
    """green_from: the top panel is green only from this y on, with a straight edge across (prongs)."""
    return ring_bm([blade_ring(*s[:6]) for s in stations],
                   lambda s, i: GREEN if i in (1, 2) and (green_from is None or stations[s][0] >= green_from - 1e-6) else None)


def fin(bm, color, face, rise, sweep, out=0.4, thin=0.3):
    """A fin grown from one body face: out and up, swept back, thinner and shorter at the tip."""
    def move(co, c):
        d = co - c
        return Vector((c.x + out + d.x * thin, c.y - sweep + d.y * 0.6, c.z + rise + d.z * 0.3))
    return grow(bm, color, [face], move, GREEN)


# ── prongs: flat blade bows. Their outer edge is the chine of the hull, carried forward ─────────────────────────
PRONG = {   # y, outer x, inner x, centre z, height. The first stations lie inside the hull.
    # A: outer edge straight (3.3 at 6.4 to 2.5 at 14.3), inner edge swept in to a sharp point
    "A": [(2.5, 3.1, 0.2, CH, 0.8), (4.5, 3.3, 0.5, CH, 0.8), (6.4, 3.3, 0.9, CH, 0.8), (9.0, 3.04, 1.5, CH, 0.55), (9.5, 2.99, 1.58, CH, 0.52),
          (12.0, 2.74, 1.95, CH, 0.3), (13.4, 2.6, 2.15, CH, 0.18), (14.3, 2.51, 2.3, CH, 0.12)],
    # B: curves in to the bow and ends in a rounded blade tip
    "B": [(2.5, 3.1, 0.2, CH, 0.8), (4.5, 3.3, 0.5, CH, 0.8), (6.4, 3.3, 0.8, CH, 0.8), (8.5, 3.1, 1.2, CH, 0.5), (10.0, 2.8, 1.425, CH, 0.38),
          (10.5, 2.7, 1.5, CH, 0.34), (11.8, 2.25, 1.45, CH, 0.22), (12.6, 1.95, 1.45, CH, 0.15),
          (13.1, 1.82, 1.52, CH, 0.1), (13.4, 1.74, 1.6, CH, 0.05)],
    # C: broad square fork; the inner face has a grip notch 0.8 m deep (stations 5 and 6)
    "C": [(2.5, 3.1, 0.2, CH, 0.8), (4.5, 3.3, 0.5, CH, 0.8), (6.4, 3.3, 0.9, CH, 0.8), (8.5, 3.25, 1.5, CH, 0.7), (9.2, 3.22, 1.55, CH, 0.65),
          (10.0, 3.2, 1.6, CH, 0.6), (10.4, 3.2, 2.4, CH, 0.6), (11.6, 3.15, 2.4, CH, 0.55), (12.0, 3.1, 1.7, CH, 0.5),
          (12.4, 3.1, 1.7, CH, 0.45)],
}
PRONG_GREEN = {"A": 9.5, "B": 10.0, "C": 9.2}      # the green top panel starts here: 0.3 m clear of where the prong leaves the hull
PRONG_TIP = {"A": (2.4, 11.0, 0.1), "B": (1.9, 11.6, 0.0)}       # gun slot / sensor ring: x, y, z of the mount


def prong(shape, tier):
    bm, color, seg = blade_bm(PRONG[shape], PRONG_GREEN[shape])
    if shape == "A":           # flush gun slot in the leading edge; a bigger slot at tier 3
        spans = [4] if tier < 3 else [4, 5]
        recess(bm, color, [seg[r, 2] for r in spans], 0.11, 0.1, RED, GREEN)
        if tier >= 2:
            fin(bm, color, seg[4, 1], 0.7, 1.0)
        if tier >= 3:
            fin(bm, color, seg[2, 1], 0.6, 0.8)
    elif shape == "B":         # small sensor ring near the tip
        recess(bm, color, [seg[5, 2]] if tier < 3 else [seg[5, 2], seg[5, 1]], 0.1, 0.08, RED, GREEN)
        if tier >= 2:
            fin(bm, color, seg[3, 1], 0.6, 0.9)
        if tier >= 3:
            fin(bm, color, seg[2, 1], 0.5, 0.7)
    else:                      # broad fork: a flat inner jaw with grip pads
        for r in ([6] if tier == 1 else [6, 4]):      # grip pads: the back of the notch, then the jaw before it
            recess(bm, color, [seg[r, 4]], 0.12, 0.06, RED, GREEN)
        if tier >= 3:
            recess(bm, color, [seg["back"]], 0.08, 0.06, RED, GREEN)
    return [finish(f"prong_{shape}{tier}", bm, color)]


# ── quarters: sponsons that carry the chine aft. Inner wall in the hull and engine side, tail flush with the engine face
QUARTER = {   # y, outer edge (offset past the hull side, or absolute x for C), height. First station lies inside the hull.
    "A": [(-0.4, -0.5, 0.45), (-2.2, 0.2, 0.5), (-4.5, 0.9, 0.42), (-8.5, 1.8, 0.38), (-12.0, 2.5, 0.45)],           # swept delta
    "B": [(-0.4, -0.5, 0.45), (-2.5, 0.4, 0.8), (-5.0, 1.0, 1.1), (-8.0, 1.5, 1.1), (-10.0, 0.95, 0.8),
          (-11.3, 0.4, 0.45), (-12.0, 0.15, 0.25)],                                                                # teardrop
    "C": [(-3.0, -0.3, 0.4), (-4.0, 5.4, 0.95), (-4.5, 5.4, 0.95, 0.3), (-5.0, 5.4, 0.95, 0.5), (-5.5, 5.4, 0.95, 0.3),
          (-6.0, 5.4, 0.95), (-8.0, 5.4, 1.0), (-10.2, 5.4, 0.8), (-12.0, 4.4, 0.45)],     # the dome is a bump in the top rings
}


def quarter_stations(shape):
    out = []
    for k, (y, o, h, *bump) in enumerate(QUARTER[shape]):
        hw = hw_of(y)
        if k == 0:
            xo = hw + o
            xi = xo - 0.7
        else:
            xo = o if shape == "C" else hw + o
            xi = min(hw - 0.1, xo - 0.25)
        out.append((y, xo, xi, CH, h, *bump))
    return out


QUARTER_TURRET_Y = -4.5


def quarter(shape, tier):
    st = quarter_stations(shape)
    bm, color, seg = blade_bm(st)
    if shape == "B":
        paint(bm, color, [seg["back"]], YELLOW)       # the closed teardrop point is the light
    else:                      # tail light bar: 0.25 m high, set 0.1 m in
        recess(bm, color, [seg["back"]], 0.125, 0.1, YELLOW, RED)
    if shape == "A":           # finned, armed
        if tier >= 2:
            fin(bm, color, seg[2, 1], 0.9, 0.9, 0.4)
        if tier >= 3:
            fin(bm, color, seg[3, 1], 0.8, 0.8, 0.4)
    elif shape == "B":         # long cargo nacelle: hatches on the top panel
        for r in (2, 3)[:max(tier - 1, 0)]:
            recess(bm, color, [seg[r, 2]], 0.1, 0.07, RED, GREEN)
    else:                      # utility pod: a low round radome 2 m wide on the shoulder (tier 3: a sensor blade behind it)
        if tier >= 2:
            recess(bm, color, [seg[7, 2]], 0.1, 0.07, RED, GREEN)
        if tier >= 3:
            fin(bm, color, seg[6, 2], 0.7, 0.5, 0.0, 0.25)
        grow(bm, color, [seg[6, 5], seg[6, 6]], scaled(0.85, (0, 0, -0.3)), RED)
    return [finish(f"quarter_{shape}{tier}", bm, color)]


# ── objects ──────────────────────────────────────────────────────────────────
def mirrored(shells):
    return [([(-x, y, z) for x, y, z in v], [f[::-1] for f in faces], cols, sharp) for v, faces, cols, sharp in shells]


def mesh_of(name, shells, offset=(0, 0, 0)):
    """One smooth shaded mesh with sharp edges marked. `offset` is the joint, which becomes the origin."""
    bm = bmesh.new()
    color = bm.loops.layers.color.new("Color")
    limits = {}
    for verts, faces, cols, sharp in shells:
        vs = [bm.verts.new(Vector(v) - Vector(offset)) for v in verts]
        new = []
        for face, col in zip(faces, cols):
            f = bm.faces.new([vs[i] for i in face])
            paint(bm, color, [f], col)
            new.append(f)
            limits[f] = sharp
        bmesh.ops.recalc_face_normals(bm, faces=new)
        vol = sum(f.calc_center_median().dot(f.normal) * f.calc_area() for f in new)    # signed volume: positive = outward
        if vol < 0:
            bmesh.ops.reverse_faces(bm, faces=new)
    bm.normal_update()
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(3.14) < math.radians(min(limits[f] for f in e.link_faces))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(MATERIAL)
    me.color_attributes.active_color_index = me.color_attributes.render_color_index = 0
    return me


def link(name, data=None, parent=None, loc=(0, 0, 0), rot_z=0.0):
    ob = bpy.data.objects.new(name, data)
    assert ob.name == name, f"name taken: {name}"
    bpy.context.scene.collection.objects.link(ob)
    ob.parent, ob.location = parent, loc
    ob.rotation_euler = (0, 0, rot_z)
    return ob


SIZES = {"small": 1.2, "medium": 2.0, "large": 3.2}


def turret_mesh(size):
    """Low faceted turret, a wedge dome longer at the back; width by mount size (small 1.2, medium 2, large 3.2 m)."""
    k = SIZES[size] / 2.1
    ring = lambda kk, z, nose: [(x * kk * k, (y * kk + nose) * k, z * k) for x, y in
                                ((0.35, 1.2), (0.95, 0.5), (1.05, -0.5), (0.6, -1.15), (-0.6, -1.15), (-1.05, -0.5),
                                 (-0.95, 0.5), (-0.35, 1.2))]
    rings = [ring(1.0, 0.0, 0), ring(1.0, 0.25, 0), ring(0.82, 0.55, -0.1), ring(0.5, 0.68, -0.25)]
    return mesh_of(f"turret_{size}", [loft(rings, RED, lambda s, i: GREEN if s == 2 else YELLOW if s == 1 and i == 7 else None,
                                           cap1=GREEN)])


TURRETS = {s: turret_mesh(s) for s in SIZES}
SHAPES = "ABC"
IDS = [f"{s}{t:02d}" for s in SHAPES for t in (1, 2, 3)]
# mount sizes by tier: the main gun is one size larger at tier 3
DECK_SIZE = {"A": ("medium", "medium", "large"), "B": ("small", "small", "medium"), "C": ("small", "small", "medium")}
PRONG_SIZE = DECK_SIZE
QUARTER_SIZE = ("small", "small", "medium")


def roof_z(ob, x_list, y, half_len):
    tree = BVHTree.FromPolygons([v.co for v in ob.data.vertices], [p.vertices for p in ob.data.polygons])
    hits = [tree.ray_cast(Vector((x, y + d, 20)), Vector((0, 0, -1)))[0] for d in (-half_len, 0.0, half_len)
            for x in x_list]
    return min(h.z for h in hits if h is not None)


def add_turret(ob, name, hp_id, size, loc, z, rot_z=0.0, ox=0.0):
    k = SIZES[size] / 2.1
    t = link(f"turret_{name}_1", TURRETS[size], ob, (loc[0], loc[1], z - 0.03), rot_z)
    link(f"HardpointEmpty_{hp_id}_{size}__{name}", parent=t, loc=(0, 0.9 * k, 0.62 * k))
    return t


for shape in SHAPES:
    for tier in (1, 2, 3):
        vid = f"{shape}{tier:02d}"
        t = tier - 1

        name = f"hull_{vid}"
        shells = hull(shape, tier)
        ob = link(name, mesh_of(name, shells))
        link(f"Mount_deck__{name}", parent=ob, loc=(0, 0, ZS))
        link(f"Mount_engine__{name}", parent=ob, loc=(0, JOINT_Y, 0))
        for side, s in (("l", -1), ("r", 1)):
            link(f"Mount_prong_{side}__{name}", parent=ob, loc=(s * PRONG_AT[0], PRONG_AT[1], PRONG_AT[2]))
            link(f"Mount_quarter_{side}__{name}", parent=ob, loc=(s * QUARTER_AT[0], QUARTER_AT[1], QUARTER_AT[2]))

        name = f"deck_{vid}"
        ob = link(name, mesh_of(name, deck(shape, tier), (0, 0, ZS)))
        link(f"Mount_hull__{name}", parent=ob)
        size = DECK_SIZE[shape][t]
        z = roof_z(ob, (0.02, 0.5), DECK_TURRET_Y[shape], SIZES[size] * 0.4) if True else 0
        add_turret(ob, name, "deck_full", size, (0, DECK_TURRET_Y[shape]), z)

        name = f"engine_{vid}"
        ob = link(name, mesh_of(name, engine(shape, tier), (0, JOINT_Y, 0)))
        link(f"Mount_hull__{name}", parent=ob)

        shells = prong(shape, tier)
        for side, s in (("L", -1), ("R", 1)):
            name = f"prong_{side}_{vid}"
            at = (s * PRONG_AT[0], PRONG_AT[1], PRONG_AT[2])
            ob = link(name, mesh_of(name, mirrored(shells) if s < 0 else shells, at))
            link(f"Mount_hull__{name}", parent=ob)
            kind = "gimbal" if shape == "B" else "fixed"
            if shape != "C":
                x, y, zz = PRONG_TIP[shape]
                link(f"HardpointEmpty_prong_{side.lower()}_{kind}_{PRONG_SIZE[shape][t]}__{name}", parent=ob,
                     loc=(s * x - at[0], y - at[1], zz - at[2]))

        shells = quarter(shape, tier)
        for side, s in (("L", -1), ("R", 1)):
            name = f"quarter_{side}_{vid}"
            at = (s * QUARTER_AT[0], QUARTER_AT[1], QUARTER_AT[2])
            ob = link(name, mesh_of(name, mirrored(shells) if s < 0 else shells, at))
            link(f"Mount_hull__{name}", parent=ob)
            if shape == "A":
                size = QUARTER_SIZE[t]
                st = quarter_stations(shape)
                q = [float(np.interp(QUARTER_TURRET_Y, [r[0] for r in st][::-1], [r[k] for r in st][::-1])) for k in (1, 2)]
                px = q[1] + 0.5 * (q[0] - q[1])
                z = roof_z(ob, (s * px - at[0],), QUARTER_TURRET_Y - at[1], SIZES[size] * 0.4)
                add_turret(ob, name, f"quarter_{side.lower()}_partial", size, (s * px - at[0], QUARTER_TURRET_Y - at[1]), z,
                           math.pi)

os.makedirs(DIR, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=DIR + "kit.blend")


# ── ship.tres ────────────────────────────────────────────────────────────────
def slot(name, categories, size="small"):
    return {"id": name, "categories": categories.split(), "size": size}


# shape: (kind, hp, mass, power, price, stats, [slots of tier 1, added at tier 2, added at tier 3])
# Side parts: one side; price is for the pair; module slots are on the left side only.
PARTS = {
    "hull": {
        "A": ("patrol", 260, 1900, 8, 10000, {"max_torque": 2000},
              [[slot("hull_shield", "shield", "medium"), slot("hull_sensor", "sensor")],
               [slot("hull_utility", "utility")], [slot("hull_cargo", "cargo")]]),
        "B": ("courier", 190, 1600, 7, 11000, {"cargo_volume": 60, "max_speed": 8},
              [[slot("hull_shield", "shield", "medium"), slot("hull_cargo", "cargo", "medium")],
               [slot("hull_cargo_2", "cargo", "medium")], [slot("hull_cargo_3", "cargo", "medium")]]),
        "C": ("service", 280, 2200, 8, 10000, {"cargo_volume": 30, "power_capacity": 40, "power_regen": 6},
              [[slot("hull_shield", "shield", "medium"), slot("hull_utility", "utility", "medium")],
               [slot("hull_utility_2", "utility", "medium"), slot("hull_cargo", "cargo", "medium")],
               [slot("hull_utility_3", "utility", "medium")]]),
    },
    "deck": {
        "A": ("patrol", 70, 520, 4, 5000, {"max_speed": 8, "max_torque": 3000},
              [[slot("deck_sensor", "sensor")], [], [slot("deck_sensor_2", "sensor")]]),
        "B": ("courier", 60, 500, 3, 6000, {"max_speed": 6, "cargo_volume": 20},
              [[slot("deck_sensor", "sensor"), slot("deck_cargo", "cargo")], [slot("deck_cargo_2", "cargo")], []]),
        "C": ("service", 90, 700, 4, 5500, {"power_capacity": 30},
              [[slot("deck_sensor", "sensor"), slot("deck_utility", "utility")], [slot("deck_utility_2", "utility")],
               [slot("deck_sensor_2", "sensor")]]),
    },
    "engine": {
        "A": ("patrol", 90, 800, 22, 8000, {"thruster_force": 90000, "max_speed": 20},
              [[slot("engine_boost", "boost", "medium")], [], [slot("engine_boost_2", "boost")]]),
        "B": ("courier", 100, 850, 18, 7000, {"thruster_force": 70000, "max_speed": 25, "power_regen": 8},
              [[slot("engine_boost", "boost", "medium")], [slot("engine_utility", "utility")], []]),
        "C": ("service", 110, 750, 19, 7500, {"thruster_force": 55000, "max_torque": 14000},
              [[slot("engine_boost", "boost", "medium"), slot("engine_utility", "utility")], [],
               [slot("engine_utility_2", "utility")]]),
    },
    "prong": {
        "A": ("patrol", 50, 240, 3, 4500, {"max_torque": 1200},
              [[slot("prong_utility", "utility")], [], [slot("prong_sensor", "sensor")]]),
        "B": ("courier", 40, 160, 2, 3000, {"max_torque": 1800, "max_speed": 4},
              [[slot("prong_utility", "utility")], [slot("prong_sensor", "sensor")], []]),
        "C": ("service", 80, 320, 2, 4000, {"cargo_volume": 10},
              [[slot("prong_utility", "utility")], [slot("prong_utility_2", "utility")], [slot("prong_cargo", "cargo")]]),
    },
    "quarter": {
        "A": ("patrol", 60, 260, 3, 4500, {"max_torque": 1000},
              [[slot("quarter_utility", "utility")], [], [slot("quarter_sensor", "sensor")]]),
        "B": ("courier", 70, 300, 2, 5000, {"cargo_volume": 40, "max_speed": 2},
              [[slot("quarter_cargo", "cargo")], [slot("quarter_cargo_2", "cargo")], [slot("quarter_cargo_3", "cargo")]]),
        "C": ("service", 80, 340, 2, 4500, {"cargo_volume": 20, "power_regen": 4},
              [[slot("quarter_utility", "utility")], [slot("quarter_utility_2", "utility")], [slot("quarter_cargo", "cargo")]]),
    },
}
TIER_PRICE = (1, 1.8, 3)
SIDE_PARTS = ("prong", "quarter")


def hardpoints_of(part, letter, tier, side):
    t = tier - 1
    if part == "deck":
        return {"deck_full": DECK_SIZE[letter][t]}
    if part == "prong" and letter != "C":
        return {f"prong_{side[0].lower()}_{'gimbal' if letter == 'B' else 'fixed'}": PRONG_SIZE[letter][t]}
    if part == "quarter" and letter == "A":
        return {f"quarter_{side[0].lower()}_partial": QUARTER_SIZE[t]}
    return {}


def entry(part, letter, tier, side):
    kind, hp, mass, power, price, stats, slots = PARTS[part][letter]
    up = tier - 1
    out = {"kind": kind, "tier": tier, "hp": round(hp * (1 + 0.15 * up)), "mass": round(mass * (1 + 0.05 * up)),
           "power_draw": power + (up * 0.5 if side else up), "price": round(price * TIER_PRICE[up] / (2 if side else 1))}
    for name, value in stats.items():
        if value:
            value = value * (1 + 0.25 * up)
            out[name] = round(value, 3) if value < 1 else round(value)
    found = [s for group in slots[:tier] for s in group]
    if found and side != "R_":
        out["module_slots"] = found
    hp_ = hardpoints_of(part, letter, tier, side)
    if hp_:
        out["hardpoints"] = hp_
    return out


part_stats, worst = {}, 0
for part, letters in PARTS.items():
    sides = ("L_", "R_") if part in SIDE_PARTS else ("",)
    worst += max(sum(entry(part, l, 3, s)["power_draw"] for s in sides) for l in letters)
    for letter in letters:
        for tier in (1, 2, 3):
            for side in sides:
                part_stats[f"{part}_{side}{letter}{tier:02d}"] = entry(part, letter, tier, side)
# every part mix must still take the heavy shield (12) and a small weapon (6) on all seven mounts
assert worst + 12 + 7 * 6 <= 120, f"power {worst} over the medium core"

base = {"cargo_volume": 80, "hp": 300, "mass": 3000, "max_speed": 230, "linear_drag": 0.223, "angular_drag": 0.8,
        "steering_brake": 0.7, "alignment_drag_base": 0.3, "thruster_force": 260000, "torque_thrust_ratio": 0.28,
        "gyration_radius": 2.7, "max_torque": 70000, "power_capacity": 400, "power_regen": 70}
types = {"deck_full": "full_turret"}
for side in "lr":
    types.update({f"prong_{side}_fixed": "fixed", f"prong_{side}_gimbal": "gimbal", f"quarter_{side}_partial": "partial_turret"})
arcs = {"deck_full": 360, "quarter_l_partial": 120, "quarter_r_partial": 120}
kit = {"parts_file": "kit.blend",
       "slots": [{"parts": {"hull": "hull_%s"}, "ids": IDS}, {"parts": {"deck": "deck_%s"}, "ids": IDS},
                 {"parts": {"engine": "engine_%s"}, "ids": IDS},
                 {"parts": {"prong_l": "prong_L_%s", "prong_r": "prong_R_%s"}, "ids": IDS},
                 {"parts": {"quarter_l": "quarter_L_%s", "quarter_r": "quarter_R_%s"}, "ids": IDS}],
       "joins": [["deck", "hull", "Mount_deck", "Mount_hull"], ["engine", "hull", "Mount_engine", "Mount_hull"],
                 ["prong_l", "hull", "Mount_prong_l", "Mount_hull"], ["prong_r", "hull", "Mount_prong_r", "Mount_hull"],
                 ["quarter_l", "hull", "Mount_quarter_l", "Mount_hull"], ["quarter_r", "hull", "Mount_quarter_r", "Mount_hull"]],
       "centre": True}
data = {
    "base_stats": base, "part_stats": part_stats, "core_size": "medium",
    "hardpoint_types": types, "turret_arcs": arcs,
    # mounts a part mix does not have are dropped (ShipFactory.resolve_loadout)
    "default_loadout": {"weapons": {m: "pulse_laser" for m in types}, "fire_groups": {m: [1] for m in types},
                        "core": "core_civic_medium", "modules": {"hull_shield": "shield_standard"}},
    "kit": kit,
    "variants": {"civic_grand_tourer_a": {"display_name": "Grand Tourer", "rarity": "common",
                                          "kit_id": "kit:A01-A01-A01-A01-A01"}},
    "assets": {}, "effects": {"explosion": {"id": "explosion", "scale": 1.5}, "shield_hit": "shield_ripple"},
}
head = """[gd_resource type="Resource" load_steps=2 format=3]

[ext_resource type="Script" path="res://core/resources/ShipDefinition.gd" id="1"]

[resource]
script = ExtResource("1")
ship_class = "civic_grand_tourer"
display_name = "Grand Tourer"
class_type = "corvette"
size_class = &"corvette"
description = "Civic Transit Union corvette built from the kit (lower hull, deck, engine, prongs, quarters). Parts set the role: police, courier, gate service. Numbers from assets/blender/shipgen/civic_grand_tourer.py."
"""
with open(DIR + "ship.tres", "w") as f:
    f.write(head + "".join(f"{k} = {json.dumps(v)}\n" for k, v in data.items()))
tris = {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == "MESH"}
print(f"BUILT {len(tris)} meshes, max {max(tris.values())} tris, highest part power {worst}")

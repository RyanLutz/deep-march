"""Civic Transit Union Sovereign (frigate, a superyacht with stacked decks). Builds content/ships/civic_sovereign/kit.blend
from nothing and writes ship.tres. Safe to run again.
    Blender -b --python civic_sovereign.py
Plan: docs/spec/system-shipgen/system-shipgen.md, "Civic Transit Union classes". A shape letter is one role on every
part: A cruise, B luxury, C heavy escort (the tier is the number: A01 A02 A03).
Slots (kit order): hull (main hull with its bow), bridge (on top, forward), promenade (upper hull behind the bridge),
engine (aft centre), gallery_l/r (sponsons amidships), fantail_l/r (aft sides).
Frame: +Y forward, +Z up, metres. Joints that must match in every combination:
  hull top (z = TOP) carries the bridge and the promenade at one point; both start with the same ring DJ there.
  hull aft end carries the engine, which starts with the hull ring.
  the secondary colour (GREEN) is a 1.2 m stripe on the centre of every top, with the same width at every joint.
"""
import json, math, os
import bpy, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from civic_engines import mouth, one_face

DIR = os.path.abspath(os.path.dirname(__file__) + "/../../../content/ships/civic_sovereign") + "/"
RED, GREEN, YELLOW, BLUE = (1, 0, 0, 1), (0, 1, 0, 1), (1, 1, 0, 1), (0, 0, 1, 1)
CORE_FIT_POWER, DEFAULT_EXTRAS = 240, 8     # core_civic_large; shield_standard (weapons are counted per mount below)
LASER = 6                                   # pulse_laser power draw
DECKW = 1.25                                # deck parts are this much wider than their tables (hull aft beam 9 m)
STRIPE = 1.4                                # half width of the green top stripe at every joint (40 to 45 percent of the hull width)
TOP = 2.0                                   # hull top height
JOINT_Y = 2.0                               # bridge and promenade seat (hull y)
AFT_Y = -12.0                               # engine seat (hull y)
SEAT = {"bridge": (0, JOINT_Y, TOP), "promenade": (0, JOINT_Y, TOP), "engine": (0, AFT_Y, 0),
        "gallery_r": (4.5, -2.5, 0.0), "fantail_r": (3.7, -9.2, 1.5)}   # aft body 9 m wide, one seat for all hulls
SIZE_W = {"small": 1.4, "medium": 2.4, "large": 3.8}   # turret width by mount size (large from the lead: gun deck 3.8 m)
SIZES = ("small", "medium", "large")


# ── mesh helpers ─────────────────────────────────────────────────────────────
def paint(color, faces, col):
    for f in faces:
        for loop in f.loops:
            loop[color] = col


def new_bm():
    bm = bmesh.new()
    return bm, bm.loops.layers.color.new("Color")


class Loft:
    """A closed tube through rings of equal size. faces(rows, ks) = the faces of those rows and ring segments, with
    the mirror segment of each when `both`. `mirror(k)` gives the mirror segment."""
    def __init__(self, seg, caps, mirror, rings=None):
        self.seg, self.caps, self.mirror, self.rings = seg, caps, mirror, rings

    def faces(self, rows, ks, both=True):
        out = []
        for r in rows:
            for k in ks:
                for kk in ((k, self.mirror(k)) if both else (k,)):
                    f = self.seg.get((r, kk))
                    if f is not None and f.is_valid:
                        out.append(f)
        return out


def loft(bm, color, rings, mirror, col=RED, painter=None, cap0=None, cap1=None):
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    n, seg = len(vs[0]), {}
    for s in range(len(vs) - 1):
        for i in range(n):
            a, b = vs[s], vs[s + 1]
            f = seg[s, i] = bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
            paint(color, [f], (painter and painter(s, i)) or col)
    caps = bm.faces.new(vs[0][::-1]), bm.faces.new(vs[-1])
    paint(color, [caps[0]], cap0 or col)
    paint(color, [caps[1]], cap1 or col)
    bmesh.ops.recalc_face_normals(bm, faces=list(seg.values()) + list(caps))
    return Loft(seg, caps, mirror, vs)


def recess(bm, color, faces, frame=0.1, depth=0.1, pane=YELLOW, single=False):
    """A green frame, then a steep step down to a pane. single = one pane per face, else one per connected region."""
    faces = [f for f in faces if f.is_valid]
    if not faces:
        return
    depth = max(depth, 0.2)
    for thickness, deep in ((frame, 0.0), (0.015, -depth)):
        paint(color, faces, GREEN)
        bm.normal_update()
        if single:
            bmesh.ops.inset_individual(bm, faces=faces, thickness=thickness, depth=deep, use_even_offset=True)
        else:
            bmesh.ops.inset_region(bm, faces=faces, thickness=thickness, depth=deep, use_even_offset=True)
    paint(color, faces, pane)


def pull(bm, color, faces, col, move):
    """Extrude faces as one region. move(co) places the new vertices. Returns the cap faces."""
    faces = [f for f in faces if f.is_valid]
    geom = bmesh.ops.extrude_face_region(bm, geom=faces)["geom"]
    verts = [g for g in geom if isinstance(g, bmesh.types.BMVert)]
    caps = [g for g in geom if isinstance(g, bmesh.types.BMFace)]
    bmesh.ops.delete(bm, geom=[f for f in faces if f.is_valid], context="FACES")
    for v in verts:
        v.co = move(v.co.copy())
    paint(color, {f for v in verts for f in v.link_faces}, col)
    bm.normal_update()
    return caps


def tube(bm, color, stations, n=12, bands=(), cap0=None, cap1=None, top=GREEN, col=RED):
    """Tube along Y. stations = (y, centre x, centre z, half width, half height). The top face (green) is a matching
    area for side parts; `bands` = rows painted green all round. Face top_i is the top for n = 12 (2) and 8 (1)."""
    rings = [[(cx + rx * math.cos(a), y, cz + rz * math.sin(a))
              for a in (math.pi / n + i * 2 * math.pi / n for i in range(n))] for y, cx, cz, rx, rz in stations]
    t = n // 4 - 1
    return loft(bm, color, rings, lambda k: (n // 2 - 2 - k) % n, col,
                lambda s, i: GREEN if (s in bands or (i == t and top == GREEN)) else None, cap0, cap1)


def tubex(bm, color, stations, n=8, top=GREEN, cap1=None):
    """Tube along X (a side part that grows outward). stations = (x, centre y, centre z, half length, half height)."""
    rings = [[(x, cy + ry * math.cos(a), cz + rz * math.sin(a))
              for a in (math.pi / n + i * 2 * math.pi / n for i in range(n))] for x, cy, cz, ry, rz in stations]
    t = n // 4 - 1
    return loft(bm, color, rings, lambda k: k, RED, lambda s, i: GREEN if (i == t and top == GREEN) else None, None, cap1)


def nozzle(bm, color, x, z, y0, y1, r, n=12):
    """Open engine pod from y0 aft to y1: a lip, a green inner wall and a blue bottom (the engine point)."""
    st = [(y0, x, z, r * 0.75, r * 0.75), (y0 - (y0 - y1) * 0.35, x, z, r, r), (y1, x, z, r * 0.92, r * 0.92),
          (y1, x, z, r * 0.76, r * 0.76), (y1 + 0.5, x, z, r * 0.55, r * 0.55)]
    tube(bm, color, st, n, bands=(1, 3), cap1=BLUE, top=None)


def slab(bm, color, poly, place, half, col=GREEN, shrink=0.12, top_col=None):
    """A flat lens from a 2D outline. place(u, v, w) -> (x, y, z); w is the offset across the plate (+-half).
    The middle ring is full size, the two outer rings are pulled in by `shrink` of the outline."""
    cx = sum(p[0] for p in poly) / len(poly)
    cy = sum(p[1] for p in poly) / len(poly)
    rings = []
    for w, k in ((-half, 1 - shrink), (0, 1.0), (half, 1 - shrink)):
        rings.append([place(cx + (u - cx) * k, cy + (v - cy) * k, w) for u, v in poly])
    return loft(bm, color, rings, lambda k: k, col, cap0=col, cap1=top_col or col)


# ── the hull ring: hull, engine and the seats ────────────────────────────────
# (x, z) right half from the top stripe edge down. Segments: 0 deck, 1 shoulder, 2 upper side, 3 window band (vertical),
# 4 lower side, 5 bilge, 6 lower bilge, 7 keel, 8..14 the same on the left, 15 the top stripe (green).
HR = [(STRIPE, 2.0), (2.4, 2.0), (3.1, 1.55), (3.5, 0.8), (3.5, -0.3), (3.2, -1.2), (2.2, -2.0), (0.6, -2.2)]


def hring(y, w=1.0, hi=2.0, lo=-2.2, bil=1.0):
    """The stripe keeps 1.4 m (half) until the hull is narrower than 3.3 m (half), then it tapers with the hull.
    hi moves the deck, lo the keel (the side band at z -0.3 stays), bil widens the lower hull (hips)."""
    right = []
    for i, (x, z) in enumerate(HR):
        if z >= -0.3:
            zz = z + (hi - 2.0) * (z + 0.3) / 2.3
        else:
            zz = lo + (z + 2.2) * (-0.3 - lo) / 1.9
        xx = min(STRIPE, 1.47 * w) if i == 0 else x * w * (bil if z < -0.3 else 1.0)
        right.append((xx, y, zz))
    return right + [(-x, yy, z) for x, yy, z in right[::-1]]


def hull_loft(bm, color, stations):
    return loft(bm, color, [hring(*s) for s in stations], lambda k: 14 - k,
                painter=lambda s, i: GREEN if i == 15 else None)


def belt(bm, color, lf, rows, extra=0.45):
    """Armour belt: the two lower side faces pushed out. Ends before the joints, so any neighbour fits."""
    out = []
    for sgn, k in ((1, 0), (-1, 1)):
        side = [lf.seg[r, i] for r in rows for i in ((4, 5) if k == 0 else (10, 9)) if (r, i) in lf.seg]
        out += pull(bm, color, side, RED, lambda c, s=sgn: c + Vector((s * extra, 0, 0)))
    return out


# Seats are fixed: y = -12 (engine ring), -9.2 (fantail), -8..3 (gallery side band), 3 (deck joint). Between the seats and
# ahead of y = 3 each hull has its own outline. Stations: (y, width scale, top z, bottom z[, hip scale]).
W = 1.286    # the aft body is 9 m wide: one beam and one set of side seats for every hull


def hull_A(bm, color, tier):
    """Cruise: nearly constant 9 m beam, a deep keel and a long clipper bow, one long window line a side.
    T2 lower line. T3 shoulder skylights."""
    lf = hull_loft(bm, color, [(-12, 1, 2, -2.2), (-8, W, 2, -2.45), (-3, W, 2, -2.7), (3, W, 2, -2.55),
                               (7, W, 2, -2.4), (12, W, 2, -2.2), (14, 1.28, 2, -2.2), (17, 1.12, 1.95, -2.15),
                               (20, .88, 1.85, -2.0), (22.5, .58, 1.7, -1.7), (24.5, .29, 1.5, -1.2), (26, .07, 1.3, -.8)])
    recess(bm, color, lf.faces(range(3, 10), (3,)), 0.14, 0.12)
    if tier >= 2:
        recess(bm, color, lf.faces(range(3, 9), (4,)), 0.16, 0.12)
    if tier >= 3:
        recess(bm, color, lf.faces(range(4, 7), (1,)), 0.16, 0.08)


def hull_B(bm, color, tier):
    """Luxury: round hips, a light waist and a full round bow of glass to the tip: three top panes a group, side panes,
    lower panes and a round tip pane (13). The green stripe ends at the glass frame. T2 side window. T3 lower window."""
    lf = hull_loft(bm, color, [(-12, 1, 2, -2.2), (-8, W, 2, -2.4, 1.06), (-3, W, 2, -2.4, 1.05), (3, W, 2, -2.3),
                               (7, 1.22, 2, -2.2), (11, 1.3, 2, -2.2), (15, 1.36, 2, -2.2), (17.5, 1.34, 1.98, -2.17),
                               (19.8, 1.22, 1.9, -2.05), (21.6, 1.0, 1.75, -1.85), (23, .75, 1.5, -1.5), (24, .5, 1.2, -1.1),
                               (24.6, .3, .9, -.7), (24.9, .12, .65, -.45)])
    for rows, fr in (((6, 7, 8), 0.22), ((9, 10, 11, 12), 0.16)):   # long panes run fore and aft, ribs between
        recess(bm, color, [lf.seg[r, 15] for r in rows], fr, 0.09)
        for mirror in (lambda k: k, lambda k: 14 - k):
            recess(bm, color, [lf.seg[r, mirror(k)] for r in rows for k in (0, 1)], fr, 0.09)
            recess(bm, color, [lf.seg[r, mirror(2)] for r in rows], fr * .8, 0.08)
    for mirror in (lambda k: k, lambda k: 14 - k):
        recess(bm, color, [lf.seg[r, mirror(3)] for r in (8, 9, 10, 11)], 0.12, 0.08)
    recess(bm, color, [lf.caps[1]], 0.08, 0.08)                                       # round tip pane
    if tier >= 2:
        recess(bm, color, lf.faces(range(3, 6), (3,)), 0.14, 0.12)
    if tier >= 3:
        recess(bm, color, lf.faces(range(3, 6), (4,)), 0.16, 0.1)


def hull_C(bm, color, tier):
    """Heavy escort: shoulders at y 11 to 14, then a straight armoured flank aft, a solid wedge with a 0.7 m notch and
    two 1 m gun ports on the upper face, armour cheeks. T2 a second slit. T3 hatches on the cheeks. Visor on the foredeck."""
    lf = hull_loft(bm, color, [(-12, 1, 2, -2.2), (-8, W, 2, -2.2, .95), (-3, W, 2, -2.3), (3, W, 2, -2.2),
                               (8, 1.4, 2, -2.2), (11, 1.5, 2, -2.2), (14, 1.5, 2, -2.2), (19, 1.05, 1.9, -2.0),
                               (23, .7, 1.8, -1.9), (24.2, .67, 1.4, -1.5), (25.2, .64, .85, -1.0), (26.2, .6, .15, -.45)])
    ring = lf.rings[-1]
    e_top = next(e for e in ring[15].link_edges if ring[0] in e.verts)
    va = bmesh.utils.edge_split(e_top, ring[15], 0.297)[1]
    e2 = next(e for e in va.link_edges if ring[0] in e.verts)
    vb = bmesh.utils.edge_split(e2, va, 0.578)[1]
    bmesh.ops.connect_verts(bm, verts=[va, ring[8]])
    bmesh.ops.connect_verts(bm, verts=[vb, ring[7]])
    bm.normal_update()
    notch = next(f for f in va.link_faces if len(f.verts) == 4 and vb in f.verts and ring[7] in f.verts)
    cheeks = belt(bm, color, lf, range(3, 8), 0.5)
    pull(bm, color, [notch], RED, lambda c: c + Vector((0, -0.9, 0)))
    recess(bm, color, lf.faces((3, 4, 5), (3,)), 0.28, 0.1)
    recess(bm, color, lf.faces((5, 6), (1,)), 0.2, 0.1)                                # narrow visor on the foredeck
    if tier >= 2:
        recess(bm, color, lf.faces((6, 7), (3,)), 0.28, 0.1)
    if tier >= 3:
        recess(bm, color, [f for f in cheeks if f.is_valid and f.calc_center_median().z > -1.0], 0.16, 0.12, RED, True)
    for mirror in (lambda k: k, lambda k: 14 - k):
        recess(bm, color, [lf.seg[r, mirror(k)] for r in (9, 10) for k in (0, 1)], 0.1, 0.25, RED)   # the two gun ports


# ── bridge and promenade: both start with the ring DJ at y = 0 (the seat) ───
DJ = (2.3, 1.4)          # half width, height at the joint, the same for both


def dring(y, w, h, bot=-0.5, bx=None):
    """Deck ring. The stripe is 1.4 m (half) at the joint and wherever the ring is wide enough. bx = x of the underside."""
    w = w * DECKW
    bx = bx * DECKW if bx else None
    st = min(STRIPE, 0.78 * w)
    right = [(st, h), (st + (w - st) * .55, h * .93), (w * .93, h * .6), (w, h * .2), (bx or w * .88, bot)]
    return [(x, y, z) for x, z in right] + [(-x, y, z) for x, z in right[::-1]]


def deck_loft(bm, color, stations, split=False):
    """stations = (y, half width, height[, underside z, underside x]); y runs forward (bridge) or aft (promenade).
    Segments: 0 roof, 1 upper wall, 2 lower wall, 3 skirt, 4 underside, 5..8 mirror, 9 the top stripe (green)."""
    if split:   # extra ring points at x = +-0.5 split the stripe in three: faces 0, 11, 10 are green, mirror k <-> 10 - k
        rings = []
        for st in stations:
            r = dring(*st)                       # 10 points: R0..R4, L4..L0
            y, z = r[0][1], r[0][2]
            rings.append([(0.5, y, z)] + r[:5] + r[5:] + [(-0.5, y, z)])
        return loft(bm, color, rings, lambda k: 10 - k, painter=lambda s, i: GREEN if i in (0, 10, 11) else None)
    return loft(bm, color, [dring(*s) for s in stations], lambda k: 8 - k,
                painter=lambda s, i: GREEN if i == 9 else None)


def bridge_A(bm, color, tier):
    """Cruise: a low wing bridge, wider than the deck and reaching down to the hull side, with a wrap window.
    T2 roof skylights. T3 more skylights."""
    lf = deck_loft(bm, color, [(0, *DJ), (1.4, 3.3, 1.3, -1.1, 3.3), (3.6, 4.1, 1.15, -1.1, 3.3), (5.8, 3.6, .9, -1.1, 3.2),
                               (7.6, 2.6, .5), (8.6, 1.8, .2)])
    recess(bm, color, lf.faces(range(1, 4), (1,)), 0.1, 0.1)
    if tier >= 2:
        recess(bm, color, lf.faces((1, 2), (0,)), 0.12, 0.07)
    if tier >= 3:
        recess(bm, color, lf.faces((2, 3), (0,)), 0.12, 0.07)


def bridge_B(bm, color, tier):
    """Luxury: a glass bubble, 12 panes (14 with the roof). T2 roof panes. T3 an observation collar."""
    lf = deck_loft(bm, color, [(0, *DJ), (1.2, 2.5, 2.0), (3, 2.7, 2.7), (5, 2.7, 2.9), (6.8, 2.5, 2.4), (8.2, 2.2, 1.5),
                               (9.2, 1.9, .7), (9.8, 1.8, .2)])
    for mirror in (lambda k: k, lambda k: 8 - k):                  # both sides alike: two large panes a side
        for rows in ((1, 2, 3), (4, 5, 6)):
            recess(bm, color, [lf.seg[r, mirror(k)] for r in rows for k in (1, 2)], 0.12, 0.1)
    if tier >= 2:
        recess(bm, color, lf.faces(range(1, 6), (0,)), 0.1, 0.07)
    if tier >= 3:
        for s, ks in ((1, (3,)), (-1, (5,))):
            pull(bm, color, [lf.seg[r, k] for r in range(1, 6) for k in ks], RED,
                 lambda c, s=s: c + Vector((s * 0.35, 0, 0)))


def bridge_C(bm, color, tier):
    """Heavy escort: a raised armoured bridge with slit windows and a roof turret. T2 side slit. T3 armour cheeks."""
    lf = deck_loft(bm, color, [(0, *DJ), (1.3, 2.0, 2.4), (3.5, 1.8, 2.9), (5.8, 1.8, 2.9), (7.4, 1.8, 1.8), (8.3, 1.8, .8),
                               (8.9, 1.8, .3)])
    recess(bm, color, lf.faces((3, 4), (1,)), 0.1, 0.1)
    recess(bm, color, lf.faces((1, 2, 3, 4, 5), (0,)), 0.09, 0.1)                       # narrow wrap visor, seen from above
    if tier >= 2:
        recess(bm, color, lf.faces((1, 2), (2,)), 0.1, 0.1)
    if tier >= 3:
        for s, k in ((1, 3), (-1, 5)):
            pull(bm, color, [lf.seg[r, k] for r in (2, 3, 4)], RED, lambda c, s=s: c + Vector((s * 0.4, 0, 0)))


def promenade_A(bm, color, tier):
    """Cruise: two terraces, a short upper one and a wide lower one with a rounded aft balcony; a window band round
    each step. T2 lower terrace side windows. T3 roof skylights."""
    lf = deck_loft(bm, color, [(0, *DJ), (-4.5, 2.3, 1.4), (-4.65, 3.0, .8), (-7.2, 3.0, .8), (-9.8, 3.0, .8), (-11, 2.7, .7),
                               (-12, 2.2, .5), (-12.8, 1.8, .25)])
    recess(bm, color, lf.faces((0,), (1,)), 0.1, 0.1)                           # upper terrace sides
    recess(bm, color, lf.faces((1,), (0, 1, 2)), 0.1, 0.1)                      # the step
    if tier >= 2:
        recess(bm, color, lf.faces((2, 3), (2,)), 0.1, 0.1)
    if tier >= 3:
        recess(bm, color, lf.faces((0,), (0,)), 0.12, 0.07)


def promenade_B(bm, color, tier):
    """Luxury: an open sun deck with one large oval sunk pool in glass colour and a horseshoe lounge round it.
    T2 deck-edge windows. T3 a raised rim round the deck."""
    lf = deck_loft(bm, color, [(0, *DJ), (-.8, 2.3, 1.4), (-.95, 2.5, .8), (-2, 2.5, .8), (-3.5, 2.9, .8), (-5, 3.2, .8),
                               (-6.5, 3.2, .8), (-8, 2.9, .8), (-9.5, 2.5, .8), (-11, 2.2, .7), (-12, 2.0, .6),
                               (-12.8, 1.8, .3)], split=True)
    # segments here: 0 stripe side, 1 roof, 2 upper wall, 3 lower wall, 4 skirt, 5 underside, 10 stripe side, 11 centre
    pool = [lf.seg[r, k] for r in (4, 5, 6) for k in (9, 10, 11, 0, 1)]
    res = bmesh.ops.inset_region(bm, faces=pool, thickness=0.3, depth=0.0, use_even_offset=True)
    rim = res["faces"]
    inner = [f for f in pool if f.is_valid]
    edges = {e for f in inner for e in f.edges}
    border = {v for e in edges if sum(f in inner for f in e.link_faces) == 1 for v in e.verts}
    cy = sum(f.calc_center_median().y for f in inner) / len(inner)
    for v in {v for f in inner for v in f.verts}:     # the opening becomes an oval of 16 points, about 5 x 3 m
        dx, dy = v.co.x, v.co.y - cy
        if v in border:
            k = math.hypot(dx / 2.5, dy / 1.55) or 1.0
            v.co.x, v.co.y = dx / k, cy + dy / k
        else:
            v.co.x, v.co.y = dx * .5, cy + dy * .5
    bm.normal_update()
    paint(color, rim, GREEN)                          # the green stripe splits round the oval
    res2 = bmesh.ops.inset_region(bm, faces=inner, thickness=0.5, depth=0.0, use_even_offset=True)
    ring = [f for f in res2["faces"] if f.calc_center_median().y < cy + 0.4]     # horseshoe lounge, open at the fore side
    inner2 = [f for f in inner if f.is_valid]
    pull(bm, color, ring, RED, lambda c: c + Vector((0, 0, 0.5)))
    bmesh.ops.inset_region(bm, faces=inner2, thickness=0.1, depth=-0.45, use_even_offset=True)
    paint(color, inner2, YELLOW)
    if tier >= 2:
        recess(bm, color, lf.faces((1, 2, 3, 7, 8), (3,)), 0.08, 0.08)
    if tier >= 3:
        pull(bm, color, lf.faces((2, 3, 7, 8, 9), (2,)), RED, lambda c: c + Vector((0, 0, 0.3)))


def promenade_C(bm, color, tier):
    """Heavy escort: an angular gun deck, widest in the middle, for one large turret (3.8 m). T2 side slits. T3 hatches."""
    lf = deck_loft(bm, color, [(0, *DJ), (-1.6, 3.2, 1.0), (-5.5, 3.6, .95), (-9, 3.0, .9), (-11, 2.4, .6), (-12.4, 1.8, .2)])
    if tier >= 2:
        recess(bm, color, lf.faces((1, 2, 3), (2,)), 0.08, 0.1)
    if tier >= 3:
        recess(bm, color, lf.faces((3, 4), (0,)), 0.2, 0.1, RED, True)


# ── engine (origin on the hull aft seat, runs aft) ───────────────────────────
# One shell: the hull ring morphs into the stern ring, the stern face is cut into one face per nozzle, and each is
# inset, pushed out as a cowl, inset again and pushed in as the throat (blue bottom = engine point).
def eng_ring(y, w, hi, lo, t, end):
    base = hring(y, w, hi, lo)
    right = [(x, y, z) for x, z in end]
    tgt = right + [(-x, yy, z) for x, yy, z in right[::-1]]
    return [tuple(Vector(a).lerp(Vector(b), t)) for a, b in zip(base, tgt)]


def engine(bm, color, tier, stations, end, cuts, length, role):
    rings = [eng_ring(*st, end) if len(st) == 5 else hring(*st) for st in stations]
    lf = loft(bm, color, rings, lambda k: 14 - k, painter=lambda s, i: GREEN if i == 15 else None)
    ring = lf.rings[-1]
    ends = set(ring)
    if "mid" in cuts:
        e_top = next(e for e in ring[15].link_edges if ring[0] in e.verts)
        e_keel = next(e for e in ring[7].link_edges if ring[8] in e.verts)
        mt = bmesh.utils.edge_split(e_top, ring[15], .5)[1]
        mk = bmesh.utils.edge_split(e_keel, ring[7], .5)[1]
        mt.co.z += 0.03
        mk.co.z -= 0.03
        ends |= {mt, mk}
    if "outer" in cuts:
        bmesh.ops.connect_verts(bm, verts=[ring[1], ring[6]])
        bmesh.ops.connect_verts(bm, verts=[ring[14], ring[9]])
    if "mid" in cuts:
        bmesh.ops.connect_verts(bm, verts=[mt, mk])
    if role == "C":
        belt(bm, color, lf, (1,), 0.4)
    if tier >= 2:
        recess(bm, color, lf.faces((0,), (3,)), 0.2, 0.1, RED)
    if tier >= 3:
        recess(bm, color, lf.faces((0,), (1,)), 0.14, 0.08, RED)
    bm.normal_update()
    faces = sorted((f for f in bm.faces if all(v in ends for v in f.verts)), key=lambda f: f.calc_center_median().x)
    assert len(faces) == (2 if cuts == ("mid",) else 4 if "mid" in cuts else 3), len(faces)
    # one stern fairing for all the nozzles: no slit between them
    bmesh.ops.inset_region(bm, faces=faces, thickness=0.12, depth=0.0, use_even_offset=True)
    c0 = sum((f.calc_center_median() for f in faces), Vector()) / len(faces)
    caps = pull(bm, color, faces, RED, lambda co: c0 + Vector((co.x - c0.x, 0, 0)) * 0.94 + Vector((0, co.y - c0.y, co.z - c0.z)) * 0.9 + Vector((0, -length, 0)))
    for cap in sorted(caps, key=lambda f: f.calc_center_median().x):
        x = cap.calc_center_median().x
        if role == "A":
            mouth(bm, color, cap, "oval", 1.45, 0.95, depth=1.0, lip=0.18)
        elif role == "B":
            mouth(bm, color, cap, "slot", 1.3, 0.4, depth=0.9, lip=0.12)
        elif abs(x) < 0.5:
            mouth(bm, color, cap, "ring", 1.0, 1.0, depth=1.0, lip=0.16)
        else:
            mouth(bm, color, cap, "oval", 0.76, 0.48, depth=0.8, lip=0.14)


def lobe(cx, r, n=8, a0=100):
    """Right half of a stern ring: n points on an arc of a circle (angles a0 to -a0), x from the lobe centre."""
    return [(cx + r * math.cos(math.radians(a0 - i * 2 * a0 / (n - 1))), r * math.sin(math.radians(a0 - i * 2 * a0 / (n - 1))))
            for i in range(n)]


def engine_A(bm, color, tier):
    """Cruise: two wide oval drives in one stern fairing."""
    end = lobe(1.7, 1.55)
    engine(bm, color, tier, [(0, 1, 2, -2.2), (-1.8, .96, 1.85, -2.1, .3), (-3.6, .93, 1.5, -1.8, .75), (-5.2, .93, 1.5, -1.6, 1)],
           end, ("mid",), 2.6, "A")


def engine_B(bm, color, tier):
    """Luxury: two halves of a flush slot bar, one fairing."""
    end = [(.35, .9), (1.4, .9), (2.5, .9), (3.45, .7), (3.45, -.7), (2.5, -.9), (1.4, -.9), (.35, -.9)]
    engine(bm, color, tier, [(0, 1, 2, -2.2), (-1.6, .98, 1.8, -2.1, .3), (-3.4, .95, 1.3, -1.6, .75), (-5.2, .95, 1.0, -1.1, 1)],
           end, ("mid",), 2.4, "B")


def engine_C(bm, color, tier):
    """Heavy escort: a centre ring and two ovals, behind an armour belt, one fairing."""
    end = [(.6, 1.45), (1.45, .8), (2.3, .75), (3.1, .45), (3.1, -.45), (2.3, -.75), (1.45, -.8), (.6, -1.45)]
    engine(bm, color, tier, [(0, 1, 2, -2.2), (-1.8, .98, 1.9, -2.1, .3), (-3.5, .95, 1.5, -1.8, .75), (-5.2, .95, 1.4, -1.5, 1)],
           end, ("outer",), 2.6, "C")


# ── gallery (right side; origin on the hull side flange) ─────────────────────
def gallery_A(bm, color, tier):
    """Cruise: a boat deck with a launch boat on two davits. T2 deck windows. T3 boat canopy."""
    lf = tube(bm, color, [(-5.6, 1.4, -.2, .5, .3), (-4.6, 1.4, -.2, 1.9, .65), (-3.2, 1.4, -.2, 2.4, .85),
                          (3.2, 1.4, -.2, 2.4, .85), (4.6, 1.4, -.2, 1.9, .65), (5.6, 1.4, -.2, .5, .3)])
    boat = tube(bm, color, [(-4.6, 2.9, 1.0, .1, .1), (-3.4, 2.9, 1.0, .6, .45), (-0.5, 2.9, 1.0, .75, .55),
                            (2.5, 2.9, 1.0, .7, .5), (4.0, 2.9, 1.0, .35, .3), (4.6, 2.9, 1.0, .12, .12)], bands=())
    for y in (-2.2, 2.2):
        poly = [(.9, .3), (.9, 2.3), (1.4, 2.9), (2.5, 2.9), (3.2, 2.3), (3.2, 1.4), (2.8, 1.4), (2.8, 2.0), (2.4, 2.4),
                (1.6, 2.4), (1.3, 2.0), (1.3, .3)]
        slab(bm, color, poly, lambda u, v, w, y=y: (u, y + w, v), .17, RED, .15, GREEN)
    if tier >= 2:
        recess(bm, color, lf.faces(range(1, 4), (11,)), 0.13, 0.1)
    if tier >= 3:
        recess(bm, color, boat.faces((2, 3), (2,), both=False), 0.1, 0.08)


def gallery_B(bm, color, tier):
    """Luxury: a swept wing suite that thickens into the hull: solid rim, roof ribs and 4 panes of mixed size a side;
    the small gimbal gun port is in the nose. T2 side suite windows. T3 deck skylights."""
    lf = tube(bm, color, [(5.8, .45, .1, .35, .22), (4.6, .15, .1, 1.4, .5), (2.2, 1.0, .1, 2.3, .6), (0, 1.7, .1, 2.9, .65),
                          (-2.6, 1.8, .1, 3.0, .6), (-5, 1.1, .1, 2.3, .5), (-5.8, .2, .1, 1.4, .3)])
    for v in lf.caps[0].verts[:0]:
        pass
    for v in {v for f in lf.seg.values() for v in f.verts} | set(lf.caps[1].verts) | set(lf.caps[0].verts):
        v.co.z = .1 + (v.co.z - .1) * (1 + 0.8 * max(0.0, min(1.0, (2.0 - v.co.x) / 3.2)))   # thicker toward the hull
    bm.normal_update()
    recess(bm, color, lf.faces((1,), (1, 2, 3), both=False), 0.09, 0.08)           # large
    recess(bm, color, lf.faces((2,), (2,), both=False), 0.09, 0.08)                # small
    recess(bm, color, lf.faces((3,), (1, 2, 3), both=False), 0.09, 0.08)           # medium
    recess(bm, color, lf.faces((4,), (2,), both=False), 0.07, 0.08)                # small
    recess(bm, color, [lf.caps[1]], 0.07, 0.25, RED)                               # gun port in the nose
    if tier >= 2:
        recess(bm, color, lf.faces((2, 3), (11,), both=False), 0.1, 0.08, single=True)
    if tier >= 3:
        recess(bm, color, lf.faces((2, 3), (0,), both=False), 0.1, 0.08, single=True)


def gallery_C(bm, color, tier):
    """Heavy escort: a wedge sponson that grows outward, the turret on its outer end. T2 side vents. T3 armour blade."""
    lf = tubex(bm, color, [(-1.0, -2.5, -.1, 2.6, .8), (1.0, -2.6, -.1, 3.1, .95), (2.8, -2.5, -.1, 3.7, 1.1),
                           (4.4, -2.4, -.1, 4.1, 1.2)], n=8, cap1=RED)
    if tier >= 2:
        recess(bm, color, [lf.seg[r, 0] for r in (1, 2)] + [lf.seg[r, 4] for r in (1, 2)], 0.2, 0.14, RED, True)
    if tier >= 3:
        pull(bm, color, [lf.seg[r, 1] for r in (1, 2)], GREEN, lambda c: c + Vector((0, 0, 0.6)))


# ── fantail (right side; origin on the hull shoulder, aft) ───────────────────
def fantail_A(bm, color, tier):
    """Cruise: a swept vane with a small aft-facing turret. T2 raked winglet pulled out of the tip. T3 a trailing flap."""
    poly = [(-1.0, 1.2), (2.2, -.8), (4.6, -5.5), (4.6, -7.2), (2.0, -6.4), (-1.0, -3.4)]
    lf = slab(bm, color, poly, lambda u, v, w: (u, v, w), .3, GREEN, .08, GREEN)
    if tier >= 2:
        pull(bm, color, [lf.seg[0, 2], lf.seg[1, 2]], GREEN, lambda c: c + Vector((0.3, -0.9, 2.5)))
    if tier >= 3:
        pull(bm, color, [lf.seg[0, 4], lf.seg[1, 4]], RED, lambda c: c + Vector((-0.3, -0.9, 0)))


def fantail_B(bm, color, tier):
    """Luxury: a tall swept sail fin, thick at the root, leaning out 25 degrees. T2 a window in the sail. T3 a trailing strake."""
    lean = math.tan(math.radians(25))
    poly = [(1.8, -0.6), (-5.8, -0.6), (-6.6, .6), (-5.6, 3.2), (-4.2, 5.4), (-2.8, 5.8), (-1.4, 3.6), (0.4, 1.4)]
    lf = slab(bm, color, poly, lambda u, v, w: (w + v * lean, u, v), .55, GREEN, .12, GREEN)
    if tier >= 2:
        recess(bm, color, [lf.caps[1]], 0.9, 0.1)
    if tier >= 3:
        pull(bm, color, [lf.seg[0, 2], lf.seg[1, 2]], GREEN, lambda c: c + Vector((0.2, -2.0, -0.3)))


def fantail_C(bm, color, tier):
    """Heavy escort: a big armoured drive block that wraps the stern corner, its nozzle cowl pulled out of the aft face,
    and an aft-facing turret. T2 hatches. T3 an armour hump."""
    lf = tube(bm, color, [(1.5, 2.0, 0, .9, .6), (0.4, 2.0, 0, 2.2, 1.3), (-3.0, 2.0, 0, 2.5, 1.5), (-6.5, 1.7, 0, 2.5, 1.45),
                          (-9.5, 1.0, 0, 2.2, 1.3), (-11.2, .2, 0, 1.6, 1.0)], n=8)
    if tier >= 2:
        recess(bm, color, lf.faces((1, 2, 3), (0,), both=False), 0.16, 0.12, RED, True)
    if tier >= 3:
        pull(bm, color, [lf.seg[r, 1] for r in (2, 3)], GREEN, lambda c: c + Vector((0.4, 0, 0.8)))
    c = lf.caps[1].calc_center_median()
    cap = pull(bm, color, [lf.caps[1]], RED, lambda co: c + (co - c) * 0.8 + Vector((0, -1.6, 0)))[0]
    mouth(bm, color, cap, "oval", 0.7, 0.95, depth=0.8, lip=0.14)


# ── Blender objects ──────────────────────────────────────────────────────────
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0

MATERIAL = bpy.data.materials.new("civic_vertex_colour")
MATERIAL.use_nodes = True
attr = MATERIAL.node_tree.nodes.new("ShaderNodeVertexColor")
attr.layer_name = "Color"
MATERIAL.node_tree.links.new(attr.outputs["Color"], MATERIAL.node_tree.nodes["Principled BSDF"].inputs["Base Color"])


def mesh_of(name, bm, mirror=False):
    """Finish a part: smooth with sharp edges marked. mirror = left side."""
    open_edges = [e for e in bm.edges if len(e.link_faces) != 2]
    assert not open_edges, f"{name}: {len(open_edges)} open edges"
    if mirror:
        for v in bm.verts:
            v.co.x = -v.co.x
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    bent = [f for f in bm.faces if len(f.verts) > 3 and
            max(abs((v.co - f.calc_center_median()).dot(f.normal)) for v in f.verts) > 0.04]
    if bent:     # a quad that twists more than 4 cm becomes two triangles
        bmesh.ops.triangulate(bm, faces=bent, quad_method="SHORT_EDGE")
    bm.normal_update()
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = e.calc_face_angle() < math.radians(34)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(MATERIAL)
    me.color_attributes.active_color_index = me.color_attributes.render_color_index = 0
    return me


def link(name, data, parent=None, loc=(0, 0, 0), yaw=0.0):
    ob = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent, ob.location = parent, Vector(loc)
    ob.rotation_euler.z = yaw
    return ob


def turret_mesh(size):
    """Low smooth turret: a red ring band and a green dome. Its front (+Y) carries the socket."""
    h = SIZE_W[size] / 2
    st = [(-1.0, .8, .5), (-.5, 1, .8), (.5, .95, .75), (1.0, .6, .45)]
    prof = [(1.0, 0), (1.0, .28), (.78, .7), (.42, 1.0), (-.42, 1.0), (-.78, .7), (-1.0, .28), (-1.0, 0)]
    rings = [[(w * h * px, y * h, ht * h * pz) for px, pz in prof] for y, w, ht in st]
    bm, color = new_bm()
    loft(bm, color, rings, lambda k: k, painter=lambda s, i: GREEN if i in (1, 2, 3, 4, 5) else None)
    return mesh_of("turret_" + size, bm)


TURRETS = {s: turret_mesh(s) for s in SIZES}


def top_z(part_ob, x, y):
    tree = BVHTree.FromPolygons([v.co for v in part_ob.data.vertices], [p.vertices for p in part_ob.data.polygons])
    return tree.ray_cast(Vector((x, y, 30)), Vector((0, 0, -1)))[0].z


def turret(part_ob, name, mount, size, x, y, yaw=0.0):
    """A turret on the highest point under (x, y), one hardpoint socket at its front. yaw 180 faces aft at rest."""
    h = SIZE_W[size] / 2
    t = link(f"turret_{mount}__{name}", TURRETS[size], part_ob, (x, y, top_z(part_ob, x, y) - 0.05 * h), yaw)
    link(f"HardpointEmpty_{mount}_{size}__{name}", None, t, (0, 0.85 * h, 0.5 * h))


def socket(part_ob, name, mount, size, x, y, z):
    """A fixed or gimbal mount: an empty at a visible gun port, not under a turret."""
    link(f"HardpointEmpty_{mount}_{size}__{name}", None, part_ob, (x, y, z))


# part -> role letter -> (builder, mounts); a mount = (id with {s} for l/r, kind, base size, x, y, z, yaw degrees).
# Positions are for the right side; the left side mirrors x and the yaw.
SHAPES = {
    "hull": {"A": hull_A, "B": hull_B, "C": hull_C},
    "bridge": {"A": bridge_A, "B": bridge_B, "C": bridge_C},
    "promenade": {"A": promenade_A, "B": promenade_B, "C": promenade_C},
    "engine": {"A": engine_A, "B": engine_B, "C": engine_C},
    "gallery": {"A": gallery_A, "B": gallery_B, "C": gallery_C},
    "fantail": {"A": fantail_A, "B": fantail_B, "C": fantail_C},
}
MOUNTS = {
    ("hull", "A"): [("hull_full", "turret", "medium", 0, 17, 0, 0)],
    ("hull", "C"): [("hull_fixed_1", "socket", "medium", -1.4, 24.6, 1.2, 0), ("hull_fixed_2", "socket", "medium", 1.4, 24.6, 1.2, 0)],
    ("bridge", "C"): [("bridge_full", "turret", "small", 0, 2.2, 0, 0)],
    ("promenade", "A"): [("promenade_full", "turret", "small", 0, -9.0, 0, 0)],
    ("promenade", "C"): [("promenade_full", "turret", "large", 0, -5.5, 0, 0)],
    ("gallery", "B"): [("gallery_{s}_gimbal", "socket", "small", .45, 5.6, .1, 0)],
    ("gallery", "C"): [("gallery_{s}_partial", "turret", "medium", 3.3, -2.4, 0, -90)],
    ("fantail", "A"): [("fantail_{s}_partial", "turret", "small", 2.0, -3.2, 0, 180)],
    ("fantail", "C"): [("fantail_{s}_partial", "turret", "small", 2.0, -4.0, 0, 180)],
}


def grow(base, tier, main):
    """Tier 3: the main gun mount (the first of the part) is one size larger, not above large."""
    return SIZES[min(SIZES.index(base) + (1 if tier >= 3 and main else 0), 2)]


ids = [f"{a}{t:02d}" for a in "ABC" for t in (1, 2, 3)]
for part, makes in SHAPES.items():
    for letter, make in makes.items():
        for tier in (1, 2, 3):
            vid = f"{letter}{tier:02d}"
            for side in ("R", "L") if part in ("gallery", "fantail") else ("",):
                name = f"{part}_{side}_{vid}" if side else f"{part}_{vid}"
                bm, color = new_bm()
                make(bm, color, tier)
                ob = link(name, mesh_of(name, bm, side == "L"))
                if part == "hull":
                    for mark in ("bridge", "promenade", "engine", "gallery_r", "fantail_r"):
                        link(f"Mount_{mark}__{name}", None, ob, SEAT[mark])
                    for mark in ("gallery_l", "fantail_l"):
                        x, y, z = SEAT[mark[:-1] + "r"]
                        link(f"Mount_{mark}__{name}", None, ob, (-x, y, z))
                else:
                    link(f"Mount_hull__{name}", None, ob)
                for i, m in enumerate(MOUNTS.get((part, letter), [])):
                    mid, kind, _, x, y, z, yaw = m
                    sgn = -1 if side == "L" else 1
                    size = grow(m[2], tier, i == 0)
                    mid = mid.format(s=side.lower())
                    if kind == "turret":
                        turret(ob, name, mid, size, x * sgn, y, math.radians(yaw * sgn if abs(yaw) != 180 else yaw))
                    else:
                        socket(ob, name, mid, size, x * (sgn if part != "hull" else 1), y, z)
os.makedirs(DIR, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=DIR + "kit.blend")


# ── ship.tres ────────────────────────────────────────────────────────────────
def slot(name, categories, size="small"):
    return {"id": name, "categories": categories.split(), "size": size}


SHIELD = slot("hull_shield", "shield", "medium")
# position -> letter: (kind, hp, mass, power, price of tier 1, stats, [slots of tier 1, added at 2, added at 3])
# gallery and fantail: one side; the price is for the pair; module slots on the left part only.
PARTS = {
    "hull": {
        "A": ("cruise", 240, 1200, 8, 14000, {"power_capacity": 40},
              [[SHIELD, slot("hull_cargo", "cargo", "medium")], [slot("hull_utility", "utility")],
               [slot("hull_cargo_2", "cargo", "medium")]]),
        "B": ("luxury", 230, 1250, 8, 18000, {"steering_brake": 0.05, "alignment_drag_base": 0.04},
              [[SHIELD, slot("hull_utility", "utility", "medium")], [slot("hull_cargo", "cargo")],
               [slot("hull_utility_2", "utility", "medium")]]),
        "C": ("escort", 340, 1600, 10, 20000, {"thruster_force": 6000},
              [[SHIELD, slot("hull_shield_2", "shield", "medium")], [slot("hull_utility", "utility")],
               [slot("hull_cargo", "cargo")]]),
    },
    "bridge": {
        "A": ("cruise", 60, 250, 3, 5000, {"power_capacity": 10},
              [[slot("bridge_sensor", "sensor")], [slot("bridge_utility", "utility")], []]),
        "B": ("luxury", 55, 280, 5, 7000, {"power_regen": 5},
              [[slot("bridge_sensor", "sensor", "medium")], [slot("bridge_utility", "utility")], []]),
        "C": ("escort", 100, 380, 5, 7500, {"power_capacity": 30},
              [[slot("bridge_sensor", "sensor", "medium")], [slot("bridge_shield", "shield", "medium")], []]),
    },
    "promenade": {
        "A": ("cruise", 90, 450, 4, 6000, {"cargo_volume": 30},
              [[slot("promenade_cargo", "cargo", "medium")], [slot("promenade_utility", "utility")], []]),
        "B": ("luxury", 70, 380, 6, 7500, {"power_regen": 4},
              [[slot("promenade_utility", "utility", "medium")], [slot("promenade_utility_2", "utility")], []]),
        "C": ("escort", 130, 620, 5, 8000, {},
              [[slot("promenade_shield", "shield", "medium")], [slot("promenade_utility", "utility")], []]),
    },
    "engine": {
        "A": ("cruise", 90, 700, 16, 9000, {"thruster_force": 20000},
              [[slot("engine_boost", "boost", "medium")], [], [slot("engine_utility", "utility")]]),
        "B": ("luxury", 100, 760, 14, 11000, {"thruster_force": 28000, "power_regen": 6},
              [[slot("engine_boost", "boost", "medium")], [slot("engine_utility", "utility")], []]),
        "C": ("escort", 150, 960, 20, 13000, {"thruster_force": 55000},
              [[slot("engine_boost", "boost", "medium")], [], [slot("engine_shield", "shield", "medium")]]),
    },
    "gallery": {
        "A": ("cruise", 40, 180, 3, 5000, {"cargo_volume": 30},
              [[slot("gallery_cargo", "cargo", "medium")], [slot("gallery_utility", "utility")], []]),
        "B": ("luxury", 30, 120, 2, 4500, {"power_regen": 2},
              [[slot("gallery_utility", "utility")], [slot("gallery_sensor", "sensor")], []]),
        "C": ("escort", 70, 260, 5, 8000, {},
              [[], [slot("gallery_utility", "utility")], []]),
    },
    "fantail": {
        "A": ("cruise", 30, 100, 2, 3000, {"thruster_force": 3000, "max_torque": 600},
              [[], [slot("fantail_utility", "utility")], []]),
        "B": ("luxury", 25, 90, 1, 3500, {"steering_brake": 0.02},
              [[slot("fantail_utility", "utility")], [], []]),
        "C": ("escort", 60, 240, 4, 6000, {"thruster_force": 9000},
              [[], [slot("fantail_utility", "utility")], []]),
    },
}
TIER_PRICE = (1, 1.8, 3)


def entry(part, letter, tier, side):
    kind, hp, mass, power, price, stats, slots = PARTS[part][letter]
    up = tier - 1
    out = {"kind": kind, "tier": tier, "hp": round(hp * (1 + 0.15 * up)), "mass": round(mass * (1 + 0.05 * up)),
           "power_draw": power + (up * 0.5 if side else up),
           "price": round(price * TIER_PRICE[up] / (2 if side else 1))}
    for name, value in stats.items():
        value = value * (1 + 0.25 * up) if value > 0 else value
        out[name] = round(value, 3) if 0 < value < 1 else round(value)
    found = [s for group in slots[:tier] for s in group]
    if found and side != "R_":
        out["module_slots"] = found
    mounts = MOUNTS.get((part, letter), [])
    if mounts:
        out["hardpoints"] = {m[0].format(s=side[:1].lower()): grow(m[2], tier, k == 0) for k, m in enumerate(mounts)}
    return out


stats, worst = {}, 0
weapon_ids = []
for part, letters in PARTS.items():
    sides = ("L_", "R_") if part in ("gallery", "fantail") else ("",)
    worst += max(sum(entry(part, l, 3, s)["power_draw"] + LASER * len(entry(part, l, 3, s).get("hardpoints", {}))
                     for s in sides) for l in letters)
    for letter in letters:
        for tier in (1, 2, 3):
            for side in sides:
                e = stats[f"{part}_{side}{letter}{tier:02d}"] = entry(part, letter, tier, side)
                for w in e.get("hardpoints", {}):
                    if w not in weapon_ids:
                        weapon_ids.append(w)
assert worst + DEFAULT_EXTRAS <= CORE_FIT_POWER, f"power {worst} + {DEFAULT_EXTRAS} > {CORE_FIT_POWER}"

TYPE = {"full": "full_turret", "partial": "partial_turret", "gimbal": "gimbal", "fixed": "fixed"}
types = {w: TYPE[w.split("_")[-1] if w.split("_")[-1] in TYPE else w.split("_")[-2]] for w in weapon_ids}
base_price = sum(stats[n]["price"] for n in ("hull_A01", "bridge_A01", "promenade_A01", "engine_A01", "gallery_L_A01",
                                             "gallery_R_A01", "fantail_L_A01", "fantail_R_A01"))
slots = [{"parts": {p: p + "_%s"}, "ids": ids} for p in ("hull", "bridge", "promenade", "engine")]
slots.append({"parts": {"gallery_l": "gallery_L_%s", "gallery_r": "gallery_R_%s"}, "ids": ids})
slots.append({"parts": {"fantail_l": "fantail_L_%s", "fantail_r": "fantail_R_%s"}, "ids": ids})
data = {
    "base_stats": {"cargo_volume": 150, "hp": 200, "mass": 1800, "max_speed": 220, "linear_drag": 0.6,
                   "angular_drag": 3, "steering_brake": 0.5, "alignment_drag_base": 0.3, "thruster_force": 260000,
                   "torque_thrust_ratio": 0.28, "gyration_radius": 1.6, "max_torque": 16000, "power_capacity": 380,
                   "power_regen": 60},
    "part_stats": stats,
}
tail = {
    "hardpoint_types": types,
    "turret_arcs": {w: (360 if t == "full_turret" else 120) for w, t in types.items() if t.endswith("turret")},
    "default_loadout": {"weapons": {w: "pulse_laser-small" for w in weapon_ids},
                        "fire_groups": {w: [1] for w in weapon_ids},
                        "core": "core_civic_large", "modules": {"hull_shield": "shield_standard"}},
    "kit": {"parts_file": "kit.blend", "slots": slots,
            "joins": [["bridge", "hull", "Mount_bridge", "Mount_hull"], ["promenade", "hull", "Mount_promenade", "Mount_hull"],
                      ["engine", "hull", "Mount_engine", "Mount_hull"],
                      ["gallery_l", "hull", "Mount_gallery_l", "Mount_hull"], ["gallery_r", "hull", "Mount_gallery_r", "Mount_hull"],
                      ["fantail_l", "hull", "Mount_fantail_l", "Mount_hull"], ["fantail_r", "hull", "Mount_fantail_r", "Mount_hull"]],
            "centre": True},
    "variants": {"civic_sovereign_a": {"display_name": "Sovereign", "rarity": "uncommon",
                                       "kit_id": "kit:A01-A01-A01-A01-A01-A01"}},
    "assets": {},
    "effects": {"explosion": {"id": "explosion", "scale": 2.0}, "shield_hit": "shield_ripple"},
}
dump = lambda d: "".join(f"{k} = {json.dumps(v)}\n" for k, v in d.items())
open(DIR + "ship.tres", "w").write(f'''[gd_resource type="Resource" load_steps=2 format=3]

[ext_resource type="Script" path="res://core/resources/ShipDefinition.gd" id="1"]

[resource]
script = ExtResource("1")
ship_class = "civic_sovereign"
display_name = "Sovereign"
class_type = "frigate"
size_class = &"frigate"
roles = Array[StringName]([&"escorted"])
base_value = {base_price}
description = "Civic Transit Union superyacht frigate built from the kit (hull, bridge, promenade, engine, galleries, fantails). Each part has a role; numbers from assets/blender/shipgen/civic_sovereign.py."
{dump(data)}core_size = "large"
{dump(tail)}''')
tris = sum(len(o.data.polygons) for o in bpy.data.objects if o.type == "MESH")
print(f"BUILT {len(stats)} stat entries, highest part power {worst}, base price {base_price}, mounts {weapon_ids}")
for n in ("hull_A01", "hull_C01", "bridge_B03", "promenade_B01", "engine_C01", "gallery_R_B01", "fantail_R_B01"):
    ob = bpy.data.objects[n]
    print("BOX", n, [round(d, 1) for d in ob.dimensions], "tris", sum(len(p.vertices) - 2 for p in ob.data.polygons))

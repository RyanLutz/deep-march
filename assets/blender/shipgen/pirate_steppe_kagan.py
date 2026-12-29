"""Steppe Horde Kagan (pirate capital ship). Builds content/ships/steppe_kagan/kit.blend from nothing and writes
ship.tres. Safe to run again.
    Blender -b --python pirate_steppe_kagan.py
Plan: docs/spec/system-shipgen/system-shipgen.md, "Pirate capital ships". Slots: hull, citadel, engine, horn_l/r
(bow horns), pod_l/r (flank pods). One shape and tier (A01).
Frame: +Y forward, +Z up, metres. Colours: RED = grey-brown primary, GREEN = rust-red lamellae.
Extra closed shells set into a body (audit exceptions): lamellar plates, spine rails and rungs, barbettes, nozzle
drums, pipes, fins, masts, inner tusks, horn ridges.
"""
import json, math, os
import bpy, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sizes import omf, omf_parts
from pirate_steppe_nozzles import port, pair, ring, slits

DIR = os.path.abspath(os.path.dirname(__file__) + "/../../../content/ships/steppe_kagan") + "/"
RED, GREEN, YELLOW, BLUE = (1, 0, 0, 1), (0, 1, 0, 1), (1, 1, 0, 1), (0, 0, 1, 1)
CORE_FIT_POWER, DEFAULT_EXTRAS = 240, 8
# turret per size (metres): ring radius, gun height, gun x offsets, mantlet face y, roof height, gun model scale
GUNS = {"small": (1.4, .95, (0,), 1.5, 1.6, 1.0), "medium": (2.2, 1.4, (-.75, .75), 2.3, 2.35, 1.6),
        "large": (3.1, 1.95, (-1.15, 1.15), 3.1, 3.3, 2.4)}
WEAPON = {"small": "autocannon-small", "medium": "autocannon-medium", "large": "autocannon-large"}


# ── mesh helpers ─────────────────────────────────────────────────────────────
def paint(color, faces, col):
    for f in faces:
        for loop in f.loops:
            loop[color] = col


def loft(bm, color, rings, col=RED, painter=None, cap0=None, cap1=None):
    """A closed shell through rings of equal size. Returns ({(row, segment): face}, (cap0, cap1))."""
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
    return seg, caps


def pull(bm, color, faces, col, move):
    """Extrude faces as one region; move(co) places the new vertices. Returns the new cap faces."""
    geom = bmesh.ops.extrude_face_region(bm, geom=faces)["geom"]
    verts = [g for g in geom if isinstance(g, bmesh.types.BMVert)]
    caps = [g for g in geom if isinstance(g, bmesh.types.BMFace)]
    bmesh.ops.delete(bm, geom=[f for f in faces if f.is_valid], context="FACES")
    for v in verts:
        v.co = move(v.co.copy())
    paint(color, {f for v in verts for f in v.link_faces}, col)
    bm.normal_update()
    return caps


def recess(bm, color, faces, frame, depth, pane, rim=RED):
    """One sunk pane per face."""
    bm.normal_update()
    bmesh.ops.inset_individual(bm, faces=faces, thickness=frame, use_even_offset=True)
    paint(color, faces, rim)
    bmesh.ops.inset_individual(bm, faces=faces, thickness=0.02, depth=-depth, use_even_offset=True)
    paint(color, faces, pane)


def tube(bm, color, path, radii, n=6, col=RED, painter=None):
    """A closed tapered tube along a path. radii = (half width, half height) per point; the first axis is level."""
    pts = [Vector(p) for p in path]
    rings = []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        u = d.cross(Vector((0, 0, 1)))
        u = u.normalized() if u.length > 1e-3 else Vector((1, 0, 0))
        w = u.cross(d).normalized()
        rx, rz = radii[i]
        rings.append([p + u * rx * math.cos(a) + w * rz * math.sin(a)
                      for a in (math.pi / n + j * 2 * math.pi / n for j in range(n))])
    return loft(bm, color, rings, col, painter)


def box(bm, color, x0, x1, y0, y1, z0, z1, col=RED, c=0.2):
    """A chamfered bar."""
    def ring(z, k):
        return [(x0 + k, y0 + k, z), (x1 - k, y0 + k, z), (x1 - k, y1 - k, z), (x0 + k, y1 - k, z)]
    loft(bm, color, [ring(z0, 0), ring(z1 - c, 0), ring(z1, c)], col)


def plate(bm, color, corners, z_of, lifts, col, sink=0.35, th=0.22):
    """One lamella: corners = 4 (x, y) going round; its top is lifts[i] above the surface z_of(x, y)."""
    cx = sum(p[0] for p in corners) / len(corners)
    cy = sum(p[1] for p in corners) / len(corners)
    def ring(k, dz):
        out = []
        for (x, y), h in zip(corners, lifts):
            px, py = x + (cx - x) * k, y + (cy - y) * k
            out.append((px, py, z_of(px, py) + (h + dz if dz is not None else -sink)))
        return out
    loft(bm, color, [ring(0, None), ring(0, -th * 0.6), ring(0.09, 0.0)], col)


def scale(bm, color, x0, x1, y0, y1, z_of, col=GREEN, up=0.0, lift=1.0, bend=0.0, x0a=None, x1a=None, sink=0.4):
    """One armour scale: fore edge (y0) low, pointed rear edge (tip at y1) lifted over the next one. x0..x1 = sides,
    x0a..x1a = sides at the rear. bend = a sprung outer rear corner."""
    x0a, x1a = x0 if x0a is None else x0a, x1 if x1a is None else x1a
    tail = y1 + (y0 - y1) * 0.3
    corners = [(x0, y0), (x1, y0), (x1a, tail), ((x0a + x1a) / 2, y1), (x0a, tail)]
    hi = up + lift
    loft_lifts = [up + .35, up + .35, hi + bend, hi + .1, hi]
    cx = sum(c[0] for c in corners) / 5
    cy = sum(c[1] for c in corners) / 5
    top = [(x + (cx - x) * .12, y + (cy - y) * .12) for x, y in corners]
    loft(bm, color, [[(x, y, z_of(x, y) - sink) for x, y in corners],
                     [(x, y, z_of(x, y) + h) for (x, y), h in zip(top, loft_lifts)]], col,
         lambda r, i: RED if i in (2, 3) else None)      # worn bare metal along the lifted rear edge


def drum(bm, color, x, z, y0, y1, r, throat=True, n=10, col=RED, bands=True):
    """A closed nozzle or port running aft from y0 (inside the body) to y1: ribbed casing, lip, sunk throat."""
    d = 1 if y1 > y0 else -1
    L = abs(y1 - y0)
    st = [(0, .8), (L * .12, .9)]
    if bands:
        for t in (.3, .52, .74):
            st += [(L * t, .9), (L * t + .1, 1.0), (L * (t + .09), 1.0), (L * (t + .09) + .1, .9)]
    st += [(L - 1.0, .9), (L - .7, 1.1), (L, 1.1), (L, .78), (L - min(1.6, L * .4), .6)]
    rings = [[(x + r * k * math.cos(a), y0 + d * t, z + r * k * math.sin(a))
              for a in (math.pi / n + i * 2 * math.pi / n for i in range(n))] for t, k in st]
    inner = len(st) - 2
    loft(bm, color, rings, col, lambda s, i: (BLUE if throat else None) if s == inner else None,
         cap1=BLUE if throat else col)


# ── hull ─────────────────────────────────────────────────────────────────────
# (y, half beam, deck height)
HS = [(-18, 11.0, 4.0), (-12, 12.0, 4.2), (-3, 12.8, 4.3), (2, 13.0, 4.3), (8, 12.9, 4.0), (10, 12.6, 3.8),
      (15, 11.6, 3.5), (19, 10.3, 3.2), (23, 9.0, 2.7), (27, 7.4, 2.1), (30, 5.8, 1.5)]
CH = 2.3   # half width of the centre channel
SEAT = {"citadel": (0, -10.0, 4.1), "engine": (0, -17.8, 0), "horn_r": (7.6, 21.0, -1.0), "pod_r": (12.0, -12.0, -0.2)}


def at(y):
    if y <= HS[0][0]:
        return HS[0][1], HS[0][2]
    for (ya, wa, ta), (yb, wb, tb) in zip(HS, HS[1:]):
        if y <= yb:
            k = (y - ya) / (yb - ya)
            return wa + (wb - wa) * k, ta + (tb - ta) * k
    return HS[-1][1], HS[-1][2]


def surf(x, y):
    """Height of the upper hull at (x, y); past the beam the last slope runs on (the plates overhang)."""
    w, T = at(y)
    pts = [(0, T), (.42 * w, T), (.74 * w, T - .9), (w, T - 2.7)]
    x = abs(x)
    for (xa, za), (xb, zb) in zip(pts, pts[1:]):
        if x <= xb:
            return za + (zb - za) * max(0, x - xa) / (xb - xa)
    (xa, za), (xb, zb) = pts[-2], pts[-1]
    return zb + (zb - za) * (x - xb) / (xb - xa)


def hring(y, w, T):
    lo = -1.9 if y < 20 else -1.9 + (y - 20) * .08
    B = -4.2 if y < 14 else -4.2 + (y - 14) * .14
    right = [(CH, T), (.42 * w, T), (.74 * w, T - .9), (w, T - 2.7), (.9 * w, lo), (.55 * w, B)]
    return [(x, y, z) for x, z in right] + [(-x, y, z) for x, z in right[::-1]]


def barbette(bm, color, x, y, z, size, depth):
    """The raised drum under a turret; its flat top at z is the turret base."""
    r = GUNS[size][0]
    def ring(k, h):
        return [(x + r * k * math.cos(a), y + r * k * math.sin(a), z + h) for a in (i * math.tau / 10 for i in range(10))]
    loft(bm, color, [ring(1.22, -depth), ring(1.22, -.45), ring(1.04, 0)], RED,
         lambda s, i: GREEN if s == 1 and i % 2 else None)


def casemate(bm, color, x, y0, y1, z, r):
    """Armoured gun port for a fixed medium gun: octagonal sleeve from y0 (in the body) to the face at y1, a thick
    muzzle collar and one lamella hood. The gun's own body hides behind the face."""
    st = [(y0, 1.0), (y1 - 1.3, 1.0), (y1 - 1.1, 1.2), (y1 - .15, 1.2), (y1, 1.0)]
    loft(bm, color, [[(x + r * k * math.cos(a), y, z + r * k * math.sin(a))
                      for a in (math.pi / 8 + i * math.tau / 8 for i in range(8))] for y, k in st], RED,
         lambda s, i: GREEN if s == 2 else None)
    scale(bm, color, x - r * .85, x + r * .85, y1 - 1.0, y1 - 3.6, lambda xx, yy: z + r * .95, GREEN, 0.0, .6, sink=.5)


# mounts per part: (id, kind, size, x, y, z, yaw). Right side for the pair parts.
def mounts_of(part):
    return {
        "hull": [("hull_full", "turret", "large", 0, 16.5, 4.6, 0),
                 ("hull_partial_1", "turret", "medium", 15.4, 2.0, 4.4, -90),
                 ("hull_partial_2", "turret", "medium", -15.4, 2.0, 4.4, 90),
                 ("hull_fixed_1", "socket", "medium", -1.7, 31.7, -0.9, 0),
                 ("hull_fixed_2", "socket", "medium", 1.7, 31.7, -0.9, 0)],
        "citadel": [("citadel_full", "turret", "large", 0, -0.3, 12.0, 0),
                    ("citadel_partial_1", "turret", "small", 5.7, 3.6, 4.1, -30),
                    ("citadel_partial_2", "turret", "small", -5.7, 3.6, 4.1, 30)],
        "engine": [("engine_partial", "turret", "medium", 0, -11.0, 7.8, 180)],
        "pod": [("pod_{s}_partial", "turret", "large", 5.2, -0.5, 5.4, -90),
                ("pod_{s}_fixed", "socket", "medium", 7.6, 7.5, -0.4, 0)],
    }.get(part, [])


def barbettes(bm, color, part, depth):
    for m in mounts_of(part):
        if m[1] == "turret":
            barbette(bm, color, m[3], m[4], m[5], m[2], depth[m[2]])


def hull(bm, color):
    seg, caps = loft(bm, color, [hring(*s) for s in HS], RED)
    # channel: sunk from the citadel to the foredeck turret, and again at the bow
    for rows in (range(1, 5), range(8, 10)):
        pull(bm, color, [seg[r, 11] for r in rows], RED, lambda c: c + Vector((0, 0, -1.3)))
    # side bays: pushed out of the hull side, then a deep mouth
    for k, sx in ((3, 1), (7, -1)):
        caps_ = pull(bm, color, [seg[r, k] for r in (2, 3)], RED, lambda c, s=sx: Vector((s * 18.0, c.y, c.z + 1.1 if c.z > 0 else c.z - 1.2)))
        bmesh.ops.inset_region(bm, faces=caps_, thickness=0.7, use_even_offset=True)
        paint(color, [f for c_ in caps_ for e in c_.edges for f in e.link_faces if f not in caps_], GREEN)
        inner = pull(bm, color, caps_, RED, lambda c, s=sx: Vector((s * 11.6, c.y, c.z)))
        recess(bm, color, inner, 0.9, 0.15, YELLOW, GREEN)
    # exposed bracing: sunk panels along the lower sides
    for k in (3, 7):
        recess(bm, color, [seg[r, k] for r in (0, 4, 5, 6, 7, 8, 9)], 0.45, 0.45, RED)
    # red strake under the bracing
    for s in (1, -1):
        ys = (4, 10, 15, 19, 23)
        tube(bm, color, [(s * (.9 * at(y)[0] + .15), y, -2.1) for y in ys], [(.55, .4)] * len(ys), 4, GREEN)
    # lamellar scales: three columns a side, staggered; rows shrink with the beam toward bow and stern
    cols = ((.33, .60, .8), (.55, .83, .4), (.78, 1.08, 0.0))       # inner, outer (of the beam), lift of the column
    bare = {(0, 5, 1), (1, 2, -1), (1, 7, 1), (2, 3, -1), (0, 8, -1)}   # (column, row, side): replaced plates
    missing = {(1, 5, -1), (2, 6, 1)}
    bent = {(0, 2, -1), (1, 4, 1), (2, 2, -1), (0, 7, 1)}
    for j, (a, b, up) in enumerate(cols):
        y = 30.0 - j * 1.6
        i = 0
        while y > -16.5:
            pitch = max(2.5, .31 * at(y - 2)[0])
            y1 = max(y - pitch * 1.4, -18.3)
            for side in (1, -1):
                if j == 2 and y > -3 and y1 < 7:      # the side bay sticks out here
                    continue
                wf, wa = at(y)[0], at(y1)[0]
                in_f, in_a = a * wf, a * wa
                if y1 > 20 or (y > 18 and y1 < 20):    # leave the bow channel open
                    in_f, in_a = max(in_f, CH + .15), max(in_a, CH + .15)
                out_f, out_a = max(b * wf, in_f + .9), max(b * wa, in_a + .9)
                key = (j, i, side)
                if key in missing:                     # bare frame shows where a scale was torn off
                    for t in (.3, .65):
                        yy = y + (y1 - y) * t
                        tube(bm, color, [(side * x, yy, surf(x, yy) + .15) for x in (in_f, (in_f + out_f) / 2, out_f)],
                             [(.25, .25)] * 3, 4)
                    continue
                scale(bm, color, side * in_f, side * out_f, y, y1, surf, RED if key in bare else GREEN, up,
                      1.4, 1.1 if key in bent else 0.0, side * in_a, side * out_a)
            y -= pitch
            i += 1
    # the two pointed prows of the armour, past the jaw
    for s in (1, -1):
        plate(bm, color, [(s * 2.5, 34.6), (s * 3.4, 34.4), (s * 6.0, 29.0), (s * 2.5, 29.0)],
              lambda x, y: 1.4 - (y - 29) * .25, [.3, .3, 1.0, 1.0], GREEN, sink=1.3, th=.4)
    # bay roofs: two big scales each way
    for side in (1, -1):
        for x0, x1, up in ((12.2, 15.5, .45), (15.2, 18.4, 0.0)):
            for i, y in enumerate((7.2, 2.4)):
                z = lambda x, yy: at(yy)[1] - 1.55
                col = RED if (side, i, up) == (-1, 1, 0.0) else GREEN
                scale(bm, color, side * x0, side * x1, y - up, y - 5.8 - up * .5, z, col, up, .9, sink=.9)
    # spine: two raised rails with rungs over the channel, braces out to the plates
    for s in (1, -1):
        ys = (-9, -7, -1, 4, 10, 12.5)
        tube(bm, color, [(s * 2.15, y, at(y)[1] + (.15 if y in (-9, 12.5) else 1.15)) for y in ys], [(.45, .5)] * len(ys), 4)
    for i in range(9):
        y = -7.0 + i * 2.1
        T = at(y)[1]
        box(bm, color, -2.2, 2.2, y, y + .75, T - .2, T + .65, GREEN if i % 4 == 2 else RED)
        if i % 2 == 0:
            for s in (1, -1):
                tube(bm, color, [(s * 2.2, y + .4, T + .8), (s * 5.0, y + .4, T + .35)], [(.28, .28)] * 2, 4)
    # bow channel ribs
    for y in (24.0, 26.2):
        T = at(y)[1]
        box(bm, color, -2.6, 2.6, y, y + .7, T - 1.5, T - .5)
    # bow jaw: a thick grey lip with the two fixed gun casemates
    box(bm, color, -3.6, 3.6, 29.2, 30.9, -2.6, -1.2, RED, .35)
    for s in (1, -1):
        casemate(bm, color, s * 1.7, 28.6, 32.4, -0.9, 1.05)
    barbettes(bm, color, "hull", {"large": 2.0, "medium": 2.2})


# ── citadel (origin on the hull deck seat) ───────────────────────────────────
def octo(z, hx, y0, y1, c):
    """Octagon at height z: half width hx, from y0 (aft) to y1 (fore), corners cut by c."""
    return [(hx, y0 + c, z), (hx, y1 - c, z), (hx - c, y1, z), (-hx + c, y1, z), (-hx, y1 - c, z), (-hx, y0 + c, z),
            (-hx + c, y0, z), (hx - c, y0, z)]


def citadel(bm, color):
    # two-step base, neck and a head that overhangs the neck, with a slit window band
    seg, _ = loft(bm, color, [octo(-1.2, 8.4, -8.6, 8.0, 2.8), octo(1.8, 8.0, -8.4, 7.2, 2.8), octo(3.0, 6.3, -7.6, 5.8, 2.3),
                              octo(3.6, 4.6, -5.4, 4.0, 1.7), octo(6.6, 4.2, -5.0, 3.4, 1.6), octo(7.3, 5.4, -5.2, 5.2, 2.0),
                              octo(8.4, 5.4, -5.2, 5.5, 2.0), octo(10.6, 5.1, -5.0, 4.8, 1.9), octo(11.4, 4.5, -4.6, 3.9, 1.7)])
    recess(bm, color, [seg[6, k] for k in (0, 1, 2, 3, 4)], 0.22, 0.45, YELLOW, RED)
    recess(bm, color, [seg[0, k] for k in (1, 2, 3)], 0.5, 0.25, RED, GREEN)
    recess(bm, color, [seg[3, k] for k in (0, 4, 5, 7)], 0.4, 0.25, RED)
    # armour scales on the base slopes
    for s in (1, -1):
        for i, y in enumerate((3.4, -1.4)):
            z = lambda x, yy: 3.1 - (abs(x) - 6.0) * .6
            scale(bm, color, s * 5.5, s * 8.6, y, y - 5.8, z, RED if (s, i) == (1, 1) else GREEN, 0.0, .9)
    # aft deckhouse on the head
    box(bm, color, -2.8, 2.8, -8.8, -3.6, 2.0, 10.0, RED, .5)
    for s in (1, -1):
        scale(bm, color, s * .2, s * 2.7, -3.8, -9.4, lambda x, y: 9.9, GREEN, 0.0, .7)
    # curved pipes over the sides
    for s in (1, -1):
        for y in (-5.6, -3.0, -0.4):
            tube(bm, color, [(s * 3.9, y, 5.9), (s * 6.2, y, 6.8), (s * 7.6, y, 5.4), (s * 8.1, y, 3.2), (s * 7.8, y, 1.4)],
                 [(.5, .5)] * 5, 6, GREEN)
    # banner masts raked aft, out of the reach of the big guns
    for x, y, h in ((1.6, -8.4, 18.0), (-.2, -8.6, 16.5), (-2.0, -8.4, 15.0)):
        tube(bm, color, [(x, y, 9.4), (x, y - (h - 9.4) * .58, h)], [(.28, .28), (.18, .18)], 4)
    barbettes(bm, color, "citadel", {"large": 1.0, "small": 2.4})


# ── engine (origin on the hull stern, runs aft) ──────────────────────────────
def engine(bm, color):
    seg, _ = loft(bm, color, [hring(0.0, 11.0, 4.0), [(x, -2.0, z) for x, _, z in hring(0, 10.6, 3.8)],
                              [(x, -8.5, z) for x, _, z in hring(0, 9.0, 3.0)]], RED)
    for k in (0, 10):
        recess(bm, color, [seg[1, k]], 0.45, 0.3, RED)
    # scales over the stern block
    for s in (1, -1):
        for i, y in enumerate((0.2, -3.8)):
            z = lambda x, yy: 4.0 + yy * .12 - max(0, abs(x) - 4.6) * .48
            scale(bm, color, s * 7.3, s * 10.5, y, y - 4.8, z, RED if (s, i) == (-1, 1) else GREEN, 0.0, .9, sink=.6)
    # upper long drives with a blade each
    for s in (1, -1):
        ring(bm, color, s * 4.9, 4.3, -0.5, -20.5, 2.05)                # staggered V: inner rings
        box(bm, color, s * 4.9 - 1.5, s * 4.9 + 1.5, -9.0, -0.3, 3.4, 6.9, RED, .7)
        plate(bm, color, [(s * 3.7, -1.0), (s * 6.1, -1.0), (s * 6.1, -8.4), (s * 3.7, -8.4)], lambda x, y: 6.85,
              [.3, .3, .55, .55], GREEN)
        rings = []
        for x, k in ((-.35, 0), (0, 1), (.35, 0)):
            pts = [(-7.0, 6.0), (-15.0, 6.2), (-20.5, 10.4), (-17.5, 10.4)]
            c = (-14.0, 7.6)
            rings.append([(s * 4.9 + x, y if k else c[0] + (y - c[0]) * .94, z if k else c[1] + (z - c[1]) * .88) for y, z in pts])
        loft(bm, color, rings, GREEN)
        pair(bm, color, s * 9.0, -0.9, -4.0, -16.0, 3.0, 1.7, 1.15)     # outer trapezoid pairs, shortest
        # feed pipes
        tube(bm, color, [(s * 8.2, -1.5, 1.4), (s * 7.9, -4.0, 3.4), (s * 6.0, -6.5, 4.0)], [(.55, .55)] * 3, 6, GREEN)
    slits(bm, color, 0.0, -0.9, -7.0, -24.0, 3.6, 2.9, 2)             # the point of the V
    for m in mounts_of("engine"):
        barbette(bm, color, m[3], m[4], m[5], m[2], 3.2)
        box(bm, color, -3.2, 3.2, m[4] - .6, m[4] + .6, 3.8, 4.8)      # yoke to the two drives


# ── bow horn (right side; origin on the hull side near the bow) ──────────────
def horn(bm, color):
    ox, oy, oz = SEAT["horn_r"]
    def rel(p):
        return (p[0] - ox, p[1] - oy, p[2] - oz)
    big = [(6.0, 18.5, -1.3), (9.6, 22.0, -1.4), (11.8, 26.5, -1.5), (12.4, 31.0, -1.4), (11.6, 35.0, -1.1),
           (10.0, 38.3, -.7), (7.8, 40.8, -.2), (6.0, 42.2, .2)]
    rad = [(2.1, 2.0), (2.5, 2.2), (2.3, 1.9), (2.0, 1.6), (1.6, 1.25), (1.15, .9), (.65, .5), (.08, .08)]
    tube(bm, color, [rel(p) for p in big], rad, 6, RED, lambda s, i: GREEN if s == 1 else None)
    # a ridge along the top of the horn
    top = [rel((p[0], p[1], p[2] + r[1] * .85)) for p, r in zip(big[1:-1], rad[1:-1])]
    tube(bm, color, top, [(.7, .5), (.7, .5), (.6, .45), (.5, .4), (.35, .3), (.12, .12)], 4, GREEN)
    # inner tusk under the jaw
    tusk = [(2.6, 28.0, -2.4), (4.5, 31.5, -2.5), (4.7, 34.5, -2.3), (3.4, 37.6, -1.8)]
    tube(bm, color, [rel(p) for p in tusk], [(1.3, 1.1), (1.1, .9), (.7, .55), (.08, .08)], 6)
    # root strut from the hull to the tusk
    tube(bm, color, [rel((6.8, 23.5, -1.8)), rel((3.4, 29.0, -2.4))], [(.7, .6), (.6, .5)], 4)


# ── flank pod (right side; origin on the hull side, aft) ─────────────────────
def pod(bm, color):
    def ring(y, x0, x1, z0, z1, c=1.1):
        return [(x0, y, z0 + c), (x0, y, z1 - c), (x0 + c, y, z1), (x1 - c, y, z1), (x1, y, z1 - c), (x1, y, z0 + c),
                (x1 - c, y, z0), (x0 + c, y, z0)]
    seg, caps = loft(bm, color, [ring(6.2, -2.4, 8.6, -3.0, 2.4), ring(4.6, -2.4, 9.8, -3.6, 3.2), ring(-6.0, -2.4, 9.8, -3.6, 3.2),
                                 ring(-9.0, -2.4, 8.6, -3.0, 2.6)])
    recess(bm, color, [seg[1, 4]], 0.7, 0.4, GREEN, RED)
    recess(bm, color, [caps[0]], 0.6, 0.6, RED, RED)
    # two round ports in the front face, two drives aft
    drum(bm, color, 1.3, -0.3, 4.0, 6.6, 1.35, False, 10, RED, False)
    casemate(bm, color, 7.6, 3.4, 8.2, -0.4, 1.3)
    port(bm, color, 1.4, -0.2, -7.0, -15.0, 2.3, 2.3, 1.4)          # flat wide slots
    port(bm, color, 6.3, -0.6, -7.0, -13.0, 2.1, 2.1, 1.25)
    # roof scales: two columns, three rows, the inner over the outer
    for j, (xa, xb) in enumerate(((0.0, 5.3), (5.0, 10.4))):
        for i in range(3):
            y = 6.6 - i * 4.6 - j * 1.2
            z = (lambda x, yy: 3.6 - (x - 5.0) * .24) if j else (lambda x, yy: 3.2)
            scale(bm, color, xa, xb, y, y - 6.0, z, RED if (j, i) == (1, 1) else GREEN, (1 - j) * .45, .95,
                  1.0 if (j, i) == (1, 0) else 0.0)
    barbettes(bm, color, "pod", {"large": 2.6})


# ── Blender objects ──────────────────────────────────────────────────────────
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
MATERIAL = bpy.data.materials.new("steppe_vertex_colour")
MATERIAL.use_nodes = True
attr = MATERIAL.node_tree.nodes.new("ShaderNodeVertexColor")
attr.layer_name = "Color"
MATERIAL.node_tree.links.new(attr.outputs["Color"], MATERIAL.node_tree.nodes["Principled BSDF"].inputs["Base Color"])


def new_bm():
    bm = bmesh.new()
    return bm, bm.loops.layers.color.new("Color")


def mesh_of(name, bm, mirror=False):
    open_edges = [e for e in bm.edges if len(e.link_faces) != 2]
    assert not open_edges, f"{name}: {len(open_edges)} open edges"
    if mirror:
        for v in bm.verts:
            v.co.x = -v.co.x
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    bm.normal_update()
    bent = [f for f in bm.faces if len(f.verts) > 3 and
            max(abs((v.co - f.calc_center_median()).dot(f.normal)) for v in f.verts) > 0.04]
    if bent:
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
    """Steppe gun house: ring, faceted armour body, flat mantlet with a collar per gun, lamellar skirt and roof,
    two horns curving forward beside the guns. Front is +Y; the guns are the weapon models on the empties."""
    R, gz, xs, f, H, k = GUNS[size]
    br = .4 * k                                   # half width of the weapon's breech
    wf = max(xs) + br + .15                       # half width of the mantlet
    W = max(R * .9, wf + .2)
    bm, color = new_bm()
    def ring(r, z):
        return [(R * r * math.cos(a), R * r * math.sin(a), z) for a in (i * math.tau / 10 for i in range(10))]
    loft(bm, color, [ring(1.0, 0), ring(1.0, .28), ring(.9, .45)], RED)
    def body(z, hx, yb, yf, c):
        return [(hx, yb + c, z), (hx, yf - c, z), (hx - c, yf, z), (-hx + c, yf, z), (-hx, yf - c, z),
                (-hx, yb + c, z), (-hx + c, yb, z), (hx - c, yb, z)]
    loft(bm, color, [body(.3, W, -R * .95, f - .5, R * .35), body(H * .6, W * .96, -R * .92, f - .7, R * .35),
                     body(H, W * .66, -R * .66, f - 1.4, R * .25)], RED)
    # mantlet: the thick front slab the guns come out of
    z0, z1 = max(.3, gz - br - .15), gz + br + .15
    def slab(y, i):
        return [(-wf + i, y, z0 + i), (wf - i, y, z0 + i), (wf - i, y, z1 - i), (-wf + i, y, z1 - i)]
    loft(bm, color, [slab(f - 1.2, 0), slab(f - .15, 0), slab(f, .15)], RED)
    for x in xs:                                  # collar round each barrel
        loft(bm, color, [[(x + r * math.cos(a), y, gz + r * math.sin(a)) for a in (i * math.tau / 8 for i in range(8))]
                         for y, r in ((f - .1, br * .95), (f + .14 * k, br * .95), (f + .2 * k, br * .72))], GREEN)
    # lamellae hanging on the sides and the back: pointed, lower edge sprung out
    def lame(p, along, out, w):
        P, A, O, Z = Vector(p), Vector(along), Vector(out), Vector((0, 0, 1))
        def poly(o0, o1):
            pts = [(-w, H * .8, o0), (w, H * .8, o0), (w, .55, o1), (0, .12, o1 + .04), (-w, .55, o1)]
            return [P + A * u + O * o + Z * z for u, z, o in pts]
        loft(bm, color, [poly(-.15, -.15), poly(.12, .32)], GREEN, lambda r, i: RED if i in (2, 3) else None)
    n = 1 if size == "small" else 2
    step = (R * 1.05 + f - .9) / 3 / n
    for s in (1, -1):
        for i in range(n + (size == "large")):
            y = -R * .55 + i * (R * .5 if size != "small" else 0)
            lame((s * W * .97, y, 0), (0, 1, 0), (s, 0, 0), R * .23)
    for i in range(1 if size == "small" else 3):
        lame((0 if size == "small" else (i - 1) * R * .43, -R * .95, 0), (1, 0, 0), (0, -1, 0), R * .2)
    # roof lamellae, two columns, lifted rear edges
    for s in (1, -1):
        for i in range(n):
            y = f - 1.5 - i * R * .72
            scale(bm, color, s * .05, s * W * .66, y, y - R * .95, lambda x, yy: H, GREEN, (1 - i) * .12 * k, .18 * k, sink=.3)
    # horns beside the guns
    r0 = .27 * k
    for s in (1, -1):
        pts = [(wf - .15, f - 1.3, gz), (wf + .42 * k, f - .4, gz + .1 * k), (wf + .55 * k, f + .6 * k, gz + .45 * k),
               (wf + .2 * k, f + 1.25 * k, gz + 1.15 * k)]
        tube(bm, color, [(s * x, y, z) for x, y, z in pts], [(r0, r0), (r0 * .85, r0 * .85), (r0 * .55, r0 * .55), (.04, .04)],
             5, RED, lambda r, i: GREEN if i == 1 else None)
    if size == "large":                           # khan's crest
        loft(bm, color, [[(x, y, z) for y, z in ((-.2, H - .2), (-R * .85, H - .2), (-R * 1.15, H + 1.3), (-R * .7, H + .7))]
                         for x in (-.14, .14)], GREEN)
    return mesh_of("turret_" + size, bm)


TURRETS = {s: turret_mesh(s) for s in GUNS}


def gun_ids(mid, size):
    return [mid + ("" if i == 0 else "_b") for i in range(len(GUNS[size][2]))]


BUILD = {"hull": hull, "citadel": citadel, "engine": engine, "horn": horn, "pod": pod}
PAIRS = ("horn", "pod")
for part, make in BUILD.items():
    for side in ("R", "L") if part in PAIRS else ("",):
        name = f"{part}_{side}_A01" if side else f"{part}_A01"
        bm, color = new_bm()
        make(bm, color)
        ob = link(name, mesh_of(name, bm, side == "L"))
        if part == "hull":
            for mark in ("citadel", "engine", "horn_r", "pod_r"):
                link(f"Mount_{mark}__{name}", None, ob, SEAT[mark])
            for mark in ("horn_l", "pod_l"):
                x, y, z = SEAT[mark[:-1] + "r"]
                link(f"Mount_{mark}__{name}", None, ob, (-x, y, z))
        else:
            link(f"Mount_hull__{name}", None, ob)
        sgn = -1 if side == "L" else 1
        for mid, kind, size, x, y, z, yaw in mounts_of(part):
            mid = mid.format(s=side.lower())
            x, yaw = x * sgn, yaw * sgn if abs(yaw) != 180 else yaw
            if kind == "turret":
                t = link(f"turret_{mid}__{name}", TURRETS[size], ob, (x, y, z - 0.03), math.radians(yaw))
                R, gz, xs, f, H, k = GUNS[size]
                for gid, gx in zip(gun_ids(mid, size), xs):   # the breech ends just inside the mantlet face
                    link(f"HardpointEmpty_{gid}_{omf(size)}__{name}", None, t, (gx, f - .4 * k - .04, gz))
            else:
                link(f"HardpointEmpty_{mid}_{omf(size)}__{name}", None, ob, (x, y, z))
os.makedirs(DIR, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=DIR + "kit.blend")


# ── ship.tres ────────────────────────────────────────────────────────────────
def slot(name, categories):
    return {"id": name, "categories": categories.split()}


# part: (hp, mass, power, price, stats, module slots); pair parts: one side, the price is for the pair
PARTS = {
    "hull": (900, 4200, 14, 62000, {"cargo_volume": 120, "power_capacity": 40},
             [slot("hull_shield", "shield"), slot("hull_shield_2", "shield"), slot("hull_cargo", "cargo"),
              slot("hull_utility", "utility")]),
    "citadel": (320, 1100, 8, 24000, {"power_capacity": 30, "power_regen": 6},
                [slot("citadel_sensor", "sensor jammer_medium jammer_large"), slot("citadel_utility", "utility")]),
    "engine": (380, 1600, 24, 34000, {"thruster_force": 220000, "max_torque": 9000},
               [slot("engine_boost", "boost"), slot("engine_utility", "utility")]),
    "horn": (110, 250, 0, 7000, {}, []),
    "pod": (220, 700, 8, 18000, {"thruster_force": 60000, "max_torque": 4000},
            [slot("pod_utility", "utility")]),
}
stats, weapons, total_power = {}, {}, 0
for part, (hp, mass, power, price, extra, slots) in PARTS.items():
    for side in ("L_", "R_") if part in PAIRS else ("",):
        e = {"kind": "raider", "tier": 1, "hp": hp, "mass": mass, "power_draw": power,
             "price": price // 2 if side else price, **extra}
        if slots and side != "R_":
            e["module_slots"] = slots
        ms = mounts_of(part)
        if ms:
            e["hardpoints"] = {g: m[2] for m in ms for g in
                               (gun_ids(m[0].format(s=side[:1].lower()), m[2]) if m[1] == "turret"
                                else [m[0].format(s=side[:1].lower())])}
            weapons.update({g: WEAPON[z] for g, z in e["hardpoints"].items()})
        total_power += power                      # the autocannons draw no power
        stats[f"{part}_{side}A01"] = e
assert total_power + DEFAULT_EXTRAS <= CORE_FIT_POWER, total_power
TYPE = {"full": "full_turret", "partial": "partial_turret", "fixed": "fixed"}
types = {w: next(TYPE[t] for t in w.split("_") if t in TYPE) for w in weapons}
kit_slots = [{"parts": {p: p + "_%s"}, "ids": ["A01"]} for p in ("hull", "citadel", "engine")]
kit_slots += [{"parts": {p + "_l": p + "_L_%s", p + "_r": p + "_R_%s"}, "ids": ["A01"]} for p in PAIRS]
joins = [[c, "hull", "Mount_" + c, "Mount_hull"] for c in ("citadel", "engine", "horn_l", "horn_r", "pod_l", "pod_r")]
data = {
    "base_stats": {"cargo_volume": 250, "hp": 600, "mass": 2500, "max_speed": 210, "linear_drag": 0.6, "angular_drag": 3,
                   "steering_brake": 0.5, "alignment_drag_base": 0.3, "thruster_force": 300000,
                   "torque_thrust_ratio": 0.28, "gyration_radius": 2.2, "max_torque": 34000, "power_capacity": 420,
                   "power_regen": 70},
    "part_stats": omf_parts(stats),
}
tail = {
    "hardpoint_types": types,
    "turret_arcs": {w: (360 if t == "full_turret" else 120) for w, t in types.items() if t.endswith("turret")},
    "default_loadout": {"weapons": weapons, "fire_groups": {w: [1] for w in weapons},
                        "core": "core_civic_large", "modules": {"hull_shield": "shield_standard"}},
    "kit": {"parts_file": "kit.blend", "slots": kit_slots, "joins": joins, "centre": True},
    "variants": {"steppe_kagan_a": {"display_name": "Kagan", "rarity": "rare", "kit_id": "kit:A01-A01-A01-A01-A01"}},
    "assets": {},
    "effects": {"explosion": {"id": "explosion", "scale": 3.0}, "shield_hit": "shield_ripple"},
}
base_price = sum(e["price"] for e in stats.values())
dump = lambda d: "".join(f"{k} = {json.dumps(v)}\n" for k, v in d.items())
open(DIR + "ship.tres", "w").write(f'''[gd_resource type="Resource" load_steps=2 format=3]

[ext_resource type="Script" path="res://core/resources/ShipDefinition.gd" id="1"]

[resource]
script = ExtResource("1")
ship_class = "steppe_kagan"
display_name = "Kagan"
class_type = "capital"
size_class = &"frigate"
roles = Array[StringName]([&"striker"])
base_value = {base_price}
description = "Steppe Horde fleet capital dreadnought built from the kit (hull, citadel, engine, bow horns, flank pods). Numbers from assets/blender/shipgen/pirate_steppe_kagan.py."
{dump(data)}core_size = "large"
{dump(tail)}''')
obs = [o for o in bpy.data.objects if o.type == "MESH"]
tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in obs)
pts = [o.matrix_world @ v.co for o in obs for v in o.data.vertices]
print("BUILT tris", tris, "power", total_power, "price", base_price)

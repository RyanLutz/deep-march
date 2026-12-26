"""Draugr Raiders Jormungandr (pirate capital). Builds content/ships/draugr_jormungandr/kit.blend from nothing and
writes ship.tres. Safe to run again.
    Blender -b --python pirate_draugr_jormungandr.py
Plan: docs/spec/system-shipgen/system-shipgen.md, "Pirate capital ships". Reference: the largest ship of
docs/ideas/faction-pirate-draugr-classes.jpg.
Slots (kit order): hull (serpent spine in its rib cage, stern body and drive pods), prow (Mjolnir hammer),
citadel (stern tower), engine.
Frame: +Y forward, +Z up, metres. RED = cold steel, GREEN = frost blue, YELLOW = lit, BLUE = engine throat.
Mesh audit exceptions (closed shells set into the body): ribs, spine and keel beams, knot strands, bosses, round
shields, drive pods, turret sponsons, nozzles, radiator blades, pipe hoops.
"""
import json, math, os
import bpy, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

DIR = os.path.abspath(os.path.dirname(__file__) + "/../../../content/ships/draugr_jormungandr") + "/"
RED, GREEN, YELLOW, BLUE = (1, 0, 0, 1), (0, 1, 0, 1), (1, 1, 0, 1), (0, 0, 1, 1)
PROW_Y, AFT_Y, DECK, CIT_Y = 22.0, -28.0, 6.0, -17.0      # seats on the hull
SIZE_W = {"small": 2.0, "medium": 3.6, "large": 6.0}       # turret width: a dreadnought, above the civic ones
# gun houses, in units of half the width: x of each barrel, height of the barrel axis, collar radius, mantlet half width
GUNS = {"small": ((0.0,), 0.65, 0.55, 0.68), "medium": ((0.0,), 0.62, 0.5, 0.65), "large": ((-0.42, 0.42), 0.6, 0.4, 0.88)}
FACE = 1.08                                               # mantlet face; the gun empty sits just outside it, in the collar
POD_X = 12.4                                              # pod turrets, on a barbette clear of the citadel
BORE_Y = 17.6                                             # gun empty in a prow casemate


# ── mesh helpers ─────────────────────────────────────────────────────────────
def paint(color, faces, col):
    for f in faces:
        for loop in f.loops:
            loop[color] = col


def loft(bm, color, rings, col=RED, painter=None, closed=False, cap0=None, cap1=None):
    """A closed tube through rings of equal size. closed = the last ring joins the first (no caps)."""
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    n, seg, faces = len(vs[0]), {}, []
    for s in range(len(vs) - (0 if closed else 1)):
        a, b = vs[s], vs[(s + 1) % len(vs)]
        for i in range(n):
            f = seg[s, i] = bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
            paint(color, [f], (painter and painter(s, i)) or col)
            faces.append(f)
    caps = []
    if not closed:
        caps = [bm.faces.new(vs[0][::-1]), bm.faces.new(vs[-1])]
        paint(color, [caps[0]], cap0 or col)
        paint(color, [caps[1]], cap1 or col)
    bmesh.ops.recalc_face_normals(bm, faces=faces + caps)
    return seg, caps


def recess(bm, color, faces, frame, depth, pane=RED, rim=RED):
    """Each face: a raised frame, then a steep step down to a panel."""
    faces = [f for f in faces if f.is_valid]
    bm.normal_update()
    for thickness, deep in ((frame, 0.0), (0.06, -depth)):
        res = bmesh.ops.inset_individual(bm, faces=faces, thickness=thickness, depth=deep, use_even_offset=True)
        paint(color, res["faces"], rim)
    paint(color, faces, pane)


def plate(bm, color, faces, out=0.3, inset=0.25, col=RED):
    """An armour plate stepped out of each face."""
    faces = [f for f in faces if f.is_valid]
    bm.normal_update()
    bmesh.ops.inset_individual(bm, faces=faces, thickness=inset, use_even_offset=True)
    res = bmesh.ops.inset_individual(bm, faces=faces, thickness=0.08, depth=out, use_even_offset=True)
    paint(color, res["faces"] + faces, col)


def disc(bm, color, centre, normal, r, steps, col=GREEN, mid=RED, n=8):
    """A round boss or shield. steps = (radius factor, height); it starts 0.3 m inside the surface."""
    nz = Vector(normal).normalized()
    u = nz.orthogonal().normalized()
    w = nz.cross(u)
    rings = [[Vector(centre) + nz * h + (u * math.cos(a) + w * math.sin(a)) * r * k
              for a in (i * 2 * math.pi / n for i in range(n))] for k, h in [(1.0, -0.3)] + list(steps)]
    loft(bm, color, rings, col, painter=lambda s, i: mid if s >= len(rings) - 3 else None, cap1=col)


SHIELD = [(1.0, 0.35), (0.7, 0.55), (0.1, 1.2)]
BOSS = [(1.0, 0.45), (0.82, 0.75), (0.62, 0.75), (0.52, 0.35), (0.3, 0.6)]


def strand(bm, color, pts, heights, place, width, col=GREEN):
    """A closed raised band along a 2D path. place(u, v, w) -> 3D; w = height over the panel."""
    n, rings = len(pts), []
    for i in range(n):
        a, b = Vector(pts[i - 1]), Vector(pts[(i + 1) % n])
        t = (b - a).normalized()
        side = Vector((-t.y, t.x)) * width / 2
        p, h = Vector(pts[i]), heights[i]
        rings.append([Vector(place(*(p + side), -0.2)), Vector(place(*(p + side * 0.8), h)),
                      Vector(place(*(p - side * 0.8), h)), Vector(place(*(p - side), -0.2))])
    loft(bm, color, rings, col, closed=True)


def knot(bm, color, place, ru, rv, width=0.85, high=0.55, weave=0.3):
    """Norse knot: a four-loop strand laced with a ring. Over and under alternate along each strand."""
    n = 32
    ts = [(i + 0.5) * 2 * math.pi / n for i in range(n)]
    loops = [(math.cos(t) + 0.72 * math.cos(3 * t), math.sin(t) - 0.72 * math.sin(3 * t)) for t in ts]
    c, s = math.cos(math.pi / 4), math.sin(math.pi / 4)
    loops = [((x * c - y * s) / 1.45 * ru, (x * s + y * c) / 1.45 * rv) for x, y in loops]
    ring = [(0.62 * math.cos(t) * ru, 0.62 * math.sin(t) * rv) for t in ts[::2]]
    curves = [loops, ring]
    hits = [[], []]                                      # (position along the curve, curve pair key)
    segs = [(c, i, Vector(p[i]), Vector(p[(i + 1) % len(p)])) for c, p in enumerate(curves) for i in range(len(p))]
    for a in range(len(segs)):
        for b in range(a + 1, len(segs)):
            ca, i, p, p2 = segs[a]
            cb, j, q, q2 = segs[b]
            r, d = p2 - p, q2 - q
            den = r.x * d.y - r.y * d.x
            if abs(den) < 1e-9:
                continue
            t = ((q - p).x * d.y - (q - p).y * d.x) / den
            u = ((q - p).x * r.y - (q - p).y * r.x) / den
            if 0 <= t < 1 and 0 <= u < 1:
                hits[ca].append((i + t, (a, b)))
                hits[cb].append((j + u, (a, b)))
    level = {}
    for ci, curve in enumerate(curves):
        order, sign = sorted(hits[ci]), 1
        for at, key in order:
            if key in level:
                sign = -level[key]
            else:
                level[key] = sign
                sign = -sign
    done = set()
    for ci, curve in enumerate(curves):
        heights = [high] * len(curve)
        for at, key in hits[ci]:
            sg = -level[key] if key in done else level[key]
            done.add(key)
            for i in (int(at), (int(at) + 1) % len(curve)):
                heights[i] = high + weave * sg
        strand(bm, color, curve, heights, place, width)


def beam(bm, color, stations, col=RED, top=None):
    """Beam along Y: (y, half width, z0, z1), chamfered top edges."""
    rings = [[(w, y, z0), (w, y, z1 - 0.5), (w - 0.5, y, z1), (-w + 0.5, y, z1), (-w, y, z1 - 0.5), (-w, y, z0)]
             for y, w, z0, z1 in stations]
    return loft(bm, color, rings, col, painter=lambda s, i: top if i == 2 else None)


def nozzle(bm, color, x, z, y0, y1, r, n=10):
    """Open engine bell from y0 aft to y1: ribbed collar, lip, inner wall and a blue bottom (the engine point)."""
    st = [(y0, .72), (y0 - (y0 - y1) * .45, .78), (y0 - (y0 - y1) * .5, 1.0), (y1 + .7, 1.0), (y1, 1.06),
          (y1, .8), (y1 + 1.6, .55)]
    rings = [[(x + r * k * math.cos(a), y, z + r * k * math.sin(a))
              for a in (math.pi / n + i * 2 * math.pi / n for i in range(n))] for y, k in st]
    loft(bm, color, rings, painter=lambda s, i: GREEN if s == 2 and i % 2 == 0 else None, cap1=BLUE)


def octy(y, a, w, hi, lo, sz, x0=0.0):
    """Octagon across Y: top half width a, side half width w, top z, bottom z, side half height."""
    return [(x0 + x, y, z) for x, z in ((a, hi), (w, sz), (w, -sz), (a, lo), (-a, lo), (-w, -sz), (-w, sz), (-a, hi))]


# ── hull: serpent spine, rib cage, stern body, drive pods, turret sponsons ──
def rib(bm, color, y, s, k, col):
    """One rib: a square bar bent from the spine beam round to the keel beam, on side s, scale k."""
    path = [(1.6, 7.0), (5.6, 7.4), (9.4, 4.4), (10.3, 0.0), (9.0, -4.4), (5.4, -6.6), (1.2, -6.2)]
    pts = [Vector((x * k, z * k if abs(x) > 2 else z)) for x, z in path]
    rings = []
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        nrm = Vector((-t.y, t.x))                        # outward
        thick = 1.0 if 0 < i < len(pts) - 1 else 0.8
        o, inn = p + nrm * 0.75 * thick, p - nrm * 0.75 * thick
        sweep = -1.6 * max(0.0, p.y) / 8                 # the crown of the rib leans aft, like a serpent
        rings.append([(s * q.x, y + sweep + dy, q.y) for q, dy in
                      ((inn, -0.8), (o, -0.8), (o, 0.8), (inn, 0.8))])
    loft(bm, color, rings, col)


def hull(bm, color):
    st = [(AFT_Y, 4.5, 7.0, 4.6, -4.6, 2.4), (-25, 6.0, 9.5, DECK, -6, 3.0), (-18, 6.0, 9.5, DECK, -6, 3.0),
          (-10, 6.0, 9.5, DECK, -6, 3.0), (-6.5, 4.6, 7.4, 5.0, -5, 2.6), (-5.5, 1.9, 4.4, 4.2, -4.2, 1.9)]
    for i in range(6):                                  # the spine core: ringed like a serpent's belly
        y = -2.0 + i * 4.0
        st += [(y - 0.5, 1.9, 4.4, 4.2, -4.2, 1.9), (y - 0.45, 1.5, 3.5, 3.4, -3.4, 1.5),
               (y + 0.45, 1.5, 3.5, 3.4, -3.4, 1.5), (y + 0.5, 1.9, 4.4, 4.2, -4.2, 1.9)]
    st.append((PROW_Y + 0.3, 1.9, 4.4, 4.2, -4.2, 1.9))
    seg, _ = loft(bm, color, [octy(*s) for s in st])
    bm.normal_update()
    wide = [f for (r, i), f in seg.items() if i in (0, 6) and r > 5 and f.calc_area() > 8]
    recess(bm, color, wide, 0.55, 0.3, YELLOW)           # lit slits on the belly between the ribs
    plate(bm, color, [seg[r, 0] for r in (1, 2)], 0.35, 0.3)
    plate(bm, color, [seg[1, 6]], 0.35, 0.3, GREEN)      # one patched frost plate, port side lacks it
    plate(bm, color, [seg[2, 6]], 0.6, 0.45)
    plate(bm, color, [seg[r, i] for r in (1, 2) for i in (1, 5)], 0.3, 0.3)

    beam(bm, color, [(-11, 3.0, 5.2, 7.2), (-7, 2.7, 3.5, 8.4), (PROW_Y + 0.3, 2.7, 6.2, 8.4)])
    beam(bm, color, [(-7, 2.0, -7.4, -3.0), (-5.5, 1.6, -7.4, -5.8), (PROW_Y + 0.3, 1.6, -7.4, -5.8)])
    for y in (-2, 10, 20):                               # pillars hold the spine beam on the core
        beam(bm, color, [(y - 0.8, 1.4, 3.0, 6.6), (y + 0.8, 1.4, 3.0, 6.6)])
    braid = [(1.75 * math.sin(t * math.pi / 3.6), t) for t in [-5 + i * 1.3 for i in range(22)]]
    for s in (1, -1):                                    # knotwork braid on the spine: two crossing strands
        pts = [(s * u, v) for u, v in braid] + [(s * u - s * 0.02, v + 0.05) for u, v in braid[::-1]]
        high = [0.45 + 0.18 * s * math.cos(v * math.pi / 3.6) for u, v in pts]
        rings = []
        for (u, v), h in zip(pts[:22], high):
            rings.append([(u - 0.42, v, 8.2), (u - 0.32, v, 8.4 + h), (u + 0.32, v, 8.4 + h), (u + 0.42, v, 8.2)])
        loft(bm, color, rings, GREEN)
    for s in (1, -1):
        for x in (2.45,):
            beam_rings = [[(s * x - 0.3, y, 8.2), (s * x - 0.3, y, 8.85), (s * x + 0.3, y, 8.85), (s * x + 0.3, y, 8.2)]
                          for y in (-6.5, PROW_Y)]
            loft(bm, color, beam_rings)

    for i, (y, k) in enumerate(zip((-3.6, 0.0, 4.0, 8.0, 12.0, 16.0, 19.8), (1.22, 1.32, 1.24, 1.12, 1.0, 0.9, 0.8))):
        for s in (1, -1):
            frost = GREEN if i % 2 == 0 else RED
            rib(bm, color, y + 0.4, s, k, frost)
            p, nrm = Vector((9.4 * k, 4.4 * k)), Vector((0.66, 0.75))      # the shield row on the shoulders
            sweep = -1.6 * p.y / 8
            at = p + nrm * 0.6
            disc(bm, color, (s * at.x, y + 0.4 + sweep, at.y), (s * nrm.x, 0, nrm.y), 1.55 + 0.55 * k, SHIELD,
                 col=GREEN, mid=RED)

    for x, y, lx, ly, h, col in ((-7.6, -25.6, 3.0, 3.6, 0.45, GREEN), (8.0, -23.6, 2.6, 5.0, 0.35, RED),
                                   (7.6, -10.6, 3.2, 2.4, 0.55, GREEN)):
        loft(bm, color, [[(x + sx * lx / 2 * k, y + sy * ly / 2 * k, z) for sx, sy in ((1, 1), (-1, 1), (-1, -1), (1, -1))]
                         for z, k in ((4.4, 1.0), (DECK + h - 0.2, 1.0), (DECK + h, 0.85))], col)

    for s in (1, -1):
        # drive pod: a boxy armoured housing on the stern body, a wide upper chamfer for the shields
        def pod_ring(y, k):
            prof = [(8.0, 5.8), (13.2, 5.8), (16.6, 2.6), (16.6, -2.6), (14.2, -4.6), (8.0, -4.6)]
            return [(s * (8.0 + (x - 8.0) * k), y, z * (0.35 + 0.65 * k)) for x, z in prof]
        seg, caps = loft(bm, color, [pod_ring(*a) for a in
                                     ((-27.5, .86), (-26, 1), (-21.5, 1), (-21, .93), (-20.5, 1), (-12.5, 1), (-10, .7))])
        plate(bm, color, [seg[1, 0], seg[4, 0]], 0.35, 0.35, GREEN if s > 0 else RED)
        plate(bm, color, [seg[r, 2] for r in (1, 4)], 0.3, 0.4)
        recess(bm, color, [caps[1]], 0.7, 0.3)
        nrm = (s * 0.686, 0, 0.728)
        for i, y in enumerate((-24.0, -18.6, -13.8)):
            disc(bm, color, (s * 14.9, y, 4.2), nrm, 2.6, SHIELD, col=GREEN, mid=RED)
        nozzle(bm, color, s * 12.2, 0.2, -26.5, -33.0, 2.3)
        disc(bm, color, (s * POD_X, -23.0 if s < 0 else -15.0, DECK - 0.2), (0, 0, 1), 3.2, [(1.0, 0.75), (.93, 0.85)], col=RED, mid=RED)
        # pipes from the pod to the stern body front
        for x, z in ((9.6, 2.2), (11.4, 0.6)):
            path = [Vector((s * x, -11.5, z)), Vector((s * x, -7.6, z + 0.3)), Vector((s * (x - 1.4), -6.2, z + 0.5)),
                    Vector((s * (x - 4.6), -6.6, z + 0.5))]
            rings = []
            for i, p in enumerate(path):
                t = (path[min(i + 1, 3)] - path[max(i - 1, 0)]).normalized()
                u = t.orthogonal().normalized() if i == -1 else Vector((0, 0, 1))
                w = t.cross(u).normalized()
                rings.append([p + (u * math.cos(a) + w * math.sin(a)) * 0.62
                              for a in (j * math.pi / 3 for j in range(6))])
            loft(bm, color, rings)
        # turret sponson beside the cage: its root reaches into the core
        sp = [(3.0, 2.6, -1.4, 1.4), (11.2, 2.6, -1.8, 2.2), (13.4, 3.2, -2.4, 3.0), (18.0, 3.0, -2.2, 3.0),
              (19.0, 2.2, -1.4, 2.4)]
        rings = [[(s * x, 0.4 + 2 + dy, z) for dy, z in ((-h, z0), (-h, z1 - .5), (-h + .5, z1), (h - .5, z1),
                                                          (h, z1 - .5), (h, z0))] for x, h, z0, z1 in sp]
        seg, caps = loft(bm, color, rings)
        recess(bm, color, [caps[1]], 0.45, 0.25, GREEN)


# ── prow: the hammer (origin at its back face) ───────────────────────────────
def casemate(bm, color, x, z):
    """A round gun port stepped out of the hammer face, with a deep bore and a frost brow (dragon hood)."""
    st = [(15.4, 2.6), (16.7, 2.6), (16.9, 2.15), (18.1, 1.9), (18.2, 2.1), (18.7, 2.1), (18.7, 1.45), (17.0, 1.3)]
    rings = [[(x + r * math.cos(a), y, z + r * math.sin(a)) for a in (math.pi / 8 + i * math.pi / 4 for i in range(8))]
             for y, r in st]
    loft(bm, color, rings, painter=lambda s, i: GREEN if s in (0, 4, 5) else None)
    loft(bm, color, [[(x + dx, y, z + h) for dx, h in ((-w, lo), (w, lo), (w * .6, hi), (-w * .6, hi))]
                     for y, w, lo, hi in ((15.6, 1.7, 2.0, 3.5), (18.2, 1.1, 1.8, 2.8), (19.6, 0.2, 1.9, 2.2))], GREEN)


def prow(bm, color):
    L, H0, H1 = 16.0, -7.6, 9.0

    def ring(x, k):
        ym, zm = L / 2, (H0 + H1) / 2
        prof = [(0, H0 + 2), (0, H1 - 2), (2, H1), (L - 2.2, H1), (L, H1 - 2.2), (L, H0 + 2.2), (L - 2.2, H0), (2, H0)]
        return [(x, ym + (y - ym) * k, zm + (z - zm) * k) for y, z in prof]
    half = [(10.8, 1.04), (13.2, 1.04), (13.7, .9), (14.6, .9), (15.1, .74), (16.0, .74), (16.4, .62)]
    xs = [(-x, k) for x, k in half[::-1]] + [(-10.4, .93), (-9.8, .97), (9.8, .97), (10.4, .93)] + half
    seg, caps = loft(bm, color, [ring(*a) for a in xs], painter=lambda s, i: GREEN if s in (2, 4, 6, 10, 12, 14) else None)
    bm.normal_update()
    main_top, main_front = seg[8, 2], seg[8, 4]
    zt = main_top.calc_center_median().z
    yf = main_front.calc_center_median().y
    zf = main_front.calc_center_median().z
    recess(bm, color, [main_top, main_front], 0.9, 0.45, rim=GREEN)
    recess(bm, color, [seg[r, i] for r in (5, 11) for i in (2, 4)], 0.45, 0.3, GREEN)
    recess(bm, color, caps, 1.0, 0.45, rim=GREEN)
    for r_, i, col in ((5, 3, RED), (11, 3, GREEN), (11, 1, RED)):
        plate(bm, color, [seg[r_, i]], 0.3, 0.3, col)
    top = zt - 0.45
    front = yf - 0.45
    for s in (1, -1):
        knot(bm, color, lambda u, v, w, s=s: (s * 6.1 + u, L / 2 + v, top + w), 3.3, 4.8, 0.7, 0.6, 0.3)
        knot(bm, color, lambda u, v, w, s=s: (s * 6.1 + u, front + w, zf + v), 3.3, 4.4, 0.7, 0.6, 0.3)
        xe = next(f for f in caps if f.calc_center_median().x * s > 0).calc_center_median().x
        disc(bm, color, (xe, L / 2, 0.7), (s, 0, 0), 3.0, BOSS)
    disc(bm, color, (0, L / 2, top), (0, 0, 1), 2.7, BOSS, col=GREEN)
    disc(bm, color, (0, front, zf), (0, 1, 0), 2.7, BOSS, col=GREEN)
    for sx in (-12.4, 12.4):
        casemate(bm, color, sx, 0.7)
    # socket collar round the spine, on the back face
    beam(bm, color, [(-0.9, 5.6, -7.6, 8.8), (0.3, 6.2, -8.0, 9.3)], col=RED)


# ── citadel (origin on the stern deck) ───────────────────────────────────────
def octz(z, a, b, cut, cy=0.0):
    return [(x, cy + y, z) for x, y in ((a, -b + cut), (a, b - cut), (a - cut, b), (-a + cut, b),
                                        (-a, b - cut), (-a, -b + cut), (-a + cut, -b), (a - cut, -b))]


def citadel(bm, color):
    st = [(-0.7, 7.6, 9.0, 2.8), (0.8, 7.8, 9.2, 2.8), (3.2, 6.0, 7.2, 2.4), (3.9, 6.0, 7.2, 2.4), (3.9, 4.4, 5.4, 1.8),
          (6.4, 4.0, 5.0, 1.7), (7.0, 4.6, 5.6, 1.9), (8.8, 4.6, 5.6, 1.9), (9.8, 3.6, 4.4, 1.6)]
    seg, caps = loft(bm, color, [octz(*s) for s in st], painter=lambda s, i: GREEN if s in (2,) else None)
    bm.normal_update()
    recess(bm, color, [seg[6, i] for i in (1, 2, 3)], 0.35, 0.3, YELLOW)     # the red-slit bridge band, forward
    recess(bm, color, [seg[1, i] for i in (0, 2, 4, 6)], 0.6, 0.3, GREEN)
    recess(bm, color, [seg[1, i] for i in (1, 3, 5, 7)], 0.6, 0.3, RED)
    plate(bm, color, [seg[4, i] for i in (0, 4)], 0.45, 0.3, GREEN)
    plate(bm, color, [seg[4, 6]], 0.45, 0.3)
    for s in (1, -1):                                  # chunky pipe hoops down both flanks
        for y in (-4.5, -1.0, 2.5):
            path = [(3.8, 5.2), (6.4, 6.0), (8.0, 3.8), (7.7, 0.0)]
            rings = []
            for i, (x, z) in enumerate(path):
                a, b = Vector(path[max(i - 1, 0)]), Vector(path[min(i + 1, 3)])
                t = (b - a).normalized()
                n = Vector((-t.y, t.x)) * 0.5
                rings.append([(s * (x + n.x), y - 0.55, z + n.y), (s * (x + n.x), y + 0.55, z + n.y),
                              (s * (x - n.x), y + 0.55, z - n.y), (s * (x - n.x), y - 0.55, z - n.y)])
            loft(bm, color, rings, GREEN if y == -1.0 else RED)


# ── engine (origin on the hull aft seat) ─────────────────────────────────────
def engine(bm, color):
    st = [(0.3, 4.5, 7.0, 4.6, -4.6, 2.4), (-1.6, 7.5, 10.0, 5.2, -5.2, 2.8), (-5.4, 7.5, 10.0, 5.2, -5.2, 2.8),
          (-6.4, 6.6, 9.0, 4.4, -4.4, 2.4)]
    seg, caps = loft(bm, color, [octy(*s) for s in st])
    plate(bm, color, [seg[1, 0]], 0.3, 0.4)
    plate(bm, color, [seg[1, i] for i in (1, 7)], 0.35, 0.4, GREEN)
    for x in (-9.0, -3.1, 3.1, 9.0):
        nozzle(bm, color, x, -0.2 if abs(x) < 4 else -0.6, -5.8, -14.0 if abs(x) < 4 else -12.0, 2.5)
    for x in (-3.0, 3.0):
        nozzle(bm, color, x, 3.9, -5.4, -11.0, 1.6)
    for s in (1, -1):                                  # tall barbettes: the small turrets fire over the booms
        disc(bm, color, (s * 4.7, -3.0, 5.2), (0, 0, 1), 1.4, [(1.0, 1.55), (1.1, 1.65), (1.1, 1.95), (.85, 2.0)], col=RED, mid=RED)
    # the serpent tail: vertebrae that shrink aft, a pair of swept barbs on each, a fluke at the end
    y, st = -4.6, []
    for i, w in enumerate((2.6, 2.2, 1.85, 1.55, 1.25)):
        ln = 2.9 - i * 0.2
        st += [(y, w * .6, 6.6, 0.6 * w), (y - 0.35, w, 6.6, w), (y - ln + 0.35, w * .85, 6.6, w * .85),
               (y - ln, w * .55, 6.6, w * .55)]
        for s in (1, -1):                              # barb
            root, mid = Vector((s * w * .7, y - 0.7, 6.6)), y - ln * .9
            tip = Vector((s * (w + 2.6 - i * 0.25), y - ln - 1.0, 6.9))
            loft(bm, color, [[(root.x, root.y, 6.2), (root.x, root.y, 7.0), (root.x, mid, 7.0), (root.x, mid, 6.2)],
                             [(tip.x, tip.y + 0.5, 6.75), (tip.x, tip.y + 0.5, 7.05), (tip.x, tip.y, 7.05),
                              (tip.x, tip.y, 6.75)]], GREEN if i % 2 == 0 else RED)
        y -= ln
    loft(bm, color, [[(x, yy, z + dz) for x, dz in ((w * .5, h * .8), (w, h * .35), (w, -h * .35), (w * .5, -h * .8),
                                                  (-w * .5, -h * .8), (-w, -h * .35), (-w, h * .35), (-w * .5, h * .8))]
                     for yy, w, z, h in st],
         painter=lambda sg, i: GREEN if (sg // 4) % 2 else None)
    poly = [(0.5, y + 0.6), (2.3, y - 1.4), (0.0, y - 4.6), (-2.3, y - 1.4), (-0.5, y + 0.6)]
    loft(bm, color, [[(x * k, yy, 6.6 + h) for x, yy in poly] for h, k in ((-0.45, .7), (0, 1.0), (0.45, .7))], GREEN)
    beam(bm, color, [(-6.6, 1.0, 3.8, 6.4), (-3.0, 1.0, 3.8, 6.4)])
    for s in (1, -1):                                  # stacked booms: long bars, frost chisel tips
        for x, z, end, h in ((7.6, 6.2, -17.5, 1.0), (9.4, 3.2, -13.5, 0.9)):
            rings = [[(s * (x - 1.1 * k), yy, z - h * k + dz), (s * (x + 1.1 * k), yy, z - h * k + dz),
                      (s * (x + 1.1 * k), yy, z + h * k + dz), (s * (x - 1.1 * k), yy, z + h * k + dz)]
                     for yy, k, dz in ((-2.0, 1.0, 0), (end + 3.2, 1.0, 0), (end + 2.6, .8, 0), (end + 2.0, 1.0, 0),
                                       (end, .25, 0.8))]
            loft(bm, color, rings, painter=lambda sg, i: GREEN if sg >= 2 else None)
        beam_x = [[(s * x, y0, 3.6), (s * x, y1, 3.6), (s * x, y1, 5.8), (s * x, y0, 5.8)] for x, y0, y1 in
                  ((7.0, -5.0, -3.2), (9.2, -5.0, -3.2))]
        loft(bm, color, beam_x)


# ── Blender objects ──────────────────────────────────────────────────────────
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0

MATERIAL = bpy.data.materials.new("pirate_vertex_colour")
MATERIAL.use_nodes = True
attr = MATERIAL.node_tree.nodes.new("ShaderNodeVertexColor")
attr.layer_name = "Color"
MATERIAL.node_tree.links.new(attr.outputs["Color"], MATERIAL.node_tree.nodes["Principled BSDF"].inputs["Base Color"])


def mesh_of(name, make):
    bm = bmesh.new()
    make(bm, bm.loops.layers.color.new("Color"))
    open_edges = [e for e in bm.edges if len(e.link_faces) != 2]
    assert not open_edges, f"{name}: {len(open_edges)} open edges"
    bm.normal_update()
    bent = [f for f in bm.faces if len(f.verts) > 4 or (len(f.verts) == 4 and
            max(abs((v.co - f.calc_center_median()).dot(f.normal)) for v in f.verts) > 0.04)]
    if bent:
        bmesh.ops.triangulate(bm, faces=bent)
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


def crest(bm, color, pts, h):
    """A dragon-neck bar in the turret's mid plane: (y, z, half width, half height), in units of h."""
    rings = []
    for i, (y, z, w, t) in enumerate(pts):
        a, b = Vector(pts[max(i - 1, 0)][:2]), Vector(pts[min(i + 1, len(pts) - 1)][:2])
        d = (b - a).normalized()
        n = Vector((-d.y, d.x)) * t
        rings.append([(sx * w * h, (y + k * n.x) * h, (z + k * n.y) * h) for sx, k in ((1, -1), (1, 1), (-1, 1), (-1, -1))])
    loft(bm, color, rings, GREEN)


def turret_mesh(size):
    """Shield-boss gun house: a frost barbette ring, a round shield dome, a mantlet with gun collars,
    a dragon prow over the guns and a curled stern post."""
    h = SIZE_W[size] / 2
    guns, zc, cr, mw = GUNS[size]

    def make(bm, color):
        disc(bm, color, (0, 0, 0), (0, 0, 1), h * 1.12, [(1.0, h * .2), (.9, h * .25)], col=GREEN, mid=RED, n=8)
        st = [(.95, .12), (.97, .52), (.9, .66), (.93, .8), (.72, .84), (.42, 1.02), (.23, 1.02), (.08, 1.28)]                    # wall, rim, dished shield, boss
        rings = [[(r * h * math.cos(a), r * h * math.sin(a), z * h) for a in (math.pi / 10 + i * math.pi / 5 for i in range(10))]
                 for r, z in st]
        loft(bm, color, rings, painter=lambda s, i: GREEN if s in (2, 3, 6, 7) else None)
        half = [(.35, mw * .9, .2, 1.0), (.8, mw, .14, 1.04), (FACE, mw, .2, .98)]
        rings = [[(x * h, y * h, z * h) for x, z in ((w, z0 + .1), (w, z1 - .16), (w - .16, z1), (-w + .16, z1),
                                                    (-w, z1 - .16), (-w, z0 + .1), (-w + .1, z0), (w - .1, z0))]
                 for y, w, z0, z1 in half]
        loft(bm, color, rings, painter=lambda s, i: GREEN if s == 1 and i in (1, 3) else None)
        for x in guns:                                   # gun collar: a lipped ring round the barrel
            st = [(FACE - .2, 1.0), (FACE + .14, 1.0), (FACE + .14, .76), (FACE - .04, .74)]
            rings = [[(x * h + cr * h * k * math.cos(a), y * h, zc * h + cr * h * k * math.sin(a))
                      for a in (math.pi / 8 + i * math.pi / 4 for i in range(8))] for y, k in st]
            loft(bm, color, rings, GREEN)
        crest(bm, color, [(.1, 1.1, .1, .1), (.75, 1.14, .09, .11), (1.22, 1.32, .14, .14),
                          (1.55, 1.12, .02, .03)], h)     # prow neck and head
        crest(bm, color, [(-.4, .9, .11, .1), (-.95, .88, .1, .11), (-1.22, 1.3, .07, .09),
                          (-.95, 1.48, .02, .03)], h)    # curled stern post
    return mesh_of("turret_" + size, make)


TURRETS = {s: turret_mesh(s) for s in SIZE_W}


def top_z(ob, x, y):
    tree = BVHTree.FromPolygons([v.co for v in ob.data.vertices], [p.vertices for p in ob.data.polygons])
    return tree.ray_cast(Vector((x, y, 40)), Vector((0, 0, -1)))[0].z


PARTS = {"hull": hull, "prow": prow, "citadel": citadel, "engine": engine}
# part -> (mount id, "turret" or "socket", size, x, y, z, yaw degrees); a large turret also carries mount id + "_b"
MOUNTS = {
    "hull": [("hull_partial_1", "turret", "medium", -16.0, 2.4, 0, 90), ("hull_partial_2", "turret", "medium", 16.0, 2.4, 0, -90),
             ("hull_partial_3", "turret", "large", -POD_X, -23.0, 0, 90), ("hull_partial_4", "turret", "large", POD_X, -15.0, 0, -90)],
    "prow": [("prow_fixed_1", "socket", "large", -12.4, BORE_Y, 0.7, 0), ("prow_fixed_2", "socket", "large", 12.4, BORE_Y, 0.7, 0)],
    "citadel": [("citadel_full", "turret", "large", 0, 0.3, 0, 0)],
    "engine": [("engine_partial_1", "turret", "small", -4.7, -3.0, 0, 155), ("engine_partial_2", "turret", "small", 4.7, -3.0, 0, -155)],
}
ARCS = {"hull_partial_1": 180, "hull_partial_2": 180, "hull_partial_3": 180, "hull_partial_4": 180,
        "engine_partial_1": 120, "engine_partial_2": 120, "citadel_full": 360}
WEAPON = {"small": "autocannon_light", "medium": "autocannon_medium", "large": "autocannon_large"}


def guns_of(mid, kind, size):
    """Hardpoint ids of a mount."""
    return [mid, mid + "_b"] if kind == "turret" and len(GUNS[size][0]) == 2 else [mid]


for part, make in PARTS.items():
    name = part + "_A01"
    ob = link(name, mesh_of(name, make))
    if part == "hull":
        for mark, at in (("prow", (0, PROW_Y, 0)), ("citadel", (0, CIT_Y, DECK)), ("engine", (0, AFT_Y, 0))):
            link(f"Mount_{mark}__{name}", None, ob, at)
    else:
        link(f"Mount_hull__{name}", None, ob)
    for mid, kind, size, x, y, z, yaw in MOUNTS[part]:
        if kind == "turret":
            h = SIZE_W[size] / 2
            t = link(f"turret_{mid}__{name}", TURRETS[size], ob, (x, y, top_z(ob, x, y) - 0.05), math.radians(yaw))
            for hp, gx in zip(guns_of(mid, kind, size), GUNS[size][0]):
                link(f"HardpointEmpty_{hp}_{size}__{name}", None, t, (gx * h, (FACE + .03) * h, GUNS[size][1] * h))
        else:
            link(f"HardpointEmpty_{mid}_{size}__{name}", None, ob, (x, y, z))
os.makedirs(DIR, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=DIR + "kit.blend")


# ── ship.tres ────────────────────────────────────────────────────────────────
def slot(name, category, size):
    return {"id": name, "categories": [category], "size": size}


def entry(part, hp, mass, power, price, stats, slots):
    out = {"kind": "warship", "tier": 1, "hp": hp, "mass": mass, "power_draw": power, "price": price, **stats,
           "module_slots": slots}
    out["hardpoints"] = {hp: m[2] for m in MOUNTS[part] for hp in guns_of(*m[:3])}
    return out


stats = {
    "hull_A01": entry("hull", 900, 4200, 14, 62000, {"cargo_volume": 200},
                      [slot("hull_shield", "shield", "medium"), slot("hull_shield_2", "shield", "medium"),
                       slot("hull_cargo", "cargo", "medium")]),
    "prow_A01": entry("prow", 700, 2800, 6, 34000, {}, [slot("prow_shield", "shield", "medium")]),
    "citadel_A01": entry("citadel", 350, 1400, 8, 26000, {"power_capacity": 60},
                         [slot("citadel_sensor", "sensor", "medium"), slot("citadel_utility", "utility", "medium")]),
    "engine_A01": entry("engine", 300, 1800, 28, 30000, {"thruster_force": 220000},
                        [slot("engine_boost", "boost", "medium")]),
}
sizes = {hp: m[2] for p in PARTS for m in MOUNTS[p] for hp in guns_of(*m[:3])}
ids = list(sizes)
TYPE = {"full": "full_turret", "partial": "partial_turret", "fixed": "fixed"}
types = {w: next(TYPE[t] for t in w.split("_") if t in TYPE) for w in ids}
data = {
    "base_stats": {"cargo_volume": 250, "hp": 600, "mass": 3000, "max_speed": 180, "linear_drag": 0.6,
                   "angular_drag": 3, "steering_brake": 0.5, "alignment_drag_base": 0.3, "thruster_force": 480000,
                   "torque_thrust_ratio": 0.22, "gyration_radius": 1.6, "max_torque": 32000, "power_capacity": 420,
                   "power_regen": 70},
    "part_stats": stats,
}
tail = {
    "hardpoint_types": types,
    "turret_arcs": {w: ARCS[w.removesuffix("_b")] for w, t in types.items() if t.endswith("turret")},
    "default_loadout": {"weapons": {w: WEAPON[sizes[w]] for w in ids}, "fire_groups": {w: [1] for w in ids},
                        "core": "core_civic_large", "modules": {"hull_shield": "shield_standard"}},
    "kit": {"parts_file": "kit.blend",
            "slots": [{"parts": {p: p + "_%s"}, "ids": ["A01"]} for p in PARTS],
            "joins": [[p, "hull", "Mount_" + p, "Mount_hull"] for p in PARTS if p != "hull"],
            "centre": True},
    "variants": {"draugr_jormungandr_a": {"display_name": "Jormungandr", "rarity": "rare", "kit_id": "kit:A01-A01-A01-A01"}},
    "assets": {},
    "effects": {"explosion": {"id": "explosion", "scale": 3.5}, "shield_hit": "shield_ripple"},
}
dump = lambda d: "".join(f"{k} = {json.dumps(v)}\n" for k, v in d.items())
open(DIR + "ship.tres", "w").write(f'''[gd_resource type="Resource" load_steps=2 format=3]

[ext_resource type="Script" path="res://core/resources/ShipDefinition.gd" id="1"]

[resource]
script = ExtResource("1")
ship_class = "draugr_jormungandr"
display_name = "Jormungandr"
class_type = "capital"
size_class = &"frigate"
base_value = {sum(s["price"] for s in stats.values())}
description = "Draugr Raiders dreadnought: a hammer prow on a serpent spine caged in ribs, and a stern citadel. Numbers from assets/blender/shipgen/pirate_draugr_jormungandr.py."
{dump(data)}core_size = "large"
{dump(tail)}''')
tris = lambda o: sum(len(p.vertices) - 2 for p in o.data.polygons)
for o in bpy.data.objects:
    if o.type == "MESH":
        print("BOX", o.name, [round(d, 1) for d in o.dimensions], "tris", tris(o))
print("TOTAL tris", sum(tris(o) for o in bpy.data.objects if o.type == "MESH"))

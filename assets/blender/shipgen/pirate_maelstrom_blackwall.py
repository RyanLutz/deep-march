"""Maelstrom Syndicate Blackwall (capital dreadnought, forked dual-pier hull). Builds content/ships/maelstrom_blackwall/
kit.blend from nothing and writes ship.tres. Safe to run again.
    Blender -b --python pirate_maelstrom_blackwall.py
Plan: docs/spec/system-shipgen/system-shipgen.md, "Pirate capital ships". Slots: hull, tower, engine, pier_l/r.
Frame: +Y forward, +Z up, metres. All parts are written in ship coordinates, then moved to their seat (SEAT).
Vertex colours: RED = gunmetal, GREEN = dark gunmetal, YELLOW = red glow, BLUE = engine throat.
The Syndicate is blind to windows (user, 2026-12-26): no glazing or cabin forms. Glow is only round camera lenses
and thin circuit lines.
Audit exceptions (closed shells set into the body, not extruded): girder frames, chords and braces, armour plates,
spikes and teeth, pipes, drums, capacitors, masts, camera lenses, glow lines, barbettes.
"""
import json, math, os
import bpy, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

CLASS = "maelstrom_blackwall"
DIR = os.path.abspath(os.path.dirname(__file__) + "/../../../content/ships/" + CLASS) + "/"
RED, GREEN, YELLOW, BLUE = (1, 0, 0, 1), (0, 1, 0, 1), (1, 1, 0, 1), (0, 0, 1, 1)
SEAT = {"tower": (0, -12, 4.0), "engine": (0, -24, 0), "pier_r": (9.0, 0, 0)}
PX = 9.0                                    # pier centre line
SIZE_W = {"small": 1.6, "medium": 2.6, "large": 4.0}


# ── mesh helpers (every one makes a closed shell) ────────────────────────────
def paint(color, faces, col):
    for f in faces:
        for loop in f.loops:
            loop[color] = col


def loft(bm, color, rings, col=RED, painter=None, cap0=None, cap1=None):
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    n, faces = len(vs[0]), []
    for s in range(len(vs) - 1):
        for i in range(n):
            f = bm.faces.new((vs[s][i], vs[s][(i + 1) % n], vs[s + 1][(i + 1) % n], vs[s + 1][i]))
            paint(color, [f], (painter and painter(s, i)) or col)
            faces.append(f)
    for ring, c in ((vs[0][::-1], cap0), (vs[-1], cap1)):
        f = bm.faces.new(ring)
        paint(color, [f], c or col)
        faces.append(f)
    bmesh.ops.recalc_face_normals(bm, faces=faces)
    return faces


def octa(y, w, lo, hi, cx=0.0, c=0.32):
    """Chamfered rectangle across Y. c = chamfer as a part of the smaller half size."""
    k = c * min(w, (hi - lo) / 2)
    return [(cx + x, y, z) for x, z in ((w - k, hi), (w, hi - k), (w, lo + k), (w - k, lo), (-w + k, lo), (-w, lo + k),
                                        (-w, hi - k), (-w + k, hi))]


def body(bm, color, stations, cx=0.0, c=0.32, **kw):
    """stations = (y, half width, bottom z, top z)."""
    return loft(bm, color, [octa(y, w, lo, hi, cx, c) for y, w, lo, hi in stations], **kw)


def tier(bm, color, stations, col=RED, c=0.3, painter=None, cap1=None):
    """Upright stack. stations = (z, half width, y back, y front)."""
    rings = []
    for z, w, y0, y1 in stations:
        k = c * min(w, (y1 - y0) / 2)
        rings.append([(x, y, z) for x, y in ((w - k, y1), (w, y1 - k), (w, y0 + k), (w - k, y0), (-w + k, y0), (-w, y0 + k),
                                             (-w, y1 - k), (-w + k, y1))])
    return loft(bm, color, rings, col, painter, cap1=cap1)


def plate(bm, color, outline, z0, z1, col=RED, bevel=0.35, top=None):
    """An armour plate from a top view outline, its top edge bevelled."""
    cx = sum(p[0] for p in outline) / len(outline)
    cy = sum(p[1] for p in outline) / len(outline)
    def ring(z, b):
        out = []
        for x, y in outline:
            d = math.hypot(x - cx, y - cy)
            k = 1 - b / d if d > b else 1
            out.append((cx + (x - cx) * k, cy + (y - cy) * k, z))
        return out
    return loft(bm, color, [ring(z0, 0), ring(z1 - bevel * 0.7, 0), ring(z1, bevel)], col, cap1=top or col)


def box(bm, color, x0, x1, y0, y1, z0, z1, col=RED):
    return loft(bm, color, [[(x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1)] for y in (y0, y1)], col)


def frame_of(d):
    d = d.normalized()     # a mirrored direction gives a mirrored basis, so left and right stay alike
    u = (d.cross(Vector((0, 0, 1))) if abs(d.z) < 0.99 else Vector((1, 0, 0))).normalized()
    return u, d.cross(u)


def beam(bm, color, a, b, r, col=RED):
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    u = (d.cross(Vector((0, 0, 1))) if abs(d.z) < 0.9 else Vector((1, 0, 0))).normalized()
    w = d.cross(u)
    return loft(bm, color, [[p + u * r, p + w * r, p - u * r, p - w * r] for p in (a, b)], col)


def spike(bm, color, base, tip, r, col=RED, n=4):
    base, tip = Vector(base), Vector(tip)
    u, w = frame_of(tip - base)
    vs = [bm.verts.new(base + u * r * math.cos(2 * math.pi * i / n) + w * r * math.sin(2 * math.pi * i / n)) for i in range(n)]
    apex = bm.verts.new(tip)
    faces = [bm.faces.new((vs[i], vs[(i + 1) % n], apex)) for i in range(n)] + [bm.faces.new(vs[::-1])]
    paint(color, faces, col)
    bmesh.ops.recalc_face_normals(bm, faces=faces)


def pipe(bm, color, pts, r, col=RED, n=6, bands=()):
    pts = [Vector(p) for p in pts]
    u = None
    rings = []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        u = frame_of(d)[0] if u is None else (u - d * u.dot(d)).normalized()
        w = d.cross(u)
        rings.append([p + u * r * math.cos(2 * math.pi * k / n) + w * r * math.sin(2 * math.pi * k / n) for k in range(n)])
    return loft(bm, color, rings, col, lambda s, i: GREEN if s in bands else None)


def ycyl(bm, color, x, z, stations, n=10, painter=None, cap0=None, cap1=None):
    """Cylinder along Y. stations = (y, radius)."""
    return loft(bm, color, [[(x + r * math.cos(2 * math.pi * (i + .5) / n), y, z + r * math.sin(2 * math.pi * (i + .5) / n))
                             for i in range(n)] for y, r in stations], RED, painter, cap0, cap1)


def nozzle(bm, color, x, z, y0, y1, r):
    """A drum from y0 aft to the open end y1: red bands, a lip, a dark inner wall and a blue throat."""
    l = y0 - y1
    st = [(y0, r * .8), (y0 - .6, r), (y1 + l * .45, r), (y1 + l * .45 - .1, r * 1.12), (y1 + l * .3, r * 1.12),
          (y1 + l * .3 - .1, r * .9), (y1 + 1.0, r * .9), (y1 + .9, r * 1.08), (y1, r * 1.08), (y1, r * .82), (y1 + 1.4, r * .6)]
    ycyl(bm, color, x, z, st, 8, lambda s, i: GREEN if s in (3, 5) else None, cap1=BLUE)


def lens(bm, color, centre, out, r, n=8):
    """A round camera: a dark raised collar with a small glowing disc."""
    c, d = Vector(centre), Vector(out).normalized()
    r *= 1.2                                    # reads from the game camera
    u, w = frame_of(d)
    loft(bm, color, [[c + d * t + (u * math.cos(2 * math.pi * (i + .5) / n) + w * math.sin(2 * math.pi * (i + .5) / n)) * rr
                      for i in range(n)] for t, rr in ((-0.35, r * 1.75), (0.2, r * 1.55), (0.24, r))], GREEN, cap1=YELLOW)


def eyes(bm, color, spots):
    """Lenses that lie on whatever is under them, seen from above. spots = (x, y, radius)."""
    tree = BVHTree.FromBMesh(bm)
    hits = [(tree.ray_cast(Vector((x, y, 60)), Vector((0, 0, -1))), r) for x, y, r in spots]
    for (at, normal, _i, _d), r in hits:
        lens(bm, color, at, normal, r, 8 if r > 0.45 else 6)


def glow(bm, color, pts, r=0.14):
    """A thin glowing cable run."""
    pipe(bm, color, pts, r, YELLOW, 4)


def trace(bm, color, path, r=0.14):
    """A glow line laid on the surface under a top view path."""
    tree = BVHTree.FromBMesh(bm)
    pts = []
    for (x0, y0), (x1, y1) in zip(path, path[1:]):
        steps = max(1, int(math.hypot(x1 - x0, y1 - y0) / 0.5))
        for i in range(steps + (1 if (x1, y1) == path[-1] else 0)):
            x, y = x0 + (x1 - x0) * i / steps, y0 + (y1 - y0) * i / steps
            pts.append(Vector((x, y, tree.ray_cast(Vector((x, y, 60)), Vector((0, 0, -1)))[0].z + 0.08)))
    keep = [pts[0]]
    for a, b in zip(pts[1:], pts[2:]):
        if (a - keep[-1]).normalized().dot((b - a).normalized()) < 0.999:
            keep.append(a)
    glow(bm, color, keep + [pts[-1]], r)


def barbette(bm, color, x, y, z, size):
    r = SIZE_W[size] * 0.62
    ring = lambda zz, k: [(x + r * k * math.cos(math.pi / 8 + i * math.pi / 4), y + r * k * math.sin(math.pi / 8 + i * math.pi / 4), zz)
                          for i in range(8)]
    loft(bm, color, [ring(z - 0.8, 1.12), ring(z, 1.12), ring(z + 0.35, 0.95)], cap1=GREEN)


# ── hull: the citadel body between the piers and the drives ──────────────────
def hull(bm, color):
    body(bm, color, [(3.6, 3.6, -2.2, 1.6), (0.3, 11.0, -4.0, 4.0), (-17, 11.0, -4.0, 4.0), (-19, 10.0, -4.4, 4.0),
                     (-24.3, 8.6, -3.6, 3.4)])
    # stepped deck plates
    for s in (1, -1):
        plate(bm, color, [(s * 4.4, 0.2), (s * 8.8, 0.2), (s * 10.4, -2), (s * 10.4, -7.5), (s * 4.4, -7.5)], 3.6, 4.7)
        plate(bm, color, [(s * 5.6, -7.0), (s * 10.7, -7.0), (s * 10.7, -15.5), (s * 8.6, -17), (s * 5.6, -17)], 3.6, 5.2)
        plate(bm, color, [(s * 5.0, -16.4), (s * 10.2, -16.4), (s * 9.4, -23.4), (s * 5.0, -23.4)], 3.4, 4.6)
        plate(bm, color, [(s * 6.6, -9.0), (s * 9.6, -9.0), (s * 9.6, -14.0), (s * 6.6, -14.0)], 5.0, 5.7, GREEN, 0.5)
        # deck edge spikes, seen from above
        for y, l in ((-6.0, 3.0), (-10.0, 3.6), (-14.0, 3.0)):
            spike(bm, color, (s * 10.3, y, 4.4), (s * (10.3 + l * .8), y + l * .55, 6.0), 0.6)
        # a cluster of cameras on each front shoulder, of mixed size
        n = Vector((s * 0.41, 0.90, 0.0))
        a, b = Vector((s * 3.6, 3.6, 0)), Vector((s * 11.0, 0.3, 0))
        for t, z, rad in ((0.45, 0.6, 0.85), (0.68, 1.5, 0.45), (0.72, -0.4, 0.35), (0.86, 0.8, 0.28)):
            p = a.lerp(b, t)
            lens(bm, color, (p.x, p.y, z), n, rad, 8 if rad > 0.4 else 6)
        # hoses from the deck to the drive nacelles
        for y, r in ((-10.0, .5), (-15.5, .5), (-20.5, .45)):
            pipe(bm, color, [(s * 8.6, y, 4.4), (s * 10.6, y, 6.4), (s * 13.8, y, 5.8), (s * 15.2, y, 2.6)], r)
    # centre spine plate ahead of the tower
    plate(bm, color, [(-3.4, 2.6), (3.4, 2.6), (4.8, -1.0), (4.8, -7.0), (-4.8, -7.0), (-4.8, -1.0)], 1.0, 4.9)
    for x in (-1.8, 0, 1.8):
        box(bm, color, x - 0.45, x + 0.45, -5.2, -1.2, 4.6, 5.25, GREEN)
    for s in (1, -1):
        barbette(bm, color, s * 8.8 / 1.08, -3.6, 4.75, "large")
        barbette(bm, color, s * 9.8 / 1.08, -20.2, 4.65, "medium")
    trace(bm, color, [(-3.3, 1.8), (-3.3, -1.2), (-4.1, -2.4), (-4.1, -6.8)])
    trace(bm, color, [(3.3, 1.0), (3.3, -0.4), (2.9, -1.0), (2.9, -6.6)])
    trace(bm, color, [(-9.0, -7.6), (-7.8, -8.8), (-7.8, -15.4), (-6.6, -16.8), (-6.6, -22.6)], 0.12)
    trace(bm, color, [(9.0, -7.6), (7.8, -8.8), (7.8, -13.0)], 0.12)
    eyes(bm, color, [(-1.5, 1.2, 0.6), (0.1, 0.2, 0.3), (7.2, -0.9, 0.4), (-8.2, -12.0, 0.55), (8.4, -15.4, 0.35), (7.0, -22.0, 0.4)])


# ── tower ────────────────────────────────────────────────────────────────────
def tower(bm, color):
    """A blind machine mast: a plinth, braced legs round a coil trunk, an armoured camera head, antennas."""
    tier(bm, color, [(3.6, 6.6, -20.0, -5.6), (5.4, 6.6, -20.0, -5.6), (6.6, 5.2, -18.8, -7.2)], c=0.55)
    tier(bm, color, [(6.3, 1.3, -13.0, -10.4), (12.2, 1.3, -13.0, -10.4)], GREEN)                # trunk
    for z in (7.2, 8.5, 9.8, 11.1):                                                              # coil discs
        tier(bm, color, [(z, 2.5, -14.0, -9.4), (z + 0.55, 2.5, -14.0, -9.4)], c=0.6)
    for s in (1, -1):
        for y0, y1 in ((-7.6, -9.4), (-16.6, -14.2)):
            beam(bm, color, (s * 4.6, y0, 6.2), (s * 2.6, y1, 12.6), 0.55)
        beam(bm, color, (s * 3.7, -8.4, 9.0), (s * 3.7, -15.5, 9.0), 0.3, GREEN)
    # the head: a blunt faceted armour pod, no glazing
    tier(bm, color, [(11.8, 2.4, -14.2, -9.0), (12.8, 4.1, -15.4, -7.3), (14.6, 4.1, -15.2, -7.3), (16.0, 2.3, -13.8, -8.8)],
         c=0.6)
    plate(bm, color, [(-4.4, -8.6), (-1.6, -6.4), (1.6, -6.4), (4.4, -8.6), (3.6, -10.0), (-3.6, -10.0)], 14.7, 15.5)  # brow
    # camera cluster: one large eye off centre, smaller ones round it
    for x, z, rad in ((-0.6, 13.5, 0.82), (1.15, 14.05, 0.42), (1.2, 12.95, 0.3), (0.55, 13.0, 0.2)):
        lens(bm, color, (x, -7.3, z), (0, 1, 0), rad, 8 if rad > 0.35 else 6)
    for s, rad in ((-1, 0.45), (1, 0.62)):
        lens(bm, color, (s * 2.9, -8.5, 13.6), (s * .7, .7, 0), rad)
        lens(bm, color, (s * 4.1, -11.6 - s * .6, 13.5), (s, 0, 0), rad * .7, 6)
    eyes(bm, color, [(-0.7, -11.0, 0.75), (1.1, -12.2, 0.45), (0.9, -10.0, 0.28), (-3.4, -18.0, 0.55), (4.0, -8.4, 0.5),
                     (-4.2, -9.0, 0.35), (-4.8, -11.6, 0.28), (4.6, -15.4, 0.35)])
    # camera booms
    for s, y, z, rad in ((-1, -11.0, 14.0, 0.55), (1, -13.6, 15.2, 0.4)):
        pipe(bm, color, [(s * 3.6, y, 13.4), (s * 5.6, y, z), (s * 6.8, y + .6, z)], 0.3, GREEN, 5)
        box(bm, color, s * 6.2, s * 7.6, y, y + 1.6, z - 0.7, z + 0.7)
        lens(bm, color, (s * 6.9, y + 1.6, z), (0, 1, 0), rad * .8, 6)
        eyes(bm, color, [(s * 6.9, y + 0.8, rad * .7)])
    # raked horns
    for s in (1, -1):
        spike(bm, color, (s * 3.4, -9.4, 14.8), (s * 6.2, -5.6, 18.0), 0.7)
        spike(bm, color, (s * 3.4, -13.6, 14.6), (s * 6.0, -15.6, 18.2), 0.6)
        spike(bm, color, (s * 5.6, -18.6, 5.6), (s * 8.4, -21.4, 9.8), 0.7)
        # cables from the head down to the deck
        pipe(bm, color, [(s * 1.6, -14.6, 12.8), (s * 2.6, -17.0, 11.4), (s * 3.0, -17.6, 8.6), (s * 3.2, -17.6, 6.4)], 0.45, GREEN)
    # capacitor coil stack, one side only
    for i, z in enumerate((6.5, 7.5, 8.5, 9.5)):
        tier(bm, color, [(z, 1.5, -17.0, -14.2), (z + 0.7, 1.5 - .15 * i, -17.0, -14.2)], GREEN, c=0.6)
    # antennas, off centre
    for x, y, z0, h, rad in ((-1.1, -13.0, 15.6, 22.6, .34), (0.2, -13.6, 15.6, 20.0, .26), (-1.7, -12.0, 15.6, 18.6, .22),
                             (3.4, -16.6, 6.4, 14.0, .3)):
        spike(bm, color, (x, y, z0), (x, y, h), rad)
    box(bm, color, -2.3, 0.8, -13.4, -13.0, 18.4, 18.8)
    # circuit runs: up the front legs, along the plinth
    for s in (1, -1):
        glow(bm, color, [(s * 4.6, -7.1, 6.3), (s * 2.6, -8.9, 12.7)], 0.13)
        glow(bm, color, [(s * 6.7, -8.6, 4.2), (s * 6.7, -12.0, 4.2), (s * 6.7, -13.2, 5.1), (s * 6.7, -18.4, 5.1)], 0.13)
    glow(bm, color, [(-3.4, -5.55, 4.4), (-0.8, -5.55, 4.4), (0.0, -5.55, 5.1), (3.4, -5.55, 5.1)], 0.13)
    barbette(bm, color, 0, -18.4, 7.3, "medium")


# ── engine: stern drive block and the two side nacelles ──────────────────────
def engine(bm, color):
    body(bm, color, [(-23.6, 8.6, -3.6, 3.4), (-27, 8.4, -4.2, 4.0), (-32, 7.8, -3.8, 3.6)])
    plate(bm, color, [(-4.6, -24.2), (4.6, -24.2), (5.6, -27), (4.4, -31.4), (-4.4, -31.4), (-5.6, -27)], 3.4, 5.2)
    for x in (-2.4, 0, 2.4):
        box(bm, color, x - 0.6, x + 0.6, -30.4, -25.6, 4.9, 5.7, GREEN)
    for s in (1, -1):
        nozzle(bm, color, s * 4.0, -0.2, -31.0, -38.6, 2.9)
        # the armoured nacelle box, held off the citadel
        body(bm, color, [(-9.6, 1.8, -2.4, 2.6), (-12.0, 3.0, -3.8, 3.8), (-26, 3.2, -4.0, 4.0), (-28.6, 2.6, -3.4, 3.4)],
             cx=s * 17.4)
        body(bm, color, [(-18.4, 3.5, -4.3, 4.35), (-23.4, 3.6, -4.3, 4.35)], cx=s * 17.4)          # collar plate
        for y in (-13.0, -25.0):                                                                    # pylons
            beam(bm, color, (s * 9.0, y, 1.0), (s * 15.2, y, 1.0), 1.1, GREEN)
        for y, z, rad in ((-10.5, 2.4, .8), (-16.0, -0.4, .65), (-19.5, 2.6, .9)):                  # thick cables
            pipe(bm, color, [(s * 10.6, y + 1.5, z), (s * 11.9, y + .4, z + 1.5), (s * 14.2, y - 1.0, z + 1.5),
                             (s * 15.6, y - 2.0, z)], rad)
            if rad > .8:
                glow(bm, color, [(s * 10.6, y + 1.5, z + rad), (s * 11.9, y + .4, z + 1.5 + rad), (s * 14.2, y - 1.0, z + 1.5 + rad),
                                 (s * 15.6, y - 2.0, z + rad)], 0.13)
        pipe(bm, color, [(s * 9.6, -3.0, 2.0), (s * 14.2, -4.6, 3.6), (s * 16.6, -7.6, 2.8), (s * 17.2, -10.4, 1.2)], 0.75)
        pipe(bm, color, [(s * 10.0, -4.0, -1.6), (s * 12.8, -6.0, -2.6), (s * 15.8, -10.0, -1.4), (s * 16.8, -12.0, -1.0)], 0.6)
        lens(bm, color, (s * 16.8, -9.6, 0.5), (0, 1, 0), 0.7)
        lens(bm, color, (s * 18.2, -9.6, -0.5), (0, 1, 0), 0.32, 6)
        lens(bm, color, (s * 21.0, -20.0, 0.8), (s, 0, 0), 0.75)
        lens(bm, color, (s * 21.0, -21.8, 0.0), (s, 0, 0), 0.35, 6)
        glow(bm, color, [(s * 20.5, -12.4, 0.6), (s * 20.65, -15.4, 0.6), (s * 20.7, -16.6, -1.2), (s * 21.05, -18.6, -1.2)], 0.14)
        nozzle(bm, color, s * 16.0, 5.0, -13.6, -40.0, 1.9)                                           # upper long drum
        nozzle(bm, color, s * 18.4, -0.6, -27.0, -39.0, 2.3)                                          # lower drive
        # long blade over the drum, pointed aft
        plate(bm, color, [(s * 17.0, -15), (s * 20.0, -18), (s * 20.2, -33), (s * 18.8, -43), (s * 17.8, -34), (s * 17.0, -30)],
              3.4, 6.4, RED, 0.7)
        trace(bm, color, [(s * 18.2, -17.6), (s * 18.2, -24.0), (s * 19.0, -25.4), (s * 19.0, -36.0)])
        plate(bm, color, [(s * 18.0, -9.8), (s * 19.8, -11.6), (s * 19.8, -14.4), (s * 15.0, -14.4), (s * 15.0, -9.8)], 3.0, 4.4)
        barbette(bm, color, s * 17.4, -11.8, 4.5, "medium")
        # serrations on the outer flank
        for y, l in ((-12.6, 3.0), (-15.8, 3.6), (-25.6, 3.4)):
            spike(bm, color, (s * 20.2, y, 1.8), (s * (19.1 + l), y - l * .5, 2.4), 0.8)
        pipe(bm, color, [(s * 6.0, -30.6, 3.4), (s * 7.4, -33.0, 4.8), (s * 11.0, -32, 4.8), (s * 15.0, -30, 4.6)], 0.55)
        trace(bm, color, [(s * 3.9, -24.8), (s * 3.9, -30.8)], 0.12)
    eyes(bm, color, [(-3.8, -26.0, 0.5), (1.4, -31.0, 0.3)])


# ── pier (right side): girder truss and the serrated jaw ─────────────────────
FRAME_Y = (5.6, 11.8, 18.0, 24.2, 30.0)
W_O, H_O = 4.3, 4.1        # frame outer half sizes


def jy(y):
    """The jaw tables run from y 26 to 47; the built jaw runs from 30 to 45."""
    return 30.0 + (y - 26.0) * 15.0 / 21.0


def frame_ring(bm, color, y, thick, grow=0.0):
    """A chamfered ring frame: the girder rib, a closed torus of square section."""
    def ring(yy, inset):
        w, h = W_O + grow - inset, H_O + grow - inset
        k = 1.9 - inset * 0.45
        return [bm.verts.new((PX + x, yy, z)) for x, z in ((w - k, h), (w, h - k), (w, -h + k), (w - k, -h), (-w + k, -h),
                                                           (-w, -h + k), (-w, h - k), (-w + k, h))]
    loops = [ring(y - thick / 2, 0), ring(y + thick / 2, 0), ring(y + thick / 2, 0.85), ring(y - thick / 2, 0.85)]
    faces = [bm.faces.new((loops[s][i], loops[s][(i + 1) % 8], loops[(s + 1) % 4][(i + 1) % 8], loops[(s + 1) % 4][i]))
             for s in range(4) for i in range(8)]
    paint(color, faces, RED)
    bmesh.ops.recalc_face_normals(bm, faces=faces)


def pier(bm, color):
    for y in FRAME_Y:
        frame_ring(bm, color, y, 1.5)
    # chords
    cx, cz = 3.2, 3.15
    for sx in (-1, 1):
        for sz in (-1, 1):
            beam(bm, color, (PX + sx * cx, -0.5, sz * cz), (PX + sx * cx, 32, sz * cz), 0.55)
    # X braces: top and both sides
    stops = (0.6,) + FRAME_Y
    for a, b in zip(stops, stops[1:]):
        beam(bm, color, (PX - cx, a, cz), (PX + cx, b, cz), 0.42)
        beam(bm, color, (PX + cx, a, cz + .03), (PX - cx, b, cz + .03), 0.42)
        for sx in (-1, 1):
            beam(bm, color, (PX + sx * cx, a, -cz), (PX + sx * cx, b, cz), 0.32)
            beam(bm, color, (PX + sx * (cx + .03), a, cz), (PX + sx * (cx + .03), b, -cz), 0.32)
    # inside: the red floor, the power trunk and capacitor banks seen through the girders
    box(bm, color, PX - 2.1, PX + 2.1, -0.5, 31.0, -2.9, -2.3, GREEN)
    box(bm, color, PX - 0.7, PX + 0.7, -0.5, 31.0, -2.5, -0.9)
    for y in (8.7, 14.9, 21.1, 27.1):
        ycyl(bm, color, PX, -0.9, [(y - 0.8, 1.5), (y + 0.8, 1.5)], 8, cap0=GREEN, cap1=GREEN)
    # root collar on the hull face, with a turret deck
    body(bm, color, [(-0.6, 4.5, -4.1, 4.1), (2.8, 4.5, -4.1, 4.1)], cx=PX, c=0.45)
    barbette(bm, color, PX, 1.2, 4.2, "small")
    lens(bm, color, (PX + 4.5, 1.6, 0.6), (1, 0, 0), 0.6)
    lens(bm, color, (PX + 4.5, 0.2, -0.3), (1, 0, 0), 0.3, 6)
    # upper jaw: armoured blade that leans in toward the gap
    def jaw(st, col=RED):
        loft(bm, color, [octa(jy(y), w * 1.12, lo, hi, cx) for y, w, lo, hi, cx in st], col)
    jaw([(25.6, 3.9, 0.2, 4.0, PX), (32, 3.6, 0.6, 4.0, PX - .1), (38, 2.4, 0.9, 3.0, PX - .7), (47, 0.12, 1.2, 1.5, PX - 2.0)])
    jaw([(25.0, 4.25, 1.6, 4.55, PX), (31.0, 3.95, 1.8, 4.5, PX - .05)])          # overlapping armour caps
    jaw([(30.0, 3.7, 2.0, 5.0, PX - .1), (36.0, 2.9, 1.8, 4.1, PX - .5)])
    jaw([(35.0, 2.2, 1.7, 3.8, PX - .5), (40.5, 1.3, 1.5, 2.9, PX - 1.0)])
    for y, w, hi, cx in ((25.0, 4.25, 4.55, PX), (30.0, 3.7, 5.0, PX - .1), (35.0, 2.2, 3.8, PX - .5)):   # red lips of the caps
        jaw([(y - .15, w + .08, 2.0, hi + .08, cx), (y + .9, w + .04, 2.0, hi + .08, cx - .02)], GREEN)
    for y, z, rad in ((29.0, 2.8, 0.6), (31.0, 3.2, 0.3), (31.3, 2.4, 0.25)):     # camera cluster on the jaw flank
        lens(bm, color, (PX + 4.05 - (y - 29.0) * .02, jy(y), z), (1, 0.05, 0), rad, 8 if rad > .4 else 6)
    trace(bm, color, [(PX + 1.3, jy(25.6)), (PX + 1.3, jy(30.5)), (PX + .2, jy(33.0)), (PX - .9, jy(36.0)), (PX - 1.7, jy(43.0))])
    eyes(bm, color, [(PX - .7, jy(37.6), 0.65), (PX + .4, jy(40.0), 0.35), (PX - 1.7, jy(40.6), 0.28), (PX - 1.6, jy(26.6), 0.5),
                     (PX + 2.6, 1.8, 0.55), (PX - 2.6, 0.6, 0.35), (PX - 2.6, 1.9, 0.25)])
    # circuit runs on the top chords: the outer whole, the inner broken
    top = 3.15 + 0.55
    glow(bm, color, [(PX + 3.2, 2.6, top), (PX + 3.2, 30.6, top)], 0.15)
    for y0, y1 in ((6.6, 11.0), (19.0, 29.0)):
        glow(bm, color, [(PX - 3.2, y0, top), (PX - 3.2, y1, top)], 0.15)
    # lower jaw
    jaw([(25.6, 3.4, -4.2, -1.4, PX), (33, 2.8, -3.8, -1.6, PX - .3), (43.5, 0.12, -1.9, -1.6, PX - 1.7)])
    # the throat behind the jaws
    box(bm, color, PX - 2.6, PX + 2.6, 29.4, 31.4, -2.4, 1.2, GREEN)
    # teeth in the mouth: they show at the jaw edges from above too
    for i, y in enumerate((29.0, 32.0, 35.0, 38.0, 41.0)):
        t = (y - 26) / 21.0
        w, c = 4.0 * (1 - t ** 1.6), PX - 2.0 * t ** 1.5
        y = jy(y)
        for s in (-1, 1):
            spike(bm, color, (c + s * w * .82, y, 1.4), (c + s * (w * .82 + .5), y + .9, -0.6), 0.42)
            if y < jy(40):
                spike(bm, color, (c + s * w * .66, y + 1.4, -2.0), (c + s * (w * .66 + .4), y + 2.3, -0.2), 0.36)
    # saw blades on the outer edge of the jaw, swept forward
    for y, x, l in ((27.0, PX + 3.9, 3.8), (31.5, PX + 3.4, 3.6), (35.8, PX + 2.0, 3.0), (39.8, PX + .4, 2.4)):
        plate(bm, color, [(x - 0.6, jy(y) - 1.8), (x + l * .75, jy(y) + 2.4), (x - 0.9, jy(y) + 1.4)], 1.4, 2.4, RED, 0.2)
    # tall spikes on the jaw back
    for x, y, z, l in ((PX + 2.0, 27.5, 4.3, 3.8), (PX - 2.2, 29.0, 4.3, 3.0), (PX + .4, 33.0, 4.7, 4.2), (PX - 1.4, 36.5, 3.8, 3.0),
                       (PX + .5, 38.5, 3.2, 2.6)):
        spike(bm, color, (x, jy(y), z), (x + (x - PX) * .35, jy(y) + l * .45, z + l), 0.6)
    # outer flank spikes on the girder frames
    for y in FRAME_Y:
        spike(bm, color, (PX + 4.1, y, 1.4), (PX + 7.0, y + 2.2, 2.6), 0.65)
    barbette(bm, color, PX, 32.0, 5.1, "medium")
    # fixed gun port in the upper jaw face
    ycyl(bm, color, PX - .5, 3.4, [(jy(36.6), 1.0), (jy(39.4), 1.0), (jy(39.4), 0.6), (jy(38.4), 0.5)], 8, lambda s, i: GREEN if s else None, cap1=GREEN)


# ── Blender objects ──────────────────────────────────────────────────────────
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0

MATERIAL = bpy.data.materials.new("pirate_vertex_colour")
MATERIAL.use_nodes = True
attr = MATERIAL.node_tree.nodes.new("ShaderNodeVertexColor")
attr.layer_name = "Color"
MATERIAL.node_tree.links.new(attr.outputs["Color"], MATERIAL.node_tree.nodes["Principled BSDF"].inputs["Base Color"])


def new_bm():
    bm = bmesh.new()
    return bm, bm.loops.layers.color.new("Color")


def mesh_of(name, bm, seat=(0, 0, 0), mirror=False):
    open_edges = [e for e in bm.edges if len(e.link_faces) != 2]
    assert not open_edges, f"{name}: {len(open_edges)} open edges"
    for v in bm.verts:
        v.co -= Vector(seat)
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
        e.smooth = e.calc_face_angle() < math.radians(31)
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
    """Angular armoured turret: a dark base ring, a wedge house and a red optic on its face."""
    h = SIZE_W[size] / 2
    bm, color = new_bm()
    ring = lambda z, r: [(r * h * math.cos(math.pi / 8 + i * math.pi / 4), r * h * math.sin(math.pi / 8 + i * math.pi / 4), z * h)
                         for i in range(8)]
    loft(bm, color, [ring(0, 1.05), ring(.28, .95)], cap1=GREEN)
    tier(bm, color, [(.2 * h, .9 * h, -.95 * h, .85 * h), (.6 * h, .9 * h, -.95 * h, .85 * h), (.95 * h, .55 * h, -.7 * h, .5 * h)],
         c=0.55)
    box(bm, color, -.4 * h, .4 * h, -.6 * h, .2 * h, .85 * h, 1.08 * h, GREEN)
    lens(bm, color, (-.3 * h, .84 * h, .44 * h), (0, 1, 0), .14 * h, 6)
    return mesh_of("turret_" + size, bm)


TURRETS = {s: turret_mesh(s) for s in SIZE_W}


def top_z(part_ob, x, y):
    tree = BVHTree.FromPolygons([v.co for v in part_ob.data.vertices], [p.vertices for p in part_ob.data.polygons])
    return tree.ray_cast(Vector((x, y, 60)), Vector((0, 0, -1)))[0].z


# part -> mounts (id with {s} for l/r, kind, size, x, y, z, yaw degrees), ship coordinates of the right side
MOUNTS = {
    "hull": [("hull_full_1", "turret", "large", -8.8, -3.6, 0, 0), ("hull_full_2", "turret", "large", 8.8, -3.6, 0, 0),
             ("hull_partial_1", "turret", "medium", -9.8, -20.2, 0, 90), ("hull_partial_2", "turret", "medium", 9.8, -20.2, 0, -90)],
    "tower": [("tower_full", "turret", "medium", 0, -19.36, 0, 180)],
    "engine": [("engine_partial_1", "turret", "medium", -18.8, -11.8, 0, 60), ("engine_partial_2", "turret", "medium", 18.8, -11.8, 0, -60)],
    "pier": [("pier_{s}_full", "turret", "medium", PX, 32.0, 0, 0), ("pier_{s}_fixed", "socket", "medium", PX - .5, 39.8, 3.4, 0),
             ("pier_{s}_partial", "turret", "small", PX, 1.2, 0, -90)],
}
MAKE = {"hull": hull, "tower": tower, "engine": engine, "pier": pier}

SEAT_TOWER = Vector(SEAT["tower"])
for part, make in MAKE.items():
    for side in ("R", "L") if part == "pier" else ("",):
        name = f"{part}_{side}_A01" if side else f"{part}_A01"
        seat = Vector(SEAT.get("pier_r" if side else part, (0, 0, 0)))
        bm, color = new_bm()
        make(bm, color)
        for v in bm.verts:   # the citadel and drives are widened, the tower is enlarged about its seat
            if part in ("hull", "engine"):
                v.co.x *= 1.08
            elif part == "tower":
                v.co = SEAT_TOWER + (v.co - SEAT_TOWER) * 1.15
        ob = link(name, mesh_of(name, bm, seat, side == "L"))
        if part == "hull":
            for mark, at in SEAT.items():
                link(f"Mount_{mark}__{name}", None, ob, at)
            link(f"Mount_pier_l__{name}", None, ob, (-PX, 0, 0))
        else:
            link(f"Mount_hull__{name}", None, ob)
        sgn = -1 if side == "L" else 1
        for mid, kind, size, x, y, z, yaw in MOUNTS[part]:
            mid = mid.format(s=side.lower())
            x, y, z = (x - seat.x) * sgn, y - seat.y, z - seat.z
            if kind == "turret":
                h = SIZE_W[size] / 2
                t = link(f"turret_{mid}__{name}", TURRETS[size], ob, (x, y, top_z(ob, x, y) - 0.02),
                         math.radians(yaw * sgn if abs(yaw) != 180 else yaw))
                link(f"HardpointEmpty_{mid}_{size}__{name}", None, t, (0, 0.95 * h, 0.45 * h))
            else:
                link(f"HardpointEmpty_{mid}_{size}__{name}", None, ob, (x, y, z))
os.makedirs(DIR, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=DIR + "kit.blend")


# ── ship.tres ────────────────────────────────────────────────────────────────
def slot(name, categories, size="medium"):
    return {"id": name, "categories": categories.split(), "size": size}


def stat(part, hp, mass, power, price, slots=None, **extra):
    out = {"kind": "blackwall", "tier": 1, "hp": hp, "mass": mass, "power_draw": power, "price": price, **extra}
    if slots:
        out["module_slots"] = slots
    mounts = MOUNTS[part[:4] if part.startswith("pier") else part]
    out["hardpoints"] = {m[0].format(s=part[5:6].lower()): m[2] for m in mounts}
    return out


stats = {
    "hull_A01": stat("hull", 900, 3200, 14, 68000,
                     [slot("hull_shield", "shield"), slot("hull_shield_2", "shield"), slot("hull_cargo", "cargo")],
                     power_capacity=60),
    "tower_A01": stat("tower", 220, 600, 8, 22000, [slot("tower_sensor", "sensor"), slot("tower_utility", "utility")],
                      power_regen=10),
    "engine_A01": stat("engine", 450, 2000, 26, 42000, [slot("engine_boost", "boost"), slot("engine_utility", "utility", "small")],
                       thruster_force=180000, max_torque=30000),
    "pier_L_A01": stat("pier_L_A01", 260, 800, 4, 18000, [slot("pier_utility", "utility", "small")]),
    "pier_R_A01": stat("pier_R_A01", 260, 800, 4, 18000),
}
mount_ids = [w for s in stats.values() for w in s["hardpoints"]]
total = sum(s["power_draw"] for s in stats.values()) + 6 * len(mount_ids) + 8
assert total <= 240, total

types = {w: {"full": "full_turret", "partial": "partial_turret", "fixed": "fixed"}[
    [p for p in w.split("_") if p in ("full", "partial", "fixed")][0]] for w in mount_ids}
ids = ["A01"]
data = {
    "base_stats": {"cargo_volume": 400, "hp": 600, "mass": 4000, "max_speed": 160, "linear_drag": 0.6,
                   "angular_drag": 3, "steering_brake": 0.5, "alignment_drag_base": 0.3, "thruster_force": 420000,
                   "torque_thrust_ratio": 0.28, "gyration_radius": 1.6, "max_torque": 40000, "power_capacity": 500,
                   "power_regen": 80},
    "part_stats": stats,
}
tail = {
    "hardpoint_types": types,
    "turret_arcs": {w: (360 if t == "full_turret" else 120) for w, t in types.items() if t.endswith("turret")},
    "default_loadout": {"weapons": {w: "pulse_laser" for w in mount_ids}, "fire_groups": {w: [1] for w in mount_ids},
                        "core": "core_civic_large", "modules": {"hull_shield": "shield_standard"}},
    "kit": {"parts_file": "kit.blend",
            "slots": [{"parts": {p: p + "_%s"}, "ids": ids} for p in ("hull", "tower", "engine")]
            + [{"parts": {"pier_l": "pier_L_%s", "pier_r": "pier_R_%s"}, "ids": ids}],
            "joins": [[p, "hull", "Mount_" + p, "Mount_hull"] for p in ("tower", "engine", "pier_l", "pier_r")],
            "centre": True},
    "variants": {CLASS + "_a": {"display_name": "Blackwall", "rarity": "rare", "kit_id": "kit:A01-A01-A01-A01"}},
    "assets": {},
    "effects": {"explosion": {"id": "explosion", "scale": 3.5}, "shield_hit": "shield_ripple"},
}
dump = lambda d: "".join(f"{k} = {json.dumps(v)}\n" for k, v in d.items())
open(DIR + "ship.tres", "w").write(f'''[gd_resource type="Resource" load_steps=2 format=3]

[ext_resource type="Script" path="res://core/resources/ShipDefinition.gd" id="1"]

[resource]
script = ExtResource("1")
ship_class = "{CLASS}"
display_name = "Blackwall"
class_type = "capital"
size_class = &"frigate"
base_value = {sum(s["price"] for s in stats.values())}
description = "Maelstrom Syndicate fleet capital dreadnought: two girder piers with serrated jaws, a blind camera mast and clustered stern drives."
{dump(data)}core_size = "large"
{dump(tail)}''')

# size and triangles of the assembled ship
lo, hi, tris = Vector((1e9,) * 3), Vector((-1e9,) * 3), 0
bpy.context.view_layer.update()
seats = {**SEAT, "pier_l": (-PX, 0, 0), "hull": (0, 0, 0)}
for o in bpy.data.objects:
    if o.type != "MESH":
        continue
    root = o.parent or o
    part = root.name.rsplit("_", 1)[0].replace("_L", "_l").replace("_R", "_r")
    at = Vector(seats[part])
    tris += sum(len(p.vertices) - 2 for p in o.data.polygons)
    for v in o.data.vertices:
        co = o.matrix_world @ v.co + at
        lo, hi = Vector(map(min, lo, co)), Vector(map(max, hi, co))
print(f"BUILT size x {hi.x - lo.x:.1f} y {hi.y - lo.y:.1f} z {hi.z - lo.z:.1f}, tris {tris}, mounts {len(mount_ids)}, power {total}")

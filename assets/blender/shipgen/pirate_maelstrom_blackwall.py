"""Maelstrom Syndicate Blackwall (capital dreadnought, forked dual-pier hull). Builds content/ships/maelstrom_blackwall/
kit.blend from nothing and writes ship.tres. Safe to run again.
    Blender -b --python pirate_maelstrom_blackwall.py
Plan: docs/spec/system-shipgen/system-shipgen.md, "Pirate capital ships". Slots: hull, tower, engine, pier_l/r.
Frame: +Y forward, +Z up, metres. All parts are written in ship coordinates, then moved to their seat (SEAT).
Vertex colours: RED = gunmetal, GREEN = dark gunmetal, YELLOW = red glow, BLUE = engine throat.
The Syndicate is blind to windows (user, 2026-12-26): no glazing or cabin forms. Glow is only round camera lenses
and thin circuit lines.
The glow is a system (user, round 3): one central eye on the mast, matched node lenses in fixed mirrored places
(pier tips, pier roots, nacelle fronts, blade ends) and two circuits a side that start at the eye and end at a lens.
The whole ship is mirrored port and starboard.
Audit exceptions (closed shells set into the body, not extruded): girder frames, chords and braces, armour plates,
spikes and teeth, pipes, drums, capacitors, masts, camera lenses, glow lines, barbettes.
"""
import json, math, os
import bpy, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sizes import omf, omf_parts

CLASS = "maelstrom_blackwall"
DIR = os.path.abspath(os.path.dirname(__file__) + "/../../../content/ships/" + CLASS) + "/"
RED, GREEN, YELLOW, BLUE = (1, 0, 0, 1), (0, 1, 0, 1), (1, 1, 0, 1), (0, 0, 1, 1)
SEAT = {"tower": (0, -12, 4.0), "engine": (0, -24, 0), "pier_r": (9.0, 0, 0)}
PX = 9.0                                    # pier centre line
SIZE_W = {"small": 2.6, "medium": 4.2, "large": 6.0}   # turret widths
GUNS = {"small": 1, "medium": 2, "large": 2}
GUN_Y, GUN_Z, GUN_X = 0.74, 0.55, 0.36      # muzzle-model origin in turret half widths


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


# Syndicate engine shapes: X cross, diamond, thin slit. An outline is f(inset) -> [(x, z)].
def cross(reach, half):
    def f(t):
        r, a = reach - t, half - t
        pts = ((a, a), (r, a), (r, -a), (a, -a), (a, -r), (-a, -r), (-a, -a), (-r, -a), (-r, a), (-a, a), (-a, r), (a, r))
        c = math.cos(math.pi / 4)
        return [((x - z) * c, (x + z) * c) for x, z in pts]
    return f


def diamond(hw, hh):
    return lambda t: [((hw - t) * x, (hh - t * hh / hw) * z) for x, z in ((1, 0), (0, 1), (-1, 0), (0, -1))]


def slit(hw, hh):
    """A tall thin slot with pointed ends."""
    return lambda t: [(hw - t, hh - hw - t), (0, hh - t * 2), (-hw + t, hh - hw - t), (-hw + t, -hh + hw + t),
                      (0, -hh + t * 2), (hw - t, -hh + hw + t)]


def nozzle(bm, color, shape, x, z, y0, y1, wall=.45):
    """An engine from y0 aft to the open end y1: a dark band, a lip, a sunk dark throat with a blue bottom."""
    l = y0 - y1
    st = [(y0, .3), (y0 - .6, 0), (y1 + l * .45, 0), (y1 + l * .45 - .1, -.25), (y1 + l * .3, -.25),
          (y1 + l * .3 - .1, .1), (y1 + 1.0, .1), (y1 + .9, -.18), (y1, -.18), (y1, wall), (y1 + .47, wall + .07)]
    loft(bm, color, [[(x + a, y, z + c) for a, c in shape(t)] for y, t in st], RED,
         lambda s, i: GREEN if s in (3, 5, 9) else None, cap1=BLUE)


NODE, LINE = 0.55, 0.15      # radius of every node lens; half width of every circuit line


def lens(bm, color, centre, out, r, n=8):
    """A round camera: a dark raised collar with a small glowing disc."""
    c, d = Vector(centre), Vector(out).normalized()
    r *= 1.2                                    # reads from the game camera
    u, w = frame_of(d)
    loft(bm, color, [[c + d * t + (u * math.cos(2 * math.pi * (i + .5) / n) + w * math.sin(2 * math.pi * (i + .5) / n)) * rr
                      for i in range(n)] for t, rr in ((-0.35, r * 1.75), (0.2, r * 1.55), (0.24, r))], GREEN, cap1=YELLOW)


def glow(bm, color, pts, r=LINE):
    """A thin glowing cable run."""
    pipe(bm, color, pts, r, YELLOW, 4)


def trace(bm, color, path, r=LINE):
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


def barbette(bm, color, x, y, top, foot, size, k=1.0):
    """The turret seat: a dark-topped octagon pedestal from `foot` to `top`. k undoes a later part scale."""
    r = SIZE_W[size] / 2 * 1.05 / k
    ring = lambda zz, m: [(x + r * m * math.cos(math.pi / 8 + i * math.pi / 4), y + r * m * math.sin(math.pi / 8 + i * math.pi / 4), zz)
                          for i in range(8)]
    loft(bm, color, [ring(foot, 1.12), ring(top - 0.35, 1.12), ring(top, 0.98)], cap1=GREEN)


# ── hull: the citadel body between the piers and the drives ──────────────────
def hull(bm, color):
    body(bm, color, [(3.6, 3.6, -2.2, 1.6), (0.3, 11.0, -4.0, 4.0), (-17, 11.0, -4.0, 4.0), (-19, 10.0, -4.4, 4.0),
                     (-24.3, 8.6, -3.6, 3.4)])
    # stepped deck plates
    for s in (1, -1):
        plate(bm, color, [(s * 4.4, 0.2), (s * 8.8, 0.2), (s * 10.4, -2), (s * 10.4, -7.5), (s * 4.4, -7.5)], 3.6, 4.7)
        plate(bm, color, [(s * 5.6, -7.0), (s * 10.7, -7.0), (s * 10.7, -15.5), (s * 8.6, -17), (s * 5.6, -17)], 3.6, 5.2)
        plate(bm, color, [(s * 5.0, -16.4), (s * 10.2, -16.4), (s * 9.4, -23.4), (s * 5.0, -23.4)], 3.4, 4.6)
        # deck edge spikes, seen from above
        for y, l in ((-8.4, 3.0), (-11.4, 3.6), (-14.4, 3.0)):
            spike(bm, color, (s * 10.3, y, 4.4), (s * (10.3 + l * .8), y + l * .55, 6.0), 0.6)
        # hoses from the deck to the drive nacelles
        for y, r in ((-20.5, .45),):
            pipe(bm, color, [(s * 8.6, y, 4.4), (s * 10.6, y, 6.4), (s * 13.8, y, 5.8), (s * 15.2, y, 2.6)], r)
    # centre spine plate ahead of the tower
    plate(bm, color, [(-3.4, 2.6), (3.4, 2.6), (4.8, -1.0), (4.8, -7.0), (-4.8, -7.0), (-4.8, -1.0)], 1.0, 4.9)
    for x in (-1.8, 0, 1.8):
        box(bm, color, x - 0.45, x + 0.45, -5.2, -1.2, 4.6, 5.25, GREEN)
    for s in (1, -1):    # pier circuit: from the foot of the mast, along the spine, 45 degrees out to the pier
        trace(bm, color, [(s * x / 1.08, y) for x, y in ((2.53, -4.5), (2.53, -3.4), (5.8, -0.13), (5.8, 0.3))])
        # nacelle circuit: from the mast side out to the cable that crosses the gap
        trace(bm, color, [(s * 7.3 / 1.08, -16.0), (s * 11.2 / 1.08, -16.0)])
    for s in (1, -1):
        barbette(bm, color, s * 8.8 / 1.08, -3.6, 5.6, 4.0, "large", 1.04)
        barbette(bm, color, s * 9.8 / 1.08, -20.2, 7.0, 3.8, "medium", 1.04)


# ── tower ────────────────────────────────────────────────────────────────────
def tower(bm, color):
    """A blind machine mast: a plinth, braced legs round a coil trunk, an armoured head with one great eye."""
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
    # the eye: a socket tipped 45 degrees up and forward, one great lens and six small ones in an even ring
    out = Vector((0, 1, 1)).normalized()
    centre, up = Vector((0, -8.0, 15.0)), Vector((0, -1, 1)).normalized()
    u, w = frame_of(out)
    loft(bm, color, [[centre + out * t + (u * math.cos(2 * math.pi * (i + .5) / 12) + w * math.sin(2 * math.pi * (i + .5) / 12)) * rr
                      for i in range(12)] for t, rr in ((-1.4, 3.1), (0.45, 3.0), (0.65, 2.6))], GREEN)
    face = centre + out * 0.8
    lens(bm, color, face, out, 0.9, 10)
    for i in range(6):
        a = math.pi / 6 + i * math.pi / 3
        lens(bm, color, face + Vector((math.cos(a), 0, 0)) * 2.05 + up * math.sin(a) * 2.05, out, 0.24, 6)
    # both circuits start under the eye: a conduit down to the plinth, then 45 degrees round the plinth
    for s in (1, -1):
        conduit = [(s * 2.2, -7.5, 13.2), (s * 2.2, -6.6, 12.2), (s * 2.2, -6.6, 6.9), (s * 2.2, -5.7, 5.9)]
        pipe(bm, color, conduit, 0.4, GREEN)
        glow(bm, color, [(x, y + .45, z) for x, y, z in conduit] + [(s * 2.2, -5.45, 4.6)])
        glow(bm, color, [(s * 2.2, -5.5, 5.3), (s * 3.05, -5.5, 5.3), (s * 6.7, -9.15, 5.3), (s * 6.7, -15.5, 5.3)])
        # raked horns
        spike(bm, color, (s * 3.4, -9.4, 14.8), (s * 6.2, -5.6, 18.0), 0.7)
        spike(bm, color, (s * 3.4, -13.6, 14.6), (s * 6.0, -15.6, 18.2), 0.6)
        spike(bm, color, (s * 4.0, -18.8, 5.6), (s * 5.8, -22.6, 7.2), 0.7)
        # cables from the head down to the deck
        pipe(bm, color, [(s * 1.9, -14.6, 12.8), (s * 3.6, -15.4, 11.4), (s * 4.2, -15.6, 8.6), (s * 4.4, -15.6, 6.4)], 0.45, GREEN)
        # antennas, a matched pair
        spike(bm, color, (s * 1.4, -13.0, 15.6), (s * 1.4, -13.0, 20.4), 0.3)
    spike(bm, color, (0, -13.4, 15.6), (0, -13.4, 22.6), 0.36)
    box(bm, color, -1.7, 1.7, -13.6, -13.2, 18.2, 18.6)
    # capacitor coil stack on the centre line
    for i, z in enumerate((6.5, 7.5)):
        tier(bm, color, [(z, 1.5 - .1 * i, -16.0, -13.8), (z + 0.7, 1.5 - .15 * i, -16.0, -13.8)], GREEN, c=0.6)
    barbette(bm, color, 0, -18.4, 8.5, 5.8, "medium", 1.15)


# ── engine: stern drive block and the two side nacelles ──────────────────────
def engine(bm, color):
    body(bm, color, [(-23.6, 8.6, -3.6, 3.4), (-27, 8.4, -4.2, 4.0), (-32, 7.8, -3.8, 3.6)])
    plate(bm, color, [(-4.6, -24.2), (4.6, -24.2), (5.6, -27), (4.4, -31.4), (-4.4, -31.4), (-5.6, -27)], 3.4, 5.2)
    for x in (-2.4, 0, 2.4):
        box(bm, color, x - 0.6, x + 0.6, -30.4, -25.6, 4.9, 5.7, GREEN)
    for s in (1, -1):
        nozzle(bm, color, cross(3.9, 1.15), s * 4.2, -0.2, -31.0, -38.6)
        # the armoured nacelle box, held off the citadel
        body(bm, color, [(-9.6, 1.8, -2.4, 2.6), (-12.0, 3.0, -3.8, 3.8), (-26, 3.2, -4.0, 4.0), (-28.6, 2.6, -3.4, 3.4)],
             cx=s * 17.4)
        body(bm, color, [(-18.4, 3.5, -4.3, 4.35), (-23.4, 3.6, -4.3, 4.35)], cx=s * 17.4)          # collar plate
        for y in (-13.0, -25.0):                                                                    # pylons
            beam(bm, color, (s * 9.0, y, 1.0), (s * 15.2, y, 1.0), 1.1, GREEN)
        for y, z, rad in ((-19.5, 2.6, .9), (-22.5, -0.4, .65)):                                   # thick cables
            pipe(bm, color, [(s * 10.6, y + 1.5, z), (s * 11.9, y + .4, z + 1.5), (s * 14.2, y - 1.0, z + 1.5),
                             (s * 15.6, y - 2.0, z)], rad)
        run = [(s * 10.2, -16.0, 3.6), (s * 11.8, -16.0, 5.4), (s * 15.6, -16.0, 6.0), (s * 17.8, -16.0, 6.1)]
        pipe(bm, color, run, 0.7, GREEN)                       # the circuit cable over the gap
        glow(bm, color, [(x, y, z + 0.72) for x, y, z in run])
        pipe(bm, color, [(s * 9.6, -3.0, 2.0), (s * 13.6, -4.6, 3.6), (s * 16.6, -7.6, 2.8), (s * 17.2, -10.4, 1.2)], 0.75)
        pipe(bm, color, [(s * 10.0, -4.0, -1.6), (s * 13.4, -6.0, -2.6), (s * 15.8, -10.0, -1.4), (s * 16.8, -12.0, -1.0)], 0.6)
        lens(bm, color, (s * 17.4, -9.6, 0.2), (0, 1, 0), NODE)          # nacelle front node
        nozzle(bm, color, diamond(2.7, 2.7), s * 16.0, 5.0, -13.6, -40.0, .6)                             # upper long diamond
        nozzle(bm, color, slit(1.25, 4.0), s * 18.4, -0.6, -27.0, -39.0)                                  # lower drive slit
        # long blade over the drum, pointed aft
        plate(bm, color, [(s * 17.0, -15), (s * 20.0, -18), (s * 20.2, -33), (s * 18.8, -43), (s * 17.8, -34), (s * 17.0, -30)],
              3.4, 6.4, RED, 0.7)
        glow(bm, color, [(s * x / 1.08, y, 6.45) for x, y in ((19.2, -16.0), (20.8, -17.6), (20.8, -34.5))])
        lens(bm, color, (s * 20.8 / 1.08, -35.4, 6.3), (0, 0, 1), NODE)
        plate(bm, color, [(s * 18.0, -9.8), (s * 19.8, -11.6), (s * 19.8, -14.4), (s * 15.0, -14.4), (s * 15.0, -9.8)], 3.0, 4.4)
        barbette(bm, color, s * 17.4, -11.2, 5.6, 3.6, "medium", 1.04)
        # serrations on the outer flank
        for y, l in ((-12.6, 3.0), (-15.8, 3.6), (-25.6, 3.4)):
            spike(bm, color, (s * 20.2, y, 1.8), (s * (19.1 + l), y - l * .5, 2.4), 0.8)
        pipe(bm, color, [(s * 6.0, -30.6, 3.4), (s * 7.4, -33.0, 4.8), (s * 11.0, -32, 4.8), (s * 15.0, -30, 4.6)], 0.55)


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
    barbette(bm, color, PX, 1.5, 4.55, 3.6, "small")
    lens(bm, color, (PX + 4.5, 1.2, 0.6), (1, 0, 0), NODE)                   # pier root node
    # upper jaw: armoured blade that leans in toward the gap
    def jaw(st, col=RED):
        loft(bm, color, [octa(jy(y), w * 1.12, lo, hi, cx) for y, w, lo, hi, cx in st], col)
    jaw([(25.6, 3.9, 0.2, 4.0, PX), (32, 3.6, 0.6, 4.0, PX - .1), (38, 2.4, 0.9, 3.0, PX - .7), (47, 0.12, 1.2, 1.5, PX - 2.0)])
    jaw([(25.0, 4.25, 1.6, 4.55, PX), (31.0, 3.95, 1.8, 4.5, PX - .05)])          # overlapping armour caps
    jaw([(30.0, 3.7, 2.0, 5.0, PX - .1), (36.0, 2.9, 1.8, 4.1, PX - .5)])
    jaw([(35.0, 2.2, 1.7, 3.8, PX - .5), (40.5, 1.3, 1.5, 2.9, PX - 1.0)])
    for y, w, hi, cx in ((25.0, 4.25, 4.55, PX), (30.0, 3.7, 5.0, PX - .1), (35.0, 2.2, 3.8, PX - .5)):   # red lips of the caps
        jaw([(y - .15, w + .08, 2.0, hi + .08, cx), (y + .9, w + .04, 2.0, hi + .08, cx - .02)], GREEN)
    # pier circuit: collar, inner top chord, over the jaw, one 45 degree turn to the tip node
    inner, top = PX - 3.2, 3.15 + 0.55
    trace(bm, color, [(inner, -0.4), (inner, 2.7)])
    glow(bm, color, [(inner, 2.7, 4.18), (inner, 3.2, top), (inner, 29.6, top)])
    trace(bm, color, [(inner, 29.8), (inner, 34.0), (inner + 1.4, 35.4), (inner + 1.4, 37.0)])
    tree = BVHTree.FromBMesh(bm)
    at, normal, _i, _d = tree.ray_cast(Vector((inner + 1.4, 37.8, 60)), Vector((0, 0, -1)))
    lens(bm, color, at, normal, NODE)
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
    # spikes on the outer shoulder of the jaw, raked out and low under the gun sweep
    for y, x, z in ((28.0, PX + 3.0, 3.8), (33.0, PX + 2.4, 3.8), (37.0, PX + 1.6, 3.0)):
        spike(bm, color, (x, jy(y), z), (x + 2.6, jy(y) + 1.8, z + 1.9), 0.6)
    # outer flank spikes on the girder frames
    for y in FRAME_Y:
        spike(bm, color, (PX + 4.1, y, 1.4), (PX + 7.0, y + 2.2, 2.6), 0.65)
    barbette(bm, color, PX, 32.0, 6.3, 3.6, "medium")
    # casemate for the fixed gun: an armoured wedge on the jaw, two dark straps and a port collar round the barrel
    loft(bm, color, [octa(y, w, lo, hi, PX) for y, w, lo, hi in ((34.8, 0.7, 2.6, 3.6), (36.4, 1.45, 1.8, 4.7), (40.1, 1.35, 2.1, 4.6))])
    for y in (37.0, 38.8):
        loft(bm, color, [octa(yy, 1.62, 1.9, 4.9, PX) for yy in (y, y + 0.6)], GREEN)
    ycyl(bm, color, PX, 3.45, [(39.6, 1.15), (40.5, 1.15), (40.5, 0.75), (40.0, 0.7)], 8, lambda s, i: GREEN, cap1=GREEN)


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


def mesh_of(name, bm, seat=(0, 0, 0), mirror=False, crease=31):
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
        e.smooth = e.calc_face_angle() < math.radians(crease)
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
    """Angular gun house: dark base ring, a pointed-back wedge, a mantlet block round the guns, two swept side
    blades and one red camera on the roof with a glow spine behind it."""
    h = SIZE_W[size] / 2
    bm, color = new_bm()
    ring = lambda z, r: [(r * h * math.cos(math.pi / 8 + i * math.pi / 4), r * h * math.sin(math.pi / 8 + i * math.pi / 4), z * h)
                         for i in range(8)]
    loft(bm, color, [ring(0, 1.02), ring(.16, 1.02), ring(.26, .9)], GREEN)
    plan = [(.72, .56), (.98, .05), (.82, -.66), (.34, -1.04), (-.34, -1.04), (-.82, -.66), (-.98, .05), (-.72, .56)]
    loft(bm, color, [[(x * k * h, (y * k + dy) * h, z * h) for x, y in plan]
                     for z, k, dy in ((.22, .94, 0), (.62, 1.0, 0), (1.0, .66, -.08))])
    w = (GUN_X + .25 if GUNS[size] == 2 else .4) * h          # mantlet half width
    loft(bm, color, [[(x, y * h, z * h) for x, z in ((-w, lo), (w, lo), (w, hi), (-w, hi))]
                     for y, lo, hi in ((.4, .22, .96), (.7, .24, .9), (.84, .32, .8))], GREEN)
    for s in (1, -1):    # serrated cheek blades, swept aft
        for y, l in ((.05, .55), (-.42, .45)):
            spike(bm, color, (s * .84 * h, y * h, .58 * h), (s * (.86 + l) * h, (y - l) * h, .66 * h), .17 * h)
    # the camera: centre of the roof front, looking forward and up; a glow spine runs aft from it
    lens(bm, color, (0, .34 * h, 1.02 * h), (0, .6, 1), .13 * h, 6)
    glow(bm, color, [(0, .12 * h, 1.0 * h + .04), (0, -.62 * h, 1.0 * h + .04)], .05 * h)
    return mesh_of("turret_" + size, bm, crease=18)     # hard facets: an angular house, not a dome


TURRETS = {s: turret_mesh(s) for s in SIZE_W}


def gun_ids(mid, size):
    return [mid, mid + "_b"][:GUNS[size]]


def top_z(part_ob, x, y):
    tree = BVHTree.FromPolygons([v.co for v in part_ob.data.vertices], [p.vertices for p in part_ob.data.polygons])
    return tree.ray_cast(Vector((x, y, 60)), Vector((0, 0, -1)))[0].z


# part -> mounts (id with {s} for l/r, kind, size, x, y, z, yaw degrees), ship coordinates of the right side
MOUNTS = {
    "hull": [("hull_full_1", "turret", "large", -8.8, -3.6, 0, 50), ("hull_full_2", "turret", "large", 8.8, -3.6, 0, -50),
             ("hull_partial_1", "turret", "medium", -9.8, -20.2, 0, 90), ("hull_partial_2", "turret", "medium", 9.8, -20.2, 0, -90)],
    "tower": [("tower_full", "turret", "medium", 0, -19.36, 0, 180)],
    "engine": [("engine_partial_1", "turret", "medium", -18.8, -11.2, 0, 20), ("engine_partial_2", "turret", "medium", 18.8, -11.2, 0, -20)],
    "pier": [("pier_{s}_full", "turret", "medium", PX, 32.0, 0, 0), ("pier_{s}_fixed", "socket", "medium", PX, 40.2, 3.45, 0),
             ("pier_{s}_partial", "turret", "small", PX, 1.5, 0, -20)],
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
                for gid, gx in zip(gun_ids(mid, size), (-GUN_X * h, GUN_X * h) if GUNS[size] == 2 else (0,)):
                    link(f"HardpointEmpty_{gid}_{omf(size)}__{name}", None, t, (gx, GUN_Y * h, GUN_Z * h))
            else:
                link(f"HardpointEmpty_{mid}_{omf(size)}__{name}", None, ob, (x, y, z))
os.makedirs(DIR, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=DIR + "kit.blend")


# ── ship.tres ────────────────────────────────────────────────────────────────
def slot(name, categories):
    return {"id": name, "categories": categories.split()}


def stat(part, hp, mass, power, price, slots=None, **extra):
    out = {"kind": "blackwall", "tier": 1, "hp": hp, "mass": mass, "power_draw": power, "price": price, **extra}
    if slots:
        out["module_slots"] = slots
    mounts = MOUNTS[part[:4] if part.startswith("pier") else part]
    out["hardpoints"] = {g: m[2] for m in mounts
                         for g in (gun_ids(m[0].format(s=part[5:6].lower()), m[2]) if m[1] == "turret" else [m[0].format(s=part[5:6].lower())])}
    return out


stats = {
    "hull_A01": stat("hull", 900, 3200, 14, 68000,
                     [slot("hull_shield", "shield"), slot("hull_shield_2", "shield"), slot("hull_cargo", "cargo")],
                     power_capacity=60),
    "tower_A01": stat("tower", 220, 600, 8, 22000, [slot("tower_sensor", "sensor jammer_medium jammer_large"), slot("tower_utility", "utility")],
                      power_regen=10),
    "engine_A01": stat("engine", 450, 2000, 26, 42000, [slot("engine_boost", "boost"), slot("engine_utility", "utility")],
                       thruster_force=180000, max_torque=30000),
    "pier_L_A01": stat("pier_L_A01", 260, 800, 4, 18000, [slot("pier_utility", "utility")]),
    "pier_R_A01": stat("pier_R_A01", 260, 800, 4, 18000),
}
mount_ids = [w for s in stats.values() for w in s["hardpoints"]]
sizes = {w: size for s in stats.values() for w, size in s["hardpoints"].items()}
WEAPON = {"large": "autocannon-large", "medium": "autocannon-medium", "small": "autocannon-small"}
total = sum(s["power_draw"] for s in stats.values()) + 6 * len(mount_ids) + 8
assert total <= 240, total

# turret id (without the gun suffix) -> arc in degrees, from the clip check; 360 = full turret
ARCS = {"hull_full_1": 260, "hull_full_2": 260, "hull_partial_1": 240, "hull_partial_2": 240, "tower_full": 210,
        "engine_partial_1": 270, "engine_partial_2": 270, "pier_l_full": 360, "pier_r_full": 360,
        "pier_l_partial": 230, "pier_r_partial": 230}
turret_of = {w: w[:-2] if w.endswith("_b") else w for w in mount_ids}
types = {w: "fixed" if t not in ARCS else "full_turret" if ARCS[t] == 360 else "partial_turret" for w, t in turret_of.items()}
ids = ["A01"]
data = {
    "base_stats": {"cargo_volume": 400, "hp": 600, "mass": 4000, "max_speed": 160, "linear_drag": 0.6,
                   "angular_drag": 3, "steering_brake": 0.5, "alignment_drag_base": 0.3, "thruster_force": 420000,
                   "torque_thrust_ratio": 0.28, "gyration_radius": 1.6, "max_torque": 40000, "power_capacity": 500,
                   "power_regen": 80},
    "part_stats": omf_parts(stats),
}
tail = {
    "hardpoint_types": types,
    "turret_arcs": {w: ARCS[t] for w, t in turret_of.items() if t in ARCS},
    "default_loadout": {"weapons": {w: WEAPON[sizes[w]] for w in mount_ids}, "fire_groups": {w: [1] for w in mount_ids},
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

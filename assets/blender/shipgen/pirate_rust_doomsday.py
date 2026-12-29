"""Rust Warlords Doomsday (capital dreadnought). Builds content/ships/rust_doomsday/kit.blend from nothing and writes
ship.tres. Safe to run again.
    Blender -b --python pirate_rust_doomsday.py
Plan: docs/spec/system-shipgen/system-shipgen.md, "Pirate capital ships". One shape and tier (A01) per slot.
Six large forms: plow (huge lopsided V blade on a neck and two braced arms, open behind), deck (EMPTY docking deck,
20 x 30 m clear, entrance in the starboard wall, flush marks, clamp posts), citadel (starboard stern tower, two
stacks), crane (port, lattice), engine (three drums). Actual ships dock here: never model a ship on the deck.
Detail is ordered like a built machine: equal spacing, hull axes, pipes and chains end at fittings. The scrap look
comes from two panel colours on a regular grid.
Frame: +Y forward, +Z up, metres. Port is -X.
Audit exceptions (by intent): every part is a main form plus closed shells set into it, and the centre parts are
not symmetric.
"""
import json, math, os
import bpy, bmesh
from mathutils import Vector
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sizes import omf, omf_parts

DIR = os.path.abspath(os.path.dirname(__file__) + "/../../../content/ships/rust_doomsday") + "/"
RED, GREEN, YELLOW, BLUE = (1, 0, 0, 1), (0, 1, 0, 1), (1, 1, 0, 1), (0, 0, 1, 1)
CORE_FIT_POWER, DEFAULT_EXTRAS, LASER = 240, 8, 6
FLOOR, KEEL, WALL = 0.0, -5.0, 4.0          # deck floor, keel, nominal wall top
BOW_Y, AFT_Y = 22.0, -24.0                  # plow seat, engine seat
CIT = (3.8, -16.5, FLOOR)                   # citadel seat (aft deck, starboard)
CRANE = (-13.0, -7.0, WALL)                 # crane seat (port wall)
UP = Vector((0, 0, 1))


# ── shells: every call adds one closed piece to the part ─────────────────────
def paint(color, faces, col):
    for f in faces:
        for loop in f.loops:
            loop[color] = col


class Part:
    def __init__(self):
        self.bm = bmesh.new()
        self.color = self.bm.loops.layers.color.new("Color")

    def loft(self, rings, col=RED, painter=None, cap0=None, cap1=None):
        """A closed tube through rings of equal size. painter(row, segment) may give a face its own colour."""
        bm, n = self.bm, len(rings[0])
        vs = [[bm.verts.new(p) for p in r] for r in rings]
        faces, seg = [], {}
        for s in range(len(vs) - 1):
            for i in range(n):
                a, b = vs[s], vs[s + 1]
                f = seg[s, i] = bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
                paint(self.color, [f], (painter and painter(s, i)) or col)
                faces.append(f)
        for ring, c in ((vs[0][::-1], cap0), (vs[-1], cap1)):
            f = bm.faces.new(ring)
            paint(self.color, [f], c or col)
            faces.append(f)
        bmesh.ops.recalc_face_normals(bm, faces=faces)
        return seg

    def prism(self, outline, z0, z1, col=RED, top=None, shrink=1.0):
        """Vertical prism from an (x, y) outline; the top is scaled by `shrink` about its centre."""
        cx = sum(p[0] for p in outline) / len(outline)
        cy = sum(p[1] for p in outline) / len(outline)
        return self.loft([[(x, y, z0) for x, y in outline],
                          [(cx + (x - cx) * shrink, cy + (y - cy) * shrink, z1) for x, y in outline]], col, cap1=top or col)

    def beam(self, a, b, w, h=None, col=RED, w1=None):
        """A square bar from a to b; w1 = width at b."""
        a, b = Vector(a), Vector(b)
        d = (b - a).normalized()
        u = d.cross(UP if abs(d.z) < 0.95 else Vector((1, 0, 0))).normalized()
        v = u.cross(d)
        h = h or w
        rings = []
        for p, k in ((a, 1.0), (b, (w1 / w) if w1 else 1.0)):
            rings.append([p + (u * sx * w + v * sz * h) * 0.5 * k for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
        self.loft(rings, col)

    def nozzle(self, outline, x, z, y0, y1, lip=.55, col=RED):
        """Open engine from y0 aft to y1. outline(grow) -> [(x, z)]. A lip, a dark sunk wall, a blue bottom (the
        engine point)."""
        st = [(y0, 0), (y1 + lip * 3, 0), (y1 + lip * 3, .35), (y1, .35), (y1, -lip), (y1 + .53, -lip - .1)]
        self.loft([[(x + a, y, z + c) for a, c in outline(g)] for y, g in st], col,
                  painter=lambda s, i: GREEN if s == 4 else None, cap1=BLUE)

    def spike(self, base, direction, length, width, col=GREEN, thick=None):
        """A welded blade: a diamond root, one point. The root sits 0.3 m inside the surface."""
        d = Vector(direction).normalized()
        base = Vector(base) - d * 0.3
        u = d.cross(UP if abs(d.z) < 0.95 else Vector((1, 0, 0))).normalized()
        v = u.cross(d)
        t = thick or width * 0.6
        ring = [self.bm.verts.new(base + p) for p in (u * width / 2, v * t / 2, -u * width / 2, -v * t / 2)]
        tip = self.bm.verts.new(base + d * (length + 0.3))
        faces = [self.bm.faces.new((ring[i], ring[(i + 1) % 4], tip)) for i in range(4)]
        faces.append(self.bm.faces.new(ring[::-1]))
        paint(self.color, faces, col)
        bmesh.ops.recalc_face_normals(self.bm, faces=faces)

    def pipe(self, path, r, col=GREEN, n=6, flange=True, mouth=None):
        """A round pipe along a polyline. flange: a thicker collar at the start. mouth: a sunk open end."""
        pts = [Vector(p) for p in path]
        dirs = [(b - a).normalized() for a, b in zip(pts, pts[1:])]
        u = dirs[0].cross(UP if abs(dirs[0].z) < 0.95 else Vector((1, 0, 0))).normalized()
        rings = []

        def ring(p, d, rad):
            nonlocal u
            u = (u - d * u.dot(d)).normalized()
            v = d.cross(u)
            return [p + (u * math.cos(2 * math.pi * i / n) + v * math.sin(2 * math.pi * i / n)) * rad for i in range(n)]

        for i, p in enumerate(pts):
            d = dirs[0] if i == 0 else dirs[-1] if i == len(pts) - 1 else (dirs[i - 1] + dirs[i]).normalized()
            rings.append(ring(p, d, r))
        if flange:
            rings = [ring(pts[0], dirs[0], r * 1.35), ring(pts[0] + dirs[0] * 0.5, dirs[0], r * 1.35),
                     ring(pts[0] + dirs[0] * 0.5, dirs[0], r)] + rings[1:]
        cap1 = col
        if mouth:
            end, d = pts[-1], dirs[-1]
            rings += [ring(end, d, r * 1.3), ring(end + d * 0.7, d, r * 1.3), ring(end + d * 0.7, d, r * 0.85),
                      ring(end - d * 0.5, d, r * 0.7)]
            cap1 = mouth
        self.loft(rings, col, cap1=cap1)

    def chain(self, a, b, sag, link=1.3, col=GREEN):
        """A hanging chain of chunky links, every second link turned 90 degrees."""
        a, b = Vector(a), Vector(b)

        def at(t):
            return a.lerp(b, t) - UP * sag * 4 * t * (1 - t)

        length = sum((at((i + 1) / 20) - at(i / 20)).length for i in range(20))
        count = max(2, round(length / (link * 0.72)))
        for k in range(count):
            p, q = at(k / count), at((k + 1) / count)
            d = (q - p).normalized()
            side = d.cross(UP if abs(d.z) < 0.95 else Vector((1, 0, 0))).normalized()
            u = (side if k % 2 else side.cross(d)).normalized()
            w = d.cross(u)
            c, hl, hw, s = (p + q) / 2, link * 0.5, link * 0.33, link * 0.11
            outline = [(-hl, -hw), (hl, -hw), (hl, hw), (-hl, hw)]
            rings = [[c + d * (x * fx) + u * (y * fy) + w * z for x, y in outline]
                     for fx, fy, z in ((1, 1, -s), (1, 1, s), (.55, .35, s), (.55, .35, -s))]
            bm = self.bm
            vs = [[bm.verts.new(p_) for p_ in r] for r in rings]
            faces = [bm.faces.new((vs[j][i], vs[j][(i + 1) % 4], vs[(j + 1) % 4][(i + 1) % 4], vs[(j + 1) % 4][i]))
                     for j in range(4) for i in range(4)]
            paint(self.color, faces, col)
            bmesh.ops.recalc_face_normals(bm, faces=faces)

    def box(self, x0, x1, y0, y1, z0, z1, col=RED, top=None, shrink=1.0):
        self.prism([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], z0, z1, col, top, shrink)

    def pad(self, x, y, z, half, z0=None):
        """The round foundation under a turret: a drum from z0 with a top flange; its top is at z."""
        z0 = z - .7 if z0 is None else z0
        st = [(z0, half * .9), (z - .35, half * .9), (z - .35, half), (z, half)]
        self.loft([[(x + r * math.cos(2 * math.pi * (i + .5) / 10), y + r * math.sin(2 * math.pi * (i + .5) / 10), h)
                    for i in range(10)] for h, r in st], RED, painter=lambda s, i: GREEN if s == 2 else None)

    def sleeve(self, x, z, y0, y1, r, col=GREEN):
        """The collar a barrel comes out of: a round tube along +Y with a dark sunk face."""
        st = [(y0, r), (y1, r * 1.1), (y1, r * .8), (y1 - .2, r * .7)]
        self.loft([[(x + q * math.cos(2 * math.pi * i / 8), y, z - q * math.sin(2 * math.pi * i / 8))
                    for i in range(8)] for y, q in st], col, cap1=GREEN)

    def casemate(self, x, yf, z, z0):
        """A welded gun port for one fixed medium cannon: front face at yf, barrel height z, floor z0."""
        def ring(y, w, top):
            return [(x + a, y, b) for a, b in ((-w, z0), (w, z0), (w, top - .5), (w - .5, top), (-w + .5, top),
                                               (-w, top - .5))]
        self.loft([ring(yf - 2.8, 1.0, z + .5), ring(yf - 1.9, 1.35, z + 1.1), ring(yf - .1, 1.35, z + 1.0)])
        self.box(x - 1.55, x + 1.55, yf - .4, yf, z0, z - .7, GREEN)         # sill and brow of the port
        self.box(x - 1.55, x + 1.55, yf - .4, yf + .1, z + .72, z + 1.15, GREEN)
        for d in (-1, 1):                                                  # bent cheek plates and jambs
            self.box(*sorted((x + d * 1.0, x + d * 1.55)), yf - .35, yf + .05, z - .8, z + .8, GREEN)
            self.box(*sorted((x + d * 1.25, x + d * 1.55)), yf - 2.0, yf - 1.2, z - .9, z + .45, GREEN)
        self.box(x - 1.0, x + 1.0, yf - 1.6, yf - 1.1, z + .9, z + 1.25, GREEN)   # roof weld strap
        self.sleeve(x, z, yf - .2, yf + .6, .72)


# ── hull: an empty docking deck, open to starboard ──────────────────────────
INNER, OUTER = 11.4, 14.6
GATE = (-4.0, 14.0)                 # the starboard entrance
RIBS = [-22.0 + 5.2 * i for i in range(9)]


def octa_ring(p, x, y, stations, n=10, col=RED, cap=None, painter=None):
    """A round upright solid: stations = (z, radius)."""
    p.loft([[(x + r * math.cos(2 * math.pi * (i + .5) / n), y + r * math.sin(2 * math.pi * (i + .5) / n), z)
             for i in range(n)] for z, r in stations], col, painter, cap1=cap or col)


def hull():
    p = Part()
    g0, g1 = GATE
    # (y, port top, starboard top): straight walls, height steps only
    st = [(-24, 4.0, 5.0), (g0, 4.0, 5.0), (g0 + .5, 4.0, .35), (g1 - .5, 4.0, .35), (g1, 4.0, 4.0),
          (15, 4.0, 4.0), (15.5, 3.0, 4.0), (22, 3.0, 4.0)]

    def ring(y, lt, rt):
        return [(x, y, z) for x, z in ((0, FLOOR), (INNER, FLOOR), (INNER, rt), (OUTER, rt), (OUTER, -2.0),
                                       (OUTER - 4.0, KEEL), (-OUTER + 4.0, KEEL), (-OUTER, -2.0), (-OUTER, lt),
                                       (-INNER, lt), (-INNER, FLOOR))]

    p.loft([ring(*r) for r in st],          # the entrance sill is floor metal, so the gap reads from above
           painter=lambda s, i: GREEN if i in (0, 10) or (s == 2 and i in (1, 2)) else None)

    def top(side, y):
        if side < 0:
            return 4.0 if y < 15 else 3.0
        return 5.0 if y < g0 else 4.0

    for side in (-1, 1):
        def open_at(y):
            return side > 0 and g0 - .8 < y < g1 + .8
        # ribs at equal spacing, a spike row between them, panels in a two-colour grid
        for k, y in enumerate(RIBS):
            if not open_at(y):
                z = top(side, y)
                p.box(*sorted((side * (OUTER - .2), side * (OUTER + .7))), y - .5, y + .5, -2.2, z + .35, RED)
        for k, (a, b) in enumerate(zip(RIBS, RIBS[1:])):
            y = (a + b) / 2
            if open_at(a) or open_at(b):
                continue
            z = min(top(side, a), top(side, b))
            for j, (z0, z1) in enumerate(((-1.7, .7), (1.0, z - .4))):
                col = GREEN if (k + 2 * j + (side > 0)) % 3 == 0 else RED
                p.box(*sorted((side * (OUTER - .1), side * (OUTER + .25 + .1 * j))), a + .8, b - .8, z0, z1, col)
            p.spike((side * OUTER, y, z - .8), (side, 0, .25), 2.8, 1.5, GREEN)
            p.box(*sorted((side * (INNER + .5), side * (OUTER - .5))), a + .9, b - .9, z - .2, z + .2,
                  GREEN if k % 2 else RED)
        # one conduit per side (jointed at the ribs): drums to a bow fitting, clamped at every rib
        x = side * (OUTER + .15)
        p.pipe([(x, y, -2.7) for y in (-24.2, *RIBS[1:-1], 19.6)], .55, RED, 6, False)
        for y in RIBS:
            p.box(x - .8, x + .8, y - .35, y + .35, -3.5, -1.9, GREEN)
        p.box(x - 1.0, x + 1.0, 19.2, 21.2, -3.7, -1.6, RED)

    # flush landing marks: a 20 x 30 m box, a centre cross, lamps at the entrance
    def mark(x0, x1, y0, y1, col=RED):
        p.box(x0, x1, y0, y1, -.3, .1, col)

    for x in (-9.6, 9.6):
        for i in range(7):
            mark(x - .3, x + .3, -9.0 + 4.5 * i, -6.0 + 4.5 * i)
    for y in (-9.6, 21.0):
        for i in range(4):
            mark(-8.6 + 4.6 * i, -5.2 + 4.6 * i, y - .3, y + .3)
    for x0, x1, y0, y1 in ((-4.5, -1.2, 4.6, 5.4), (1.2, 4.5, 4.6, 5.4), (-.4, .4, 6.2, 9.5), (-.4, .4, .5, 3.8),
                           (-.7, .7, 4.3, 5.7)):
        mark(x0, x1, y0, y1)
    for i in range(8):
        p.box(13.5, 14.3, g0 + 1.0 + 2.2 * i, g0 + 1.8 + 2.2 * i, 0, .55, YELLOW)
    for y in (1.0, 5.0, 9.0):               # chevrons: fly in here
        for d in (-1, 1):
            p.beam((10.0, y, .15), (12.6, y + d * 1.7, .3), .6, .4, RED)

    # clamp posts on the deck edges: a foot, a post, a jaw pointing inward
    for x, y in [(-10.8, y) for y in (-2.0, 6.0, 16.0)] + [(10.8, y) for y in (-4.8, 14.8, 19.6)]:
        d = -1 if x > 0 else 1
        p.box(x - .55, x + .55, y - .9, y + .9, -.2, .7, GREEN)
        p.box(x - .35, x + .35, y - .45, y + .45, .5, 3.0, RED)
        p.beam((x - d * .2, y, 2.7), (x + d * 1.0, y, 2.7), .8, .7, GREEN, .5)

    # entrance jambs
    for y in (g0 - .4, g1 + .4):
        p.box(INNER - .3, OUTER + .9, y - .8, y + .8, -2.4, 5.8, GREEN)
        p.box(INNER + .4, OUTER, y - .55, y + .55, 5.6, 6.6, YELLOW, RED)
        p.spike((OUTER + .9, y, 3.6), (1, 0, .2), 4.0, 2.0, GREEN)

    p.pad(-13.2, 11.0, 4.7, 3.2, 3.9)
    p.pad(13.0, -8.0, 7.6, 2.2, 4.9)
    p.casemate(-13.0, 22.1, 4.6, 2.8)     # bow gun ports on the wall ends
    p.casemate(13.0, 22.1, 5.3, 3.8)
    return p


# ── plow (origin on the hull front) ──────────────────────────────────────────
PLOW_GUNS = ((-8.4, 14.1), (5.4, 16.35))     # on crest spike stations
TIP_L, APEX, TIP_R = Vector((-23.0, 2.0)), Vector((0.0, 21.0)), Vector((17.5, 6.0))
def plow():
    p = Part()
    nl, nr = [Vector((-(b - a).y, (b - a).x)).normalized() for a, b in ((TIP_L, APEX), (APEX, TIP_R))]
    mid = (nl + nr).normalized()
    mitre = 1.0 / mid.dot(nl)

    def along(a, b, t, n, top):
        return (a.lerp(b, t), n, 1.0, top)

    st = [along(TIP_L, APEX, 0, nl, 3.6), along(TIP_L, APEX, .47, nl, 3.6), along(TIP_L, APEX, .49, nl, 5.2),
          (APEX, mid, mitre, 5.2), along(APEX, TIP_R, .5, nr, 5.2), along(APEX, TIP_R, .53, nr, 3.6),
          along(APEX, TIP_R, 1, nr, 3.6)]

    def section(c, n, k, top):
        return [(c.x + n.x * o * k, c.y + n.y * o * k, z)
                for o, z in ((-1.8, -4.4), (-1.8, top), (.6, top), (2.0, .8), (5.0, -2.8), (1.0, -5.0))]

    p.loft([section(*r) for r in st], painter=lambda s, i: GREEN if i in (3, 4) else None)

    for a, b, n, ts, count in ((TIP_L, APEX, nl, (.16, .46, .76), 7), (APEX, TIP_R, nr, (.2, .52, .84), 5)):
        side = Vector((n.y, -n.x))
        u = (b - a).normalized()

        def q(c, o, w, z):
            v = c + n * o + side * w
            return (v.x, v.y, z)

        for t in ts:          # teeth, each with a bolted socket
            c = a.lerp(b, t)
            p.loft([[q(c, o, w, z0), q(c, o, -w, z0), q(c, o, -w, z1), q(c, o, w, z1)]
                    for o, w, z0, z1 in ((3.0, 2.3, -3.8, -.6), (9.8, .4, -2.5, -1.8))], GREEN)
            p.beam(q(c, .9, 0, .9), q(c, 3.8, 0, -1.3), 3.4, 1.0, RED)
        length = (b - a).length
        for i in range(count):
            t = (i + .7) / (count + .4)
            c = a.lerp(b, t)
            top = 5.2 if (t > .49 if a == TIP_L else t < .5) else 3.6
            # an even spike row on the crest, an even rib row and panel grid on the back face
            if i not in ((5, 6) if a == TIP_L else (1, 0)):   # gun port and turret foundation stations
                p.spike(q(c, .1, 0, top - .1), (n.x * .5, n.y * .5, 1), 2.6, 1.3, GREEN)
            p.beam(q(c, -2.1, 0, -4.2), q(c, -2.1, 0, top + .25), .9, .9, RED)
            if i < count - 1:
                d = c + u * (length / (count + .4) / 2)
                half = length / (count + .4) / 2 - .9
                p.beam((*(d - n * 1.9 - u * half), 1.2), (*(d - n * 1.9 + u * half), 1.2), .5, 2.4,
                       GREEN if i % 3 == 1 else RED)
                p.beam((*(d - n * 1.9 - u * half), -2.2), (*(d - n * 1.9 + u * half), -2.2), .5, 2.4,
                       GREEN if i % 3 == 0 else RED)

    # the neck and two braced arms: the blade is one machine with the hull
    p.box(-4.0, 4.0, -.6, 20.0, -4.8, -2.0)
    for x, end in ((-12.6, 10.6), (12.6, 10.2)):
        p.box(x - 1.8, x + 1.8, -.8, end, -3.4, 1.6)
        p.box(x - 2.2, x + 2.2, -.8, 1.4, -3.8, 2.2, GREEN)
        p.box(x - 2.2, x + 2.2, end - 3.0, end - 1.4, -3.8, 2.4, GREEN)
        d = 1 if x > 0 else -1
        for y in (2.6, 6.6):
            p.box(*sorted((d * 3.6, d * 11.0)), y - .7, y + .7, -4.0, -2.4, GREEN)
        p.beam((d * 3.6, 9.0, -1.2), (d * 11.2, .6, .2), 1.1, 1.1, RED)
        # winch on the arm, chain up to an anchor on the blade
        p.pipe([(x - 1.3, 3.8, 2.3), (x + 1.3, 3.8, 2.3)], .9, GREEN, 6, False)
        for e in (-1.5, 1.5):
            p.box(x + e - .3, x + e + .3, 3.0, 4.6, 1.4, 2.8)
        a, b, n, t = (TIP_L, APEX, nl, .24) if d < 0 else (APEX, TIP_R, nr, .78)
        c = a.lerp(b, t) - n * 2.0
        p.box(c.x - .9, c.x + .9, c.y - .9, c.y + .9, 2.0, 4.2, GREEN)
        p.chain((x, 4.4, 2.8), (c.x, c.y, 3.4), 1.0, 1.7)
    for y in (3.0, 8.0, 13.0):
        p.box(-4.3, 4.3, y - .4, y + .4, -5.0, -1.6, GREEN)
    for x in (-2.2, 2.2):
        p.pipe([(x, -.6, -1.6), (x, 17.6, -1.6)], .6, RED, 6, True)
    p.pad(0, 19.4, 6.3, 3.2, 5.3)
    p.box(-2.2, 2.2, 17.4, 20.6, -2.2, 5.6)
    for x, y in PLOW_GUNS:
        p.casemate(x, y + 1.3, 6.3, 4.4)
    return p


# ── citadel (origin on the aft deck) ─────────────────────────────────────────
def citadel():
    p = Part()
    # three tiers: (x0, x1, y0, y1, z0, z1)
    tiers = ((-6.4, 6.4, -6.0, 6.0, -.4, 8.0), (-2.8, 6.2, -5.6, 2.8, 7.8, 14.0), (-1.8, 5.6, -4.8, 2.4, 13.8, 16.6))
    for x0, x1, y0, y1, z0, z1 in tiers:
        p.box(x0, x1, y0, y1, z0, z1)
        p.box(x0 - .5, x1 + .5, y0 - .5, y1 + .5, z1 - .7, z1, GREEN if z0 > 5 else RED)
    # lit window rows, evenly spaced on the front and both sides
    for (x0, x1, y0, y1, z0, z1), z, n in zip(tiers, (5.2, 11.4, 14.4), (5, 4, 4)):
        for i in range(n):
            x = x0 + (x1 - x0) * (i + .5) / n
            p.box(x - .55, x + .55, y1 - .2, y1 + .15, z, z + .9, YELLOW)
            y = y0 + (y1 - y0) * (i + .5) / n
            for xs, d in ((x0, -1), (x1, 1)):
                p.box(*sorted((xs - d * .2, xs + d * .15)), y - .55, y + .55, z, z + .9, YELLOW)
    # buttress ribs and a panel grid on the base
    for i, x in enumerate((-6.4, -2.2, 2.2, 6.4)):
        p.box(x - .45, x + .45, 5.8, 6.6, -.4, 7.6, GREEN)
    for y in (-4.0, 0.0, 4.0):
        for xs, d in ((-6.4, -1), (6.4, 1)):
            p.box(*sorted((xs, xs + d * .6)), y - .45, y + .45, -.4, 7.6, GREEN)
    for i, x in enumerate((-4.3, 0.0, 4.3)):
        p.box(x - 1.5, x + 1.5, 5.9, 6.25, .6, 3.8, GREEN if i == 1 else RED)
    for x0, x1, y0, y1, z0, z1 in tiers[:2]:        # spike rows on the ledges' sides
        for i in range(4):
            y = y0 + (y1 - y0) * (i + .5) / 4
            for xs, d in ((x0 - .5, -1), (x1 + .5, 1)):
                p.spike((xs, y, z1 - .35), (d, 0, .35), 1.9, 1.0, GREEN)
    p.box(-3.0, 6.8, -5.8, 3.6, 16.6, 17.6, shrink=.9)
    p.beam((6.0, -5.3, 17.4), (6.0, -5.3, 25.4), .7, .7, GREEN, .35)
    for z, w in ((22.0, 1.8), (23.8, 1.1)):
        p.beam((6.0 - w, -5.3, z), (6.0 + w, -5.3, z), .35, .35, GREEN)
    # two stacks with equal bands
    for x, h in ((-3.0, 19.6), (2.8, 19.0)):
        st = [(4.0, 2.2), (h - 2.2, 2.2), (h - 2.2, 2.8), (h, 2.8), (h, 1.8), (h - 1.4, 1.7)]
        square = x < 0          # uneven stacks: a square box stack and a drum stack
        kw = {"n": 4} if square else {}
        k = 1.25 if square else 1.0     # a 4-gon needs a larger radius to read as wide as the drum
        octa_ring(p, x, -7.0, [(z, r * k) for z, r in st], cap=GREEN, **kw)
        for z in (8.0, 11.0, 14.0):
            octa_ring(p, x, -7.0, [(z, 2.55 * k), (z + .7, 2.55 * k)], col=GREEN, **kw)
    # pipes from the drums to the base of the tower, flanged at both ends
    for x in (-5.0, -3.4, 4.6, 6.0):
        p.pipe([(x, -10.6, 1.2), (x, -8.4, 1.2), (x, -8.4, 4.0), (x, -5.8, 4.0)], .55, GREEN if x in (-3.4, 4.6) else RED)
        p.box(x - .75, x + .75, -11.2, -10.2, .4, 2.0, GREEN)
    p.pad(1.9, 0.2, 19.0, 2.4, 17.4)
    return p


# ── crane (origin on the port wall top) ──────────────────────────────────────
def crane():
    p = Part()
    p.box(-2.6, 2.6, -2.6, 2.6, -.4, 2.0, GREEN, shrink=.9)
    for x in (-1.2, 1.2):           # lattice mast
        for y in (-1.2, 1.2):
            p.beam((x, y, 1.8), (x, y, 13.0), .7, .7, GREEN)
    for k in range(4):
        z0, z1 = 2.0 + 2.6 * k, 4.6 + 2.6 * k
        s = 1 if k % 2 else -1
        for y in (-1.2, 1.2):
            p.beam((-1.2 * s, y, z0), (1.2 * s, y, z1), .4, .4, RED)
        for x in (-1.2, 1.2):
            p.beam((x, -1.2 * s, z0), (x, 1.2 * s, z1), .4, .4, RED)
        p.box(-1.55, 1.55, -1.55, 1.55, z1 - .15, z1 + .15, GREEN)
    root, tip = Vector((0, 0, 12.4)), Vector((-10.0, 15.0, 15.4))      # forward and outboard, never over the deck
    side = (tip - root).cross(UP).normalized()

    def chord(t, s):
        return root.lerp(tip, t) + side * s * (1.7 - .7 * t)

    for s in (-1, 1):
        p.beam(chord(0, s), chord(1, s), .9, .9, GREEN, .7)
    for i in range(8):
        s = 1 if i % 2 else -1
        p.beam(chord(i / 8, s), chord((i + 1) / 8, -s), .5, .5, RED)
        p.beam(chord(i / 8, -1), chord(i / 8, 1), .5, .5, GREEN)
    head, back = Vector((0, 0, 18.0)), Vector((2.6, -4.2, 12.0))
    p.beam((0, 0, 13.0), head, 1.0, 1.0, GREEN, .6)
    p.beam(head, chord(.95, 0), .35, .35, GREEN)
    p.beam(head, back + UP * 1.0, .35, .35, GREEN)
    p.beam((0, 0, 12.2), back, 2.6, 1.0, GREEN)
    p.box(1.0, 4.4, -6.2, -2.8, 11.0, 14.0, RED, GREEN)
    p.pipe([tip - side * 1.4, tip + side * 1.4], .9, GREEN, 6, False)
    end = Vector((tip.x, tip.y, 9.0))
    p.chain(tip - UP * .7, end, 0, 1.6)
    p.box(end.x - 1.1, end.x + 1.1, end.y - 1.1, end.y + 1.1, 7.0, 9.2, RED)
    for a, b in (((0, 0, 7.2), (0, 0, 5.2)), ((-.4, 0, 5.8), (2.4, 0, 5.2)), ((2.0, 0, 5.0), (2.2, 0, 7.4))):
        o = Vector((tip.x, tip.y, 0))
        p.beam(o + Vector(a), o + Vector(b), 1.0, 1.0, GREEN)
    # winch on the base, chain down to an anchor on the wall
    p.pipe([(-1.6, 2.8, 2.0), (1.6, 2.8, 2.0)], 1.0, RED, 6, False)
    for x in (-1.9, 1.9):
        p.box(x - .35, x + .35, 1.8, 3.8, -.2, 2.6, GREEN)
    p.box(-1.0, 1.0, 9.0, 11.0, -.3, .9, GREEN)
    p.chain((0, 3.6, 2.2), (0, 9.6, .8), .2, 1.5)
    return p


# Warlord engine shapes: oil drum, square box, exhaust pipe bundle. An outline is f(grow) -> [(x, z)].
def round_(r, n=12):
    return lambda g: [((r + g) * math.cos(2 * math.pi * (i + .5) / n), (r + g) * math.sin(2 * math.pi * (i + .5) / n))
                      for i in range(n)]


def rect(hw, hh):
    return lambda g: [(hw + g, hh + g), (-hw - g, hh + g), (-hw - g, -hh - g), (hw + g, -hh - g)]


# ── engine (origin on the hull aft end) ──────────────────────────────────────
def engine():
    p = Part()
    p.loft([[(x, y, z) for x, z in ((w, WALL), (w, -2.0), (w - 4.0, KEEL), (-w + 4.0, KEEL), (-w, -2.0), (-w, WALL))]
            for y, w in ((.5, 14.6), (-3.2, 15.2), (-4.4, 14.2))])
    # uneven mixed set: a long square box to port, an oil drum amidships, a bundle of exhaust pipes to starboard
    p.nozzle(rect(3.9, 3.7), -9.4, -.6, -3.6, -15.0, .8)
    p.nozzle(round_(3.9), 0.0, -.6, -3.6, -12.4, .8)
    p.loft([[(9.4 + a, y, -.6 + c) for a, c in rect(3.9, 3.7)(0)] for y in (-3.6, -5.8)], GREEN)     # bundle manifold
    for dx, dz, y1 in ((-1.95, 1.85, -13.0), (1.95, 1.85, -16.0), (-1.95, -1.85, -15.0), (1.95, -1.85, -11.5)):
        p.nozzle(round_(1.6, 8), 9.4 + dx, -.6 + dz, -5.6, y1, .4)
    p.loft([[(9.4 + a, y, -.6 + c) for a, c in rect(3.7, 3.55)(0)] for y in (-8.6, -9.4)], GREEN)    # pipe clamp
    for x in (-9.4, 0.0, 9.4):
        for y in (-5.6, -8.4):          # bands on the box, hoops on the drum
            if x < 9:
                shape = rect(4.25, 4.05) if x < 0 else round_(4.3)
                p.loft([[(x + a, yy, -.6 + c) for a, c in shape(0)] for yy in (y, y - .8)], GREEN)
        for dx in (-1.3, 1.3):          # feed pipes: drum to transom to the tower side
            p.pipe([(x + dx, -7.0, 2.8), (x + dx, -7.0, 5.0), (x + dx, .4, 5.0)], .55, RED if dx < 0 else GREEN)
        p.box(x - 2.2, x + 2.2, -1.0, .8, 3.8, 5.8, RED)
    for i in range(7):                  # armour grid on the transom top, spikes on its aft edge
        x = -12.0 + 4.0 * i
        if abs(abs(x) - 12.0) > 1:
            p.box(x - 1.6, x + 1.6, -3.0, -.2, 3.8, 4.35, GREEN if i % 3 == 0 else RED)
    for x in (-13.6, -4.7, 4.7, 13.6):
        p.spike((x, -4.3, 2.6), (0, -1, .5), 3.0, 1.5, GREEN)
    for d in (-1, 1):
        for y in (-.8, -2.8):
            p.spike((d * 15.0, y, 1.0), (d, 0, .3), 2.8, 1.4, GREEN)
    for x in (-12.8, 12.8):
        p.pad(x, -1.8, 6.0, 1.9, 3.9)
    return p


# ── Blender objects ──────────────────────────────────────────────────────────
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0

MATERIAL = bpy.data.materials.new("pirate_vertex_colour")
MATERIAL.use_nodes = True
attr = MATERIAL.node_tree.nodes.new("ShaderNodeVertexColor")
attr.layer_name = "Color"
MATERIAL.node_tree.links.new(attr.outputs["Color"], MATERIAL.node_tree.nodes["Principled BSDF"].inputs["Base Color"])


def mesh_of(name, bm):
    bent = [f for f in bm.faces if len(f.verts) > 4 or len(f.verts) == 4 and
            max(abs((v.co - f.calc_center_median()).dot(f.normal)) for v in f.verts) > 0.04]
    bm.normal_update()
    if bent:
        bmesh.ops.triangulate(bm, faces=bent, quad_method="SHORT_EDGE", ngon_method="BEAUTY")
    bm.normal_update()
    assert all(len(e.link_faces) == 2 for e in bm.edges), f"{name}: open edges"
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


# Rust gun house per size. Frame: pivot at the base centre, guns along +Y. The barrels are the game's weapon
# models on the HardpointEmpties (large: breech radius .96, 2.4 m behind the empty; medium: .64, 1.6 m).
TURRET = {
    "large": {"ring": 3.4, "w": 3.0, "yb": -3.3, "yf": 2.2, "h": 3.1, "gz": 1.9, "gy": 2.2, "gx": (-1.45, 1.45),
              "mant": (2.7, 1.9, 2.8, .65, 3.05), "sleeve": (.82, 3.6), "plates": 3},
    "medium": {"ring": 2.3, "w": 1.9, "yb": -2.3, "yf": 1.4, "h": 2.2, "gz": 1.3, "gy": 1.45, "gx": (0.0,),
               "mant": (1.35, 1.1, 1.9, .45, 2.15), "sleeve": (.7, 2.6), "plates": 2},
}


def turret_mesh(size):
    t = TURRET[size]
    R, w, yb, yf, h, gz = (t[k] for k in ("ring", "w", "yb", "yf", "h", "gz"))
    p = Part()
    # base ring with equal bolt lugs
    octa_ring(p, 0, 0, [(-.15, R), (.35, R), (.55, R * .88)], 10, GREEN)
    for i in range(4):
        c, sn = math.cos(math.pi * (i + .5) / 2), math.sin(math.pi * (i + .5) / 2)
        p.beam((c * (R - .15), sn * (R - .15), .2), (c * (R + .3), sn * (R + .3), .2), .55, .45, RED)

    def ring(y, kw, kh):
        return [(x * kw, y, .4 + (z - .4) * kh) for x, z in ((-w, .4), (w, .4), (w, h * .62), (w * .6, h),
                                                             (-w * .6, h), (-w, h * .62))]

    p.loft([ring(yb, .72, .8), ring(yb + .8, 1, 1), ring(yf - .5, 1, 1), ring(yf, .94, .94)])
    # welded plates: the same count each side, equal steps, two colours in turn
    n = t["plates"]
    step = (yf - .5 - (yb + .8)) / n
    for i in range(n):
        y0 = yb + .8 + step * i
        for d in (-1, 1):
            col = GREEN if (i + (d > 0)) % 2 else RED
            p.box(*sorted((d * (w - .1), d * (w + .16 + .07 * (i % 2)))), y0 + .08, y0 + step + .06, .55, h * .6, col)
            p.beam((d * w * .93, y0 + step / 2, h * .66), (d * w * .66, y0 + step / 2, h * .97), step * .78, .22, col)
            p.spike((d * w, y0 + step / 2, h * .5), (d, -.25, .3), R * .34, R * .2, GREEN)
    for y in (yb + 1.0, yf - 1.0):                                   # weld straps over the roof
        p.box(-w * .62, w * .62, y - .18, y + .18, h - .1, h + .16, GREEN)
    for d in (-1, 1):                                                # twin exhausts on the bustle
        x = d * w * .42
        p.pipe([(x, yb + .9, h * .7), (x, yb - .15, h * .85), (x, yb - .15, h + .4)], w * .13, GREEN, 6, False, GREEN)
    # mantlet: a thick scrap plate with a brow, one collar per gun
    mw, y0, y1, z0, z1 = t["mant"]
    p.box(-mw, mw, y0, y1, z0, z1, RED)
    p.box(-mw - .2, mw + .2, y1 - .55, y1 + .2, z1 - .15, z1 + .25, GREEN)
    p.box(-mw - .2, mw + .2, y1 - .5, y1 + .12, z0 - .15, z0 + .2, GREEN)
    for d in (-1, 1):
        p.box(*sorted((d * (mw - .25), d * (mw + .2))), y1 - .5, y1 + .15, z0, z1, GREEN)
    r, end = t["sleeve"]
    for x in t["gx"]:
        p.sleeve(x, gz, y1 - .3, end, r)
    return mesh_of("turret_" + size, p.bm)


def guns(mid, kind, size):
    """(hardpoint id, position under the turret) for each gun of a mount; a socket has one."""
    if kind != "turret":
        return [(mid, None)]
    t = TURRET[size]
    return [(mid if i == 0 else f"{mid}_{i + 1}", (x, t["gy"], t["gz"])) for i, x in enumerate(t["gx"])]


TURRETS = {s: turret_mesh(s) for s in TURRET}

# part -> (builder, mounts). A mount = (id, kind, size, x, y, z, yaw degrees); turrets sit on their flat pads.
PARTS_MADE = {
    "hull": (hull, [("hull_port_full", "turret", "large", -13.2, 11.0, 4.7, 0),
                    ("hull_star_full", "turret", "medium", 13.0, -8.0, 7.6, 0),
                    ("hull_fixed_1", "socket", "medium", -13.0, 22.0, 4.6, 0),
                    ("hull_fixed_2", "socket", "medium", 13.0, 22.0, 5.3, 0)]),
    "plow": (plow, [("plow_full", "turret", "large", 0, 19.4, 6.3, 0),
                    ("plow_fixed_1", "socket", "medium", PLOW_GUNS[0][0], PLOW_GUNS[0][1] + 1.2, 6.3, 0),
                    ("plow_fixed_2", "socket", "medium", PLOW_GUNS[1][0], PLOW_GUNS[1][1] + 1.2, 6.3, 0)]),
    "citadel": (citadel, [("citadel_full", "turret", "medium", 1.9, 0.2, 19.0, 0)]),
    "crane": (crane, []),
    "engine": (engine, [("engine_l_partial", "turret", "medium", -12.8, -1.8, 6.0, 135),
                        ("engine_r_partial", "turret", "medium", 12.8, -1.8, 6.0, -135)]),
}
SEAT = {"plow": (0, BOW_Y, 0), "citadel": CIT, "crane": CRANE, "engine": (0, AFT_Y, 0)}

for part, (make, mounts) in PARTS_MADE.items():
    name = part + "_A01"
    ob = link(name, mesh_of(name, make().bm))
    if part == "hull":
        for mark, at in SEAT.items():
            link(f"Mount_{mark}__{name}", None, ob, at)
    else:
        link(f"Mount_hull__{name}", None, ob)
    for mid, kind, size, x, y, z, yaw in mounts:
        if kind == "turret":
            t = link(f"turret_{mid}__{name}", TURRETS[size], ob, (x, y, z), math.radians(yaw))
            for hid, at in guns(mid, kind, size):
                link(f"HardpointEmpty_{hid}_{omf(size)}__{name}", None, t, at)
        else:
            link(f"HardpointEmpty_{mid}_{omf(size)}__{name}", None, ob, (x, y, z))
os.makedirs(DIR, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=DIR + "kit.blend")


# ── ship.tres ────────────────────────────────────────────────────────────────
def slot(name, categories):
    return {"id": name, "categories": categories.split()}


# part: (hp, mass, power, price, stats, module slots)
NUMBERS = {
    "hull": (650, 3200, 12, 34000, {"cargo_volume": 250, "power_capacity": 60},
             [slot("hull_shield", "shield"), slot("hull_cargo", "cargo"), slot("hull_cargo_2", "cargo")]),
    "plow": (420, 1800, 8, 18000, {}, [slot("plow_shield", "shield")]),
    "citadel": (220, 900, 8, 16000, {"power_regen": 10}, [slot("citadel_sensor", "sensor jammer_medium jammer_large"), slot("citadel_utility", "utility")]),
    "crane": (60, 300, 3, 6000, {"cargo_volume": 80}, [slot("crane_utility", "utility")]),
    "engine": (260, 1600, 24, 22000, {"thruster_force": 80000, "max_torque": 3000}, [slot("engine_boost", "boost")]),
}
stats, weapon_ids, power = {}, [], 0
for part, (hp, mass, draw, price, extra, slots) in NUMBERS.items():
    mounts = PARTS_MADE[part][1]
    e = {"kind": "scrap", "tier": 1, "hp": hp, "mass": mass, "power_draw": draw, "price": price, **extra, "module_slots": slots}
    if mounts:
        e["hardpoints"] = {hid: m[2] for m in mounts for hid, _ in guns(*m[:3])}
        weapon_ids += list(e["hardpoints"])
    stats[part + "_A01"] = e
    power += draw
power += LASER * len(weapon_ids)
assert power + DEFAULT_EXTRAS <= CORE_FIT_POWER, f"power {power}"

WEAPON = {"large": "autocannon-large", "medium": "autocannon-medium"}
sizes = {h: z for s_ in stats.values() for h, z in s_.get("hardpoints", {}).items()}
TYPE = {"full": "full_turret", "partial": "partial_turret", "fixed": "fixed"}
types = {w: next(TYPE[t] for t in w.split("_") if t in TYPE) for w in weapon_ids}
base_price = sum(s["price"] for s in stats.values())
data = {
    "base_stats": {"cargo_volume": 200, "hp": 400, "mass": 3000, "max_speed": 190, "linear_drag": 0.6,
                   "angular_drag": 3, "steering_brake": 0.45, "alignment_drag_base": 0.3, "thruster_force": 340000,
                   "torque_thrust_ratio": 0.26, "gyration_radius": 2.8, "max_torque": 30000, "power_capacity": 400,
                   "power_regen": 65},
    "part_stats": omf_parts(stats),
}
tail = {
    "hardpoint_types": types,
    "turret_arcs": {w: (360 if t == "full_turret" else 180) for w, t in types.items() if t.endswith("turret")},
    "default_loadout": {"weapons": {w: WEAPON[sizes[w]] for w in weapon_ids},
                        "fire_groups": {w: [1] for w in weapon_ids},
                        "core": "core_civic_large", "modules": {"hull_shield": "shield_standard"}},
    "kit": {"parts_file": "kit.blend", "slots": [{"parts": {p: p + "_%s"}, "ids": ["A01"]} for p in PARTS_MADE],
            "joins": [[p, "hull", "Mount_" + p, "Mount_hull"] for p in SEAT], "centre": True},
    "variants": {"rust_doomsday_a": {"display_name": "Doomsday", "rarity": "rare", "kit_id": "kit:" + "-".join(["A01"] * 5)}},
    "assets": {},
    "effects": {"explosion": {"id": "explosion", "scale": 3.5}, "shield_hit": "shield_ripple"},
}
dump = lambda d: "".join(f"{k} = {json.dumps(v)}\n" for k, v in d.items())
open(DIR + "ship.tres", "w").write(f'''[gd_resource type="Resource" load_steps=2 format=3]

[ext_resource type="Script" path="res://core/resources/ShipDefinition.gd" id="1"]

[resource]
script = ExtResource("1")
ship_class = "rust_doomsday"
display_name = "Doomsday"
class_type = "capital"
size_class = &"frigate"
base_value = {base_price}
description = "Rust Warlords capital war-rig built from the kit (hull, plow, citadel, crane, engine). Numbers from assets/blender/shipgen/pirate_rust_doomsday.py."
{dump(data)}core_size = "large"
{dump(tail)}''')

tris, lo, hi = 0, Vector((1e9,) * 3), Vector((-1e9,) * 3)
for part in PARTS_MADE:
    ob = bpy.data.objects[part + "_A01"]
    n = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    tris += n
    print("PART", part, "tris", n)
    at = SEAT.get(part, (0, 0, 0))
    off = Vector(at)
    for v in ob.data.vertices:
        for i in range(3):
            lo[i], hi[i] = min(lo[i], v.co[i] + off[i]), max(hi[i], v.co[i] + off[i])
tris += sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.name.startswith("turret_"))
print(f"BUILT tris {tris}, size x {hi.x - lo.x:.1f} y {hi.y - lo.y:.1f} z {hi.z - lo.z:.1f}, power {power}, price {base_price}")

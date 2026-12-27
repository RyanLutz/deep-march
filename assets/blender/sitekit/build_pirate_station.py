"""Pirate station module kit: one .blend and one .glb per module folder.

  /Applications/Blender.app/Contents/MacOS/Blender -b --python-exit-code 1 \
      --python assets/blender/sitekit/build_pirate_station.py -- [--force] [--only <part>]

Refuses to overwrite a .blend or .glb that exists, unless --force is given. Point math only:
no booleans, no modifiers. The station_module.tres files are hand data, not made here.

Plan coordinates (x, z, h): x = Godot +X, z = Godot +Z, h = height. Blender = (x, -z, h).
One cell = 50 m. Module origin = min corner of the footprint. Rules: system-stations.md §6.1.
Vertex colour codes: P = primary, S = secondary, GL = glow (assets/blender/README.md).
"""
import bpy, bmesh, math, os, random, sys
from mathutils import Vector

ARGV = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
FORCE = '--force' in ARGV
ONLY = ARGV[ARGV.index('--only') + 1] if '--only' in ARGV else None
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..'))
OUT = os.path.join(ROOT, 'content', 'station_modules', 'pirate')
COLL = 'Pirate Station Parts'
G = 50.0
MAX_TRIS = 6000
P, S, GL = 1, 2, 3
RGBA = {P: (1, 0, 0, 1), S: (0, 1, 0, 1), GL: (1, 1, 0, 1)}
FACE_ROT = {'px': 0.0, 'nx': math.pi, 'pz': -math.pi / 2, 'nz': math.pi / 2}  # arrow display only
UP = Vector((0, 0, 1))


def ring2d(r, n, a0=0.0):
    return [(r * math.cos(a0 + 2 * math.pi * i / n), r * math.sin(a0 + 2 * math.pi * i / n)) for i in range(n)]


# ---------------------------------------------------------------- mesh builder
# Internal points are Vector(x, z, h) in plan space.
class Mesh:
    def __init__(self, origin=(0.0, 0.0, 0.0)):
        self.bm = bmesh.new()
        self.lay = self.bm.faces.layers.int.new('code')
        self.o = origin

    def V(self, p):
        return self.bm.verts.new((p[0] - self.o[0], -(p[1] - self.o[1]), p[2] - self.o[2]))

    def face(self, verts, color):
        f = self.bm.faces.new(verts)
        f[self.lay] = color

    def loft(self, rings, color, cap=None):
        """Closed solid through point rings of equal length (a ring of 1 point is a tip)."""
        vr = [[self.V(p) for p in r] for r in rings]
        for a, b in zip(vr, vr[1:]):
            n = max(len(a), len(b))
            for i in range(n):
                j = (i + 1) % n
                if len(b) == 1:
                    self.face([a[i], a[j], b[0]], color)
                else:
                    self.face([a[i], a[j], b[j], b[i]], color)
        self.face(vr[0][::-1], cap or color)
        if len(vr[-1]) > 1:
            self.face(vr[-1], cap or color)

    def prism(self, pts, h0, h1, color, cap=None, k=1.0):
        """Plan polygon [(x, z)] from h0 to h1. k shrinks the top about its centre."""
        cx = sum(p[0] for p in pts) / len(pts)
        cz = sum(p[1] for p in pts) / len(pts)
        self.loft([[Vector((x, z, h0)) for x, z in pts],
                   [Vector((cx + (x - cx) * k, cz + (z - cz) * k, h1)) for x, z in pts]], color, cap)

    def box(self, c, size, color, yaw=0.0, k=1.0, cap=None):
        """size = (along local x, along local z, height)."""
        w, d, h = size
        ca, sa = math.cos(yaw), math.sin(yaw)
        pts = [(c[0] + u * ca - v * sa, c[1] + u * sa + v * ca)
               for u, v in ((-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2))]
        self.prism(pts, c[2] - h / 2, c[2] + h / 2, color, cap, k)

    def beam(self, p0, p1, a, color, b=None, n=4):
        """Member of section a x b between two points, any direction."""
        p0, p1 = Vector(p0), Vector(p1)
        s, u = self._frame((p1 - p0).normalized())
        b = b or a
        sec = [(-a / 2, -b / 2), (a / 2, -b / 2), (a / 2, b / 2), (-a / 2, b / 2)] if n == 4 else ring2d(a / 2, n)
        self.loft([[p + s * x + u * y for x, y in sec] for p in (p0, p1)], color)

    @staticmethod
    def _frame(d):
        ref = UP if abs(d.z) < 0.9 else Vector((1, 0, 0))
        s = d.cross(ref).normalized()
        return s, s.cross(d)

    def cyl(self, p0, p1, r, color, n=12, r1=None, cap=None):
        p0, p1 = Vector(p0), Vector(p1)
        s, u = self._frame((p1 - p0).normalized())
        r1 = r if r1 is None else r1
        self.loft([[p + s * x + u * y for x, y in ring2d(q, n)] for p, q in ((p0, r), (p1, r1))], color, cap)

    def tube(self, pts, r, color=S, n=7, flanges=True):
        """Round pipe through the points, with bent elbows and flanges."""
        pts = [Vector(p) for p in pts]
        path = [pts[0]]
        marks = [(pts[0], (pts[1] - pts[0]).normalized())]
        for i in range(1, len(pts) - 1):
            a, b, c = pts[i - 1], pts[i], pts[i + 1]
            R = min(3.0 * r, (b - a).length * 0.45, (c - b).length * 0.45)
            q0, q2 = b - (b - a).normalized() * R, b + (c - b).normalized() * R
            for k in range(4):
                t = k / 3
                path.append(q0 * (1 - t) ** 2 + b * 2 * t * (1 - t) + q2 * t * t)
            marks += [(q0, (b - a).normalized()), (q2, (c - b).normalized())]
        path.append(pts[-1])
        marks.append((pts[-1], (pts[-1] - pts[-2]).normalized()))
        rings, s = [], None
        for i, p in enumerate(path):
            d = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
            s = self._frame(d)[0] if s is None else (s - d * s.dot(d)).normalized()
            u = s.cross(d)
            rings.append([p + s * x + u * y for x, y in ring2d(r, n)])
        self.loft(rings, color)
        if flanges:
            for p, d in (marks[0], marks[-1], *marks[1:-1:2]):
                self.cyl(p - d * 0.9, p + d * 0.9, r * 1.55, P, n=n)

    def girder(self, p0, p1, w=8.0, h=6.0, color=S, t=1.5, bay=None):
        """Open lattice: 4 chords, zigzag on the top and both sides."""
        p0, p1 = Vector(p0), Vector(p1)
        d = p1 - p0
        s, u = self._frame(d.normalized())
        off = [s * (sx * w / 2) + u * (sy * h / 2) for sx, sy in ((-1, 1), (1, 1), (1, -1), (-1, -1))]
        for o in off:
            self.beam(p0 + o, p1 + o, t, color)
        bays = max(1, round(d.length / (bay or w * 1.1)))
        for k in range(bays):
            a, b = p0 + d * (k / bays), p0 + d * ((k + 1) / bays)
            flip = k % 2
            for i, j in ((0, 1), (0, 3), (1, 2)):
                q, z = (off[j], off[i]) if flip else (off[i], off[j])
                self.beam(a + q, b + z, t * 0.65, color)
        for q in (p0, p1):
            for i in range(4):
                self.beam(q + off[i], q + off[(i + 1) % 4], t * 0.9, color)

    def plate(self, c, yaw, stations, color=P, t=1.4):
        """Bent scrap plate. stations = [(u, v0, v1, h)] along local x; h = height above c."""
        ca, sa = math.cos(yaw), math.sin(yaw)

        def pt(u, v, h):
            return Vector((c[0] + u * ca - v * sa, c[1] + u * sa + v * ca, c[2] + h))
        rings = [[pt(u, v0, h - t), pt(u, v1, h - t), pt(u, v1, h), pt(u, v0, h)] for u, v0, v1, h in stations]
        self.loft(rings, color)

    def scrap(self, c, w, d, rng, color=P, yaw=0.0, bend=2.5, jag=0.16, n=3, t=1.4):
        """Random ragged, folded plate of about w x d."""
        st = []
        for i in range(n + 1):
            u = -w / 2 + w * i / n + (rng.uniform(-jag, jag) * w / n if 0 < i < n else 0.0)
            st.append((u, -d / 2 * (1 + rng.uniform(-jag, jag) * 2), d / 2 * (1 + rng.uniform(-jag, jag) * 2),
                       bend * (1 - abs(2 * i / n - 1)) + rng.uniform(-0.6, 0.6)))
        self.plate(c, yaw, st, color, t)

    def spike(self, base, direction, length, r, color=S):
        base, d = Vector(base), Vector(direction).normalized()
        s, u = self._frame(d)
        self.loft([[base + s * x + u * y for x, y in ring2d(r, 6)], [base + d * length]], color)
        self.cyl(base - d * 0.8, base + d * 1.6, r * 1.25, P, n=6)

    def hook(self, p0, p1, p2, r, color=S):
        """Curved claw: a thick root p0, bend p1, point p2."""
        p0, p1, p2 = Vector(p0), Vector(p1), Vector(p2)
        path = [p0 * (1 - t) ** 2 + p1 * 2 * t * (1 - t) + p2 * t * t for t in (0, .25, .5, .75, 1)]
        rings, s = [], None
        for i, p in enumerate(path[:-1]):
            d = (path[i + 1] - path[max(i - 1, 0)]).normalized()
            s = self._frame(d)[0] if s is None else (s - d * s.dot(d)).normalized()
            u = s.cross(d)
            rings.append([p + s * x + u * y for x, y in ring2d(r * (1 - 0.18 * i), 6)])
        rings.append([path[-1]])
        self.loft(rings, color)

    def lamp(self, p, r=1.8):
        """A warm light on a short round stalk. p = top centre."""
        p = Vector(p)
        self.cyl(p - UP * 2.4, p - UP * 0.8, r * 0.7, S, n=8)
        self.cyl(p - UP * 0.8, p, r, GL, n=8)

    def drum(self, p0, p1, r, color=P, n=14, rng=None):
        """Patched hull drum: chamfered ends and uneven band rings."""
        p0, p1 = Vector(p0), Vector(p1)
        d = (p1 - p0)
        L = d.length
        d = d / L
        s, u = self._frame(d)
        ch = r * 0.28
        self.loft([[p0 + d * t + s * x + u * y for x, y in ring2d(q, n)]
                   for t, q in ((0, r - ch), (ch, r), (L - ch, r), (L, r - ch))], color, S)
        rng = rng or random.Random(int(p0.x * 7 + p0.y * 13 + r))
        t = ch + rng.uniform(2, 6)
        while t < L - ch - 2:
            self.cyl(p0 + d * t, p0 + d * (t + 1.8), r + 0.9, S, n=n)
            t += rng.uniform(0.28, 0.42) * L

    def wrap(self, p0, p1, r, a0, a1, rng, color=P, seg=6, t=1.5):
        """Plate hammered round a drum of axis p0-p1. Angles in degrees, 0 = up."""
        p0, p1 = Vector(p0), Vector(p1)
        d = (p1 - p0).normalized()
        L = (p1 - p0).length
        s = d.cross(UP).normalized()
        u = s.cross(d)
        rings = []
        for i in range(seg + 1):
            a = math.radians(a0 + (a1 - a0) * i / seg)
            out = s * math.sin(a) + u * math.cos(a)
            t0, t1 = rng.uniform(0, 0.14) * L, L - rng.uniform(0, 0.14) * L
            lift = rng.uniform(0.3, 0.9)
            rings.append([p0 + d * t0 + out * (r - 0.3), p0 + d * t1 + out * (r - 0.3),
                          p0 + d * t1 + out * (r + lift + t), p0 + d * t0 + out * (r + lift + t)])
        self.loft(rings, color)

    def dish(self, c, R, r0, H, rng, missing=(), n=20):
        """Thick bowl from radius r0 (height c.h) to R (c.h + H), with sectors torn out."""
        cx, cz, ch = c
        mid, hm = (R + r0) / 2, H * 0.35

        def p(i, r, h):
            a = 2 * math.pi * i / n
            return Vector((cx + r * math.cos(a), cz + r * math.sin(a), ch + h))
        for i in range(n):
            if i in missing:
                continue
            col = S if rng.random() < 0.3 else P
            lift = rng.uniform(0, 0.7)
            for ra, ha, rb, hb in ((r0, 0.0, mid, hm), (mid, hm, R, H)):
                self.loft([[p(i, ra, ha + lift - 1.2), p(i + 1, ra, ha + lift - 1.2), p(i + 1, ra, ha + lift), p(i, ra, ha + lift)],
                           [p(i, rb, hb + lift - 1.2), p(i + 1, rb, hb + lift - 1.2), p(i + 1, rb, hb + lift), p(i, rb, hb + lift)]], col)


class Part:
    def __init__(self, name, folder, W, D):
        self.name, self.folder, self.W, self.D = name, folder, W, D
        self.m = Mesh()
        self.rng = random.Random(folder)
        self.hits, self.socks, self.hards, self.spins = [], [], [], []

    def hbox(self, c, size, yaw=0.0):
        h = Mesh()
        h.box(c, size, P, yaw=yaw)
        self.hits.append(h)

    def hcyl(self, p0, p1, r, n=10):
        h = Mesh()
        h.cyl(p0, p1, r, P, n=n)
        self.hits.append(h)

    def joint(self, cx, cz, face, inner, neck=True):
        """Socket plus its bolted flange (fills the last 4 m of the edge) and a neck to `inner`."""
        edge = {'nz': cz == 0, 'pz': cz == self.D - 1, 'nx': cx == 0, 'px': cx == self.W - 1}[face]
        assert edge, ('socket not on the footprint edge', self.name, cx, cz, face)
        self.socks.append((cx, cz, face))
        m = self.m
        out = Vector({'nz': (0, -1, 0), 'pz': (0, 1, 0), 'nx': (-1, 0, 0), 'px': (1, 0, 0)}[face])
        mid = Vector(((cx + 0.5) * G, (cz + 0.5) * G, 0))
        end = mid + out * 25.0
        side = out.cross(UP)

        def octo(t, w, h):
            return [end - out * t + side * a + UP * b for a, b in
                    ((-w, -h / 2), (-w / 2, -h), (w / 2, -h), (w, -h / 2), (w, h / 2), (w / 2, h), (-w / 2, h), (-w, h / 2))]
        m.loft([octo(5, 8, 6), octo(3, 11, 8), octo(0, 11, 8)], S)
        for a in (-6.5, 6.5):
            m.cyl(end - out * 1.8 + side * a + UP * 7.5, end - out * 1.8 + side * a + UP * 9.4, 1.4, P, n=6)
        if neck:
            inner = Vector(inner)
            start = end - out * 5.0
            if (inner - start).dot(out) < -2:
                m.girder(start, inner, w=11, h=8)
                m.tube([start + side * 9 - UP * 1, inner + side * 9 - UP * 1], 2.4, P)
                m.tube([start - side * 8 + UP * 3, inner - side * 8 + UP * 3], 1.5, S)


# ---------------------------------------------------------------- parts

def hull_box(m, pts, h0, h1, color=P):
    """Faceted old hull body: chamfered top and bottom."""
    cx = sum(p[0] for p in pts) / len(pts)
    cz = sum(p[1] for p in pts) / len(pts)

    def ring(k, h):
        return [Vector((cx + (x - cx) * k, cz + (z - cz) * k, h)) for x, z in pts]
    m.loft([ring(0.82, h0), ring(1.0, h0 + 4), ring(1.0, h1 - 4), ring(0.8, h1)], color, S)


def core_outpost():
    """2 x 2. A cut-off raider hull: bridge tower, ram prow to one corner, tank and claw boom."""
    p = Part('pirate_core_outpost', 'core_outpost-2x2', 2, 2)
    m, rng = p.m, p.rng
    hull = [(30, 30), (58, 24), (76, 36), (76, 62), (62, 76), (36, 72), (22, 56)]
    hull_box(m, hull, -12, 10)
    # exposed frame ribs on the torn south-west side
    for k in range(4):
        x, z = 22 + 3.6 * k, 58 + 5.0 * k
        m.tube([(x + 6, z - 8, 9), (x - 1, z - 2, 8), (x - 5, z + 1, -9)], 1.6, S, flanges=False)
    # ram prow to the north-east corner: two jaws of bent plate with spikes
    a = math.radians(-45)
    m.girder((60, 40, -6), (82, 18, -4), w=10, h=8)
    m.plate((70, 22, 3), a, [(-20, -9, 2, 2), (0, -13, 0, 6), (14, -8, -1, 3), (24, -4, -2, 0)], P, t=3)
    m.plate((80, 31, 1), a, [(-18, -1, 6, 1), (-2, 0, 10, 4), (12, 1, 6, 2), (20, 2, 4, -1)], P, t=3)
    for bx, bz, dx, dz, L in ((75, 14, -.2, -1, 9), (84, 14, .6, -.8, 12), (89, 22, 1, -.4, 11), (86, 35, 1, .1, 9),
                              (66, 19, -.6, -1, 10)):
        m.spike((bx, bz, 2), (dx, dz, 0.1), L, 3.2)
    # patch plates hammered over the roof
    m.scrap((40, 40, 10.2), 26, 18, rng, P, yaw=0.35, bend=1.6)
    m.scrap((61, 63, 10.0), 22, 20, rng, P, yaw=-0.6, bend=2.2)
    m.scrap((36, 62, 10.6), 14, 14, rng, S, yaw=0.9, bend=1.0)
    # bridge tower (old ship bridge), off centre, with a slit of warm windows
    br = [(52, 36), (66, 40), (70, 54), (62, 62), (50, 56), (47, 44)]
    m.prism(br, 9, 17, S, k=0.92)
    m.prism(br, 17, 25, P, k=0.72)
    m.plate((59, 49, 27), 0.45, [(-9, -7, 7, -1.6), (0, -9, 8, 1.4), (10, -5, 5, -2.0)], P, t=2)
    for t in (-6.0, 0.0, 6.0):
        m.box((66.6 + t * 0.62, 56.0 + t * -0.62 + 1.6, 19.2), (4.4, 1.2, 2.2), GL, yaw=math.radians(-45))
    # leaning masts
    for x, z, tx, tz, top in ((55, 44, -4, -3, 46), (60, 50, 3, 1, 38), (50, 50, -7, 4, 33)):
        m.cyl((x, z, 24), (x + tx, z + tz, top), 0.9, S, n=6)
        m.beam((x + tx * .7 - 4, z + tz * .7, top - 6), (x + tx * .7 + 4, z + tz * .7, top - 7), 0.8, S)
    m.lamp((51, 41, 47.5), 1.6)
    # fuel tank slung at the south-west corner
    m.drum((10, 88, -2), (40, 92, -2), 7.0, P, n=12)
    m.wrap((10, 88, -2), (40, 92, -2), 7.0, -70, 50, rng, S)
    for x, z in ((17, 89), (33, 91)):
        m.girder((x, z, -3), (x + 14, z - 22, -5), w=6, h=4, t=1.1)
    m.tube([(40, 92, 0), (52, 90, 2), (54, 74, 4), (52, 66, 8)], 2.2, S)
    # salvage claw on a boom, south-east
    m.girder((66, 66, 2), (86, 86, 8), w=7, h=6)
    m.cyl((86, 86, 5), (86, 86, 13), 4.5, P, n=10)
    m.hook((87, 87, 8), (98, 86, 8), (95, 72, 4), 2.6)
    m.hook((85, 88, 8), (86, 99, 8), (73, 94, 4), 2.6)
    m.tube([(62, 70, 9), (76, 78, 12), (84, 85, 13)], 1.3, P, flanges=False)
    # side gun sponson, west
    m.drum((15, 26, -1), (15, 56, -1), 6.0, P, n=10)
    m.wrap((15, 26, -1), (15, 56, -1), 6.0, -80, 40, rng, P)
    for z in (32, 48):
        m.spike((10, z, -1), (-1, -0.2, 0.1), 8, 2.8)
    m.tube([(15, 28, 4), (15, 18, 5), (32, 24, 6), (38, 30, 8)], 1.8, S)
    for x, z in ((28, 44), (50, 70), (72, 46)):
        m.lamp((x, z, 13.2), 2.0)
    p.joint(0, 0, 'nz', (27, 30, 0))
    p.joint(1, 0, 'px', (74, 40, 0))
    p.joint(1, 1, 'pz', (68, 68, 0))
    p.joint(0, 1, 'nx', (26, 64, 0))
    p.hbox((49, 50, -1), (54, 50, 22))
    p.hbox((76, 25, 0), (38, 18, 12), yaw=a)
    p.hcyl((59, 49, 10), (59, 49, 29), 11)
    p.hcyl((10, 88, -2), (40, 92, -2), 7)
    return p


def landing_pad():
    """2 x 3. A pad of mismatched deck plates on open girders, spiked bulwarks, a hulk as the shed."""
    p = Part('pirate_landing_pad', 'landing_pad-2x3', 2, 3)
    m, rng = p.m, p.rng
    for x in (14, 40, 62, 86):
        m.girder((x, 8, -11), (x, 112, -11), w=5, h=5, bay=17)
    for z in (10, 34, 60, 86, 110):
        m.beam((10, z, -10), (90, z, -10), 3, S)
    # deck: ragged plates, uneven sizes, one hole left open over the girders
    z = 8.0
    row = 0
    while z < 108:
        dz = min(rng.uniform(17, 26), 110 - z)
        a, b = rng.uniform(31, 41), rng.uniform(60, 71)          # seams do not line up
        for i, (x0, x1) in enumerate(((14, a), (a, b), (b, 86))):
            if (row, i) in ((0, 0), (1, 2), (3, 0)):             # torn off: bare girders show
                continue
            col = S if (row + i * 2) % 3 == 0 else P
            m.scrap(((x0 + x1) / 2 + rng.uniform(-2, 2), z + dz / 2, -5.6 - rng.uniform(0, 0.8)),
                    x1 - x0 + 1.0, dz - 1.6, rng, col, yaw=rng.uniform(-0.05, 0.05), bend=0.3, jag=0.06, n=1)
        z += dz
        row += 1
    # crude landing cross and lamps
    for a in (0.72, -0.85):
        m.box((50, 58, -4.8), (34, 2.6, 0.6), GL, yaw=a)
    for x, z in ((14, 14), (14, 62), (14, 104), (86, 36), (86, 92), (40, 9), (62, 9)):
        m.lamp((x, z, -2.6), 2.0)
    # bulwarks: bent plate with outward spikes; low, so ships pass over the deck
    for side, x in ((-1, 14.0), (1, 86.0)):
        z = 24.0 if side < 0 else 10.0
        while z < 100:
            L = rng.uniform(17, 27)
            m.plate((x + rng.uniform(-1.5, 1.5), z + L / 2, -3), math.pi / 2 + rng.uniform(-0.09, 0.09),
                    [(-L / 2, -3, 3, 0), (-L / 6, -4, 3.5, rng.uniform(1, 4)), (L / 4, -3, 2.5, rng.uniform(0, 3)),
                     (L / 2 - 1, -2, 2, -1)], P if rng.random() < 0.7 else S, t=5)
            m.spike((x + side * 1.5, z + L * 0.5, -4), (side, rng.uniform(-0.3, 0.1), 0.2), rng.uniform(9, 11.5), 3.2)
            z += L + rng.uniform(1, 5)
    for x, ex in ((16, -1), (84, 1)):
        m.hook((x, 16, -9), (x + ex * 2, 2, -7), (x - ex * 9, 1.5, -3), 3.0)
    # shed: an old hull drum lying across the back, patched
    m.drum((8, 130, -2), (62, 128, -2), 14.0, P)
    m.wrap((8, 130, -2), (34, 129, -2), 14.0, -75, 30, rng, S)
    m.wrap((36, 129, -2), (60, 128, -2), 14.0, -35, 80, rng, P)
    for x in (18, 28, 46):
        m.lamp((x, 118.5, 9.6), 1.7)
    m.tube([(12, 130, 9), (12, 116, 9), (30, 112, -2), (58, 112, -2), (66, 120, 2), (74, 122, 2)], 2.0, S)
    # crane tower with a jib leaning over the back, and a lookout can on top
    for dx, dz in ((-8, -8), (8, -8), (8, 8), (-8, 8)):
        m.beam((80 + dx, 128 + dz, -10), (80 + dx * 0.5, 128 + dz * 0.5, 22), 2.2, S)
    for h in (0, 12):
        m.girder((72, 128, h), (88, 128, h), w=12, h=2, t=1.0)
    m.drum((76, 130, 25), (90, 122, 25), 7.5, P, n=10)
    m.box((80.5, 121.6, 26), (5, 1.2, 2.4), GL, yaw=math.radians(-30))
    m.girder((78, 128, 30), (34, 140, 34), w=5, h=4, t=1.0)
    m.cyl((38, 139, 34), (38, 139, 18), 0.6, S, n=5)
    m.hook((38, 139, 19), (45, 139, 13), (38, 139, 13), 1.6)
    m.lamp((86, 130, 36), 1.6)
    p.joint(0, 2, 'pz', (25, 133, -2))
    p.joint(1, 2, 'pz', (78, 132, -3))
    p.joint(0, 2, 'nx', (10, 126, -3), neck=False)
    p.joint(1, 2, 'px', (80, 125, -3))
    p.hbox((50, 59, -9), (84, 104, 8))
    p.hcyl((8, 130, -2), (62, 128, -2), 14)
    p.hbox((80, 128, 10), (17, 17, 40))
    return p


def survey_array():
    """1 x 2. A scavenged, torn dish on a leaning lattice mast (spins) over a salvaged nose cone."""
    p = Part('pirate_survey_array', 'survey_array-1x2', 1, 2)
    m, rng = p.m, p.rng
    hull_box(m, [(16, 58), (30, 54), (40, 66), (38, 90), (14, 88), (10, 70)], -12, 4)
    m.scrap((24, 76, 4.6), 22, 24, rng, P, yaw=0.3, bend=2.0)
    m.drum((41, 56, -6), (42, 88, -6), 5.0, S, n=10)
    m.tube([(42, 60, -1), (36, 56, 4), (30, 46, -2), (26, 40, -4)], 2.0, P)
    for x, z, hx, hz in ((14, 66, -6, -3), (18, 84, -5, 4), (36, 86, 7, 3)):
        m.spike((x, z, -2), (hx, hz, 1), 8, 3.0)
    m.lamp((31, 62, 7.6), 2.0)
    m.lamp((16, 80, 7.2), 1.5)
    m.girder((25, 62, -7), (25, 36, -9), w=9, h=6)
    for dx, dz in ((-11, -9), (11, -7), (0, 12)):
        m.beam((25 + dx, 32 + dz, -14), (25 + dx * 0.2, 32 + dz * 0.2, 15), 2.0, S)
        m.beam((25 + dx, 32 + dz, -14), (25, 32, -10), 1.4, S)
    m.cyl((25, 32, -12), (25, 32, 14), 2.0, P, n=8)
    origin = (25.0, 32.0, 0.0)
    sp = Mesh(origin)
    p.spins.append((origin, sp))
    sp.cyl((25, 32, 14), (25, 32, 19), 5, S, n=10)
    sp.dish((25, 32, 18.5), 22, 5, 7, rng, missing=(2, 3, 4, 13))
    sp.cyl((25, 32, 17), (25, 32, 19.2), 5.5, P, n=10)
    for i in (0, 2, 3, 4, 7, 10, 13, 16):        # ribs, bare where the skin is torn out
        a = 2 * math.pi * (i + 0.5) / 20
        sp.beam((25 + 4 * math.cos(a), 32 + 4 * math.sin(a), 18), (25 + 21 * math.cos(a), 32 + 21 * math.sin(a), 24.6), 1.1, S)
    sp.tube([(36, 32, 22), (38, 36, 31), (27, 33, 34)], 1.0, S, n=6, flanges=False)
    sp.cyl((27, 33, 31), (27, 33, 35), 2.6, P, n=8)
    sp.lamp((27, 33, 36.5), 1.4)
    p.joint(0, 1, 'pz', (25, 86, -2))
    p.hbox((25, 72, -4), (28, 34, 16))
    p.hcyl((25, 32, -12), (25, 32, 26), 21)
    return p


def spine():
    """1 x 2. An open girder with two pipe runs, a tank on one side and wrapped plate on the other."""
    p = Part('pirate_spine_2', 'spine-1x2', 1, 2)
    m, rng = p.m, p.rng
    m.girder((25, 6, 0), (25, 94, 0), w=16, h=14, t=2.2)
    m.tube([(21, 6, 8), (21, 30, 9), (10, 40, 9), (10, 62, 9), (21, 72, 9), (21, 94, 8)], 3.0, P)
    m.tube([(31, 6, 8), (31, 94, 8)], 1.8, S)
    m.drum((41, 24, -2), (41, 58, -2), 6.5, P, n=10)
    m.wrap((41, 24, -2), (41, 58, -2), 6.5, -50, 80, rng, P)
    for z in (30, 52):
        m.beam((32, z, -2), (36, z, -2), 3, S)
    m.plate((33, 74, 10.5), math.pi / 2 + 0.06, [(-14, -9, 6, -1), (-4, -11, 9, 2), (6, -8, 5, 1.5), (14, -10, 7, -2)], P, t=2)
    m.plate((14, 26, 8), math.pi / 2 - 0.1, [(-11, -6, 8, -5), (0, -8, 9, 1), (12, -5, 6, -0.5)], P, t=2)
    for bx, bz, dx, dz in ((10, 22, -1, -.4), (9, 70, -1, .3), (41, 75, 1, -.2), (44, 84, 1, .5)):
        m.spike((bx, bz, 3), (dx, dz, 0.15), 5.5, 2.6)
    m.lamp((40, 66, 14), 2.0)
    m.lamp((12, 52, 14.6), 1.6)
    p.joint(0, 0, 'nz', (25, 8, 0), neck=False)
    p.joint(0, 1, 'pz', (25, 92, 0), neck=False)
    p.hbox((25, 50, 0), (20, 90, 16))
    p.hcyl((41, 24, -2), (41, 58, -2), 6.5)
    return p


def node_cross():
    """1 x 1. A patched junction can with four girder arms."""
    p = Part('pirate_node_cross', 'node_cross-1x1', 1, 1)
    m, rng = p.m, p.rng
    m.drum((25, 25, -12), (25, 25, 11), 13.0, P, n=9)
    m.scrap((23, 24, 11.6), 19, 17, rng, P, yaw=0.5, bend=2.4)
    m.cyl((29, 29, 12), (29, 29, 17), 5, S, n=8, r1=3.5)
    m.lamp((29, 29, 19), 2.4)
    for x, z, dx, dz, L in ((16, 16, -1, -1, 11), (34, 34, 1, 1, 8), (35, 15, 1, -1, 6)):
        m.spike((x, z, 2), (dx, dz, 0.1), L, 3.4)
    m.tube([(12, 30, 4), (8, 40, 6), (16, 45, 6), (24, 37, 8)], 2.2, S)
    for face, pt in (('nz', (25, 16, 0)), ('px', (34, 25, 0)), ('pz', (25, 34, 0)), ('nx', (16, 25, 0))):
        p.joint(0, 0, face, pt)
    p.hcyl((25, 25, -12), (25, 25, 14), 13)
    return p


def defense_mount():
    """1 x 1. A bare gun seat on girder legs behind a horned ram shield. Hardpoint on top."""
    p = Part('pirate_defense_mount', 'defense_mount-1x1', 1, 1)
    m, rng = p.m, p.rng
    m.drum((25, 25, -8), (25, 25, 14), 10.0, S, n=10)
    m.cyl((25, 25, 14), (25, 25, 17), 14, P, n=9)
    for k in range(7):
        a = 2 * math.pi * k / 7
        m.box((25 + 10 * math.cos(a), 25 + 10 * math.sin(a), 19), (5, 7.2, 4 + k % 3), S if k % 3 == 0 else P, yaw=a)
        m.cyl((25 + 12.6 * math.cos(a + .45), 25 + 12.6 * math.sin(a + .45), 17), (25 + 12.6 * math.cos(a + .45), 25 + 12.6 * math.sin(a + .45), 18.8), 1.1, S, n=6)
    for a in (0.3, 0.3 + math.pi / 2):
        m.box((25, 25, 17.6), (15, 2.6, 1.6), S, yaw=a)
    m.cyl((25, 25, 17), (25, 25, 20.5), 3.5, S, n=8)
    for x, z in ((11, 14), (39, 14), (12, 36), (40, 34)):
        m.girder((x, z, -6), (25 + (x - 25) * 0.2, 25 + (z - 25) * 0.2, 6), w=4, h=4, t=1.0)
    # horned shield to the front (away from the socket)
    for cx, yaw, w in ((12, -0.55, 17), (25, 0.05, 18), (38, 0.5, 16)):
        cz = 9 if cx == 25 else 13
        m.plate((cx, cz, 8), yaw, [(-w / 2, -4, 2, rng.uniform(-3, 0)), (0, -5, 3, rng.uniform(2, 5)), (w / 2, -3, 2, rng.uniform(-3, 0))], P, t=8)
    for x, z, dx, dz, L in ((7, 14, -.8, -.7, 8), (19, 7, -.2, -1, 6), (31, 7, .2, -1, 5.5), (43, 14, .8, -.7, 7)):
        m.spike((x, z, 6), (dx, dz, 0.25), L, 3.0)
    m.tube([(34, 30, 15), (44, 32, 12), (42, 44, 4), (32, 42, 2)], 2.0, P)
    m.lamp((14, 30, 16.5), 1.8)
    p.hards.append(('hp_top', 'large', (25, 25, 22)))
    p.joint(0, 0, 'pz', (25, 32, 0))
    p.hcyl((25, 25, -12), (25, 25, 17), 14)
    p.hbox((25, 11, 2), (40, 10, 14))
    return p


def container(m, c, L, w, h, yaw, color):
    """Ribbed cargo container."""
    ca, sa = math.cos(yaw), math.sin(yaw)
    m.box(c, (L - 1.6, w - 1.0, h - 1.0), color, yaw=yaw)
    for t in (-0.5, 0.0, 0.5):
        u = t * (L - 1.4)
        m.box((c[0] + u * ca, c[1] + u * sa, c[2]), (1.4, w, h), S if color == P else P, yaw=yaw)


def storage_depot():
    """2 x 2. Stacked loot containers inside a bent girder cage."""
    p = Part('pirate_storage_depot', 'storage_depot-2x2', 2, 2)
    m, rng = p.m, p.rng
    posts = [(13, 14), (87, 12), (89, 86), (12, 88)]
    for i, (x, z) in enumerate(posts):
        tx, tz = posts[(i + 1) % 4]
        m.beam((x, z, -18), (x + rng.uniform(-3, 3), z + rng.uniform(-3, 3), 20), 4, S)
        m.girder((x, z, -13), (tx, tz, -13), w=6, h=4, bay=15)
        if i in (0, 3):                                  # most of the cage top is torn away
            m.girder((x, z, 17), (tx, tz, 17), w=5, h=3, t=1.1, bay=13)
        m.spike((x, z, 6), (x - 50, z - 50, 4), 11, 3.2)
    for x in (30, 52, 72):
        m.beam((x, 14, -14), (x, 86, -14), 3, S)
    # (x, z, length, width, yaw, stack)
    for x, z, L, w, yaw, n in ((33, 28, 28, 13, 0.08, 2), (68, 27, 24, 14, -0.12, 1), (31, 47, 24, 12, -0.05, 3),
                               (66, 48, 30, 13, 1.62, 1), (30, 70, 26, 14, 0.2, 1), (55, 71, 22, 12, 1.4, 2),
                               (76, 68, 20, 12, 1.75, 1)):
        h = -13.5
        for k in range(n):
            hh = rng.uniform(9.5, 12)
            container(m, (x + rng.uniform(-2, 2), z + rng.uniform(-2, 2), h + hh / 2), L - 2 * k + 2, w + 2,
                      hh, yaw + rng.uniform(-0.1, 0.1), P if rng.random() < 0.65 else S)
            h += hh
    # lashing chains across the top and a hoist
    m.girder((10, 62, 21), (90, 40, 21), w=6, h=4, t=1.2, bay=11)
    m.drum((54, 46, 23), (66, 43, 23), 5, P, n=9)
    m.cyl((60, 45, 22), (60, 45, 10), 0.6, S, n=5)
    m.hook((60, 45, 11), (67, 45, 5), (60, 45, 5), 1.6)
    m.scrap((76, 22, 18.5), 24, 16, rng, P, yaw=-0.15, bend=2.6)
    for x, z in ((13, 14), (87, 12), (89, 86), (44, 57)):
        m.lamp((x, z, 24), 2.0)
    p.joint(0, 0, 'nz', (25, 15, -8))
    p.joint(1, 0, 'px', (85, 27, -8))
    p.joint(1, 1, 'pz', (75, 85, -8))
    p.joint(0, 1, 'nx', (15, 73, -8))
    p.hbox((50, 50, -2), (74, 74, 26))
    return p


def reactor():
    """2 x 2. A scavenged engine stood on end, a second core drum, fat bent coolant runs, fins."""
    p = Part('pirate_reactor', 'reactor-2x2', 2, 2)
    m, rng = p.m, p.rng
    for x, z in ((18, 20), (82, 22), (80, 82), (20, 80)):
        m.girder((x, z, -12), (50, 50, -12), w=8, h=6)
    # the big bell: an open engine nozzle pointing up with a hot core inside
    bx, bz = 40.0, 40.0
    m.drum((bx, bz, -15), (bx, bz, 8), 20.0, P)
    n = 14

    def rg(r, h):
        return [Vector((bx + x, bz + z, h)) for x, z in ring2d(r, n)]
    outer = [rg(14, 7), rg(21, 24), rg(18.5, 24), rg(9, 11)]
    for a, b in zip(outer, outer[1:] + outer[:1]):
        vs_a, vs_b = [m.V(q) for q in a], [m.V(q) for q in b]
        col = S if a is not outer[2] else P
        for i in range(n):
            j = (i + 1) % n
            m.face([vs_a[i], vs_a[j], vs_b[j], vs_b[i]], col)
    m.cyl((bx, bz, 8), (bx, bz, 12.5), 8.5, GL, n=12)
    for i in range(3):
        a = i * 2.1 + 0.3
        m.beam((bx + 20 * math.cos(a), bz + 20 * math.sin(a), 24), (bx, bz, 24), 2.4, S)
    m.cyl((bx, bz, 22.5), (bx, bz, 27), 3.6, P, n=8)
    for a0, a1 in ((0.2, 1.7), (3.0, 4.1)):            # hammered shield plates round the can
        seg = 5
        rings = []
        for i in range(seg + 1):
            a = a0 + (a1 - a0) * i / seg
            c, s = math.cos(a), math.sin(a)
            hi = 8 + rng.uniform(-2, 5)
            rings.append([Vector((bx + c * 20, bz + s * 20, -12)), Vector((bx + c * 24.5, bz + s * 24.5, -12)),
                          Vector((bx + c * 23.5, bz + s * 23.5, hi)), Vector((bx + c * 21, bz + s * 21, hi))])
        m.loft(rings, P)
    # second core
    m.drum((76, 66, -12), (76, 66, 14), 11.0, S, n=12)
    m.cyl((76, 66, 14), (76, 66, 18), 7, P, n=10, r1=4)
    m.lamp((76, 66, 20.4), 3.0)
    m.tube([(76, 66, 6), (76, 40, 8), (58, 38, 2)], 4.0, P)
    m.tube([(68, 70, 2), (46, 72, 4), (42, 60, 0)], 3.2, S)
    m.tube([(82, 58, 0), (90, 40, 0), (80, 16, 4), (50, 14, 4), (44, 22, 0)], 2.6, P)
    # crooked radiator fins at the south-west corner
    for k, (x, z) in enumerate(((13, 70), (21, 76), (29, 82), (37, 87))):
        m.plate((x + 3, z + 4, 4), -0.75, [(-11, -0.9, 0.9, -1), (0, -0.9, 0.9, 3 - k), (11 - k, -0.9, 0.9, -2 + k)], S if k % 2 else P, t=12)
    m.tube([(12, 66, 2), (42, 92, 2), (54, 88, -2), (50, 70, -6)], 1.8, S)
    for x, z, dx, dz in ((24, 22, -1, -1), (20, 48, -1, 0), (86, 74, 1, .4), (60, 20, .3, -1)):
        m.spike((x, z, -3), (dx, dz, 0.2), 9, 3.2)
    m.lamp((60, 84, 3), 2.0)
    m.girder((60, 84, -12), (60, 84, 0), w=5, h=5)
    p.joint(0, 0, 'nz', (28, 24, -4))
    p.joint(1, 1, 'pz', (75, 74, -4))
    p.joint(0, 1, 'nx', (24, 56, -4))
    p.joint(1, 0, 'px', (84, 28, -6))
    p.hcyl((bx, bz, -15), (bx, bz, 24), 21)
    p.hcyl((76, 66, -12), (76, 66, 16), 11)
    p.hbox((50, 50, -12), (60, 60, 8))
    return p


def habitat_hulk():
    """3 x 4. Three old hull sections welded round a lit walkway: a drum, a cut ship bow, a tank."""
    p = Part('pirate_habitat_hulk', 'habitat_hulk-3x4', 3, 4)
    m, rng = p.m, p.rng
    # spine between the sockets
    m.girder((75, 6, -4), (75, 194, -4), w=14, h=12, t=2.2)
    m.tube([(70, 6, 4), (70, 56, 5), (62, 66, 5), (62, 112, 5), (73, 124, 5), (73, 194, 4)], 3.0, P)
    # A: a big drum on the +x side, torn open at its south end
    a0, a1 = (113, 18, -2), (116, 98, -2)
    m.drum(a0, a1, 25.0, P)
    m.wrap(a0, a1, 25.0, -20, 55, rng, S, seg=5)
    m.wrap(a0, (114, 56, -2), 25.0, -85, -15, rng, P, seg=5)
    for k, z in enumerate((104, 113, 121)):            # bare hoops of the torn end
        a = [math.radians(v) for v in range(-100 + 14 * k, 101 - 30 * k, 28)]
        m.tube([(116 + 24 * math.sin(v), z + rng.uniform(-1.5, 1.5), -2 + 24 * math.cos(v)) for v in a], 1.7, S, n=5, flanges=False)
    for v in (-62, 0, 50):
        x, h = 116 + 24 * math.sin(math.radians(v)), -2 + 24 * math.cos(math.radians(v))
        m.beam((x, 96, h), (x + rng.uniform(-2, 2), 104 + rng.uniform(6, 20), h - 1), 2.0, S)
    for z in (34, 48, 62, 76):
        m.lamp((100, z, 21.2), 1.8)
    # B: a cut-off ship bow on the -x side, skewed
    bow = [(27, 62), (44, 72), (58, 98), (56, 176), (40, 186), (14, 178), (8, 104), (14, 78)]
    hull_box(m, bow, -16, 13)
    m.scrap((33, 108, 13.6), 34, 38, rng, P, yaw=0.12, bend=3.0, n=4)
    m.scrap((36, 150, 13.4), 36, 30, rng, S, yaw=-0.1, bend=2.0)
    m.scrap((26, 130, 17.0), 26, 16, rng, P, yaw=0.5, bend=1.6)
    for x, z, dx, dz, L in ((27, 66, .1, -1, 18), (18, 74, -.6, -1, 14), (40, 72, .6, -1, 12),
                            (10, 108, -1, -.2, 8), (10, 130, -1, 0, 7), (10, 152, -1, .2, 8)):
        m.spike((x, z, 0), (dx, dz, 0.05), L, 4.0 if L > 10 else 3.0)
    for x, z in ((48, 106), (48, 120), (48, 134), (48, 148)):
        m.lamp((x, z, 16), 1.8)
    m.drum((20, 150, 18), (24, 172, 18), 9.0, P, n=10)
    m.box((19.5, 147.6, 19), (8, 1.2, 2.6), GL, yaw=-0.18)
    for x, z, tx in ((24, 166, -6), (30, 170, 5)):
        m.cyl((x, z, 20), (x + tx, z + 3, 44), 0.8, S, n=5)
    # C: a short tank lying across at the south-east
    c0, c1 = (86, 152, -3), (142, 164, -3)
    m.drum(c0, c1, 20.0, S)
    m.wrap(c0, (108, 156.7, -3), 20.0, -60, 60, rng, P, seg=5)
    m.wrap((120, 159, -3), c1, 20.0, -40, 85, rng, P, seg=5)
    for x in (104, 118):
        m.lamp((x, 156 + (x - 104) * 0.2, 19.4), 2.0)
    # ties between the three
    for q0, q1 in (((80, 36, -6), (92, 36, -6)), ((80, 82, -6), (92, 82, -6)), ((56, 116, -6), (70, 116, -6)),
                   ((56, 164, -6), (70, 164, -6)), ((80, 154, -6), (90, 154, -6)), ((120, 118, -8), (122, 144, -8))):
        m.girder(q0, q1, w=11, h=9)
    m.tube([(108, 120, 4), (100, 134, 8), (84, 132, 8), (73, 140, 8)], 3.4, S)
    m.tube([(46, 80, 4), (56, 62, 6), (68, 50, 6), (70, 30, 6)], 2.6, S)
    m.tube([(130, 100, -6), (142, 116, -4), (140, 148, -2)], 2.4, P)
    # salvaged solar frame, half stripped, in the north-west gap
    m.girder((72, 30, -4), (12, 26, -4), w=7, h=4)
    for x, d in ((20, 30), (34, 24), (52, 34)):
        m.scrap((x, 27, -0.6), 11, d, rng, P, yaw=rng.uniform(-0.08, 0.08), bend=0.8, n=2)
    m.lamp((12, 26, 2), 2.0)
    p.joint(1, 0, 'nz', (75, 10, -4), neck=False)
    p.joint(1, 3, 'pz', (75, 190, -4), neck=False)
    p.hcyl(a0, a1, 25)
    p.hbox((33, 127, -2), (44, 108, 28))
    p.hcyl(c0, c1, 20)
    p.hbox((75, 100, -4), (16, 190, 14))
    return p


def end_cap():
    """1 x 1. A torn-off raider prow used as a stopper: wedge, ram teeth."""
    p = Part('pirate_end_cap', 'end_cap-1x1', 1, 1)
    m, rng = p.m, p.rng
    hull_box(m, [(13, 40), (10, 24), (20, 13), (31, 12), (40, 26), (37, 40)], -11, 9)
    m.plate((16, 24, 9.6), math.pi / 2 - 0.45, [(-13, -5, 7, -1), (0, -7, 8, 2.5), (12, -3, 5, 0)], P, t=2)
    m.plate((34, 27, 9.0), math.pi / 2 + 0.4, [(-12, -6, 5, 0), (0, -7, 6, 2), (11, -4, 4, -1.5)], P, t=2)
    for x, z, dx, dz, L in ((18, 14, -.4, -1, 10), (26, 12, 0, -1, 9), (33, 14, .5, -1, 8), (11, 25, -1, -.4, 8), (39, 28, 1, -.2, 6)):
        m.spike((x, z, 0), (dx, dz, 0.05), L, 3.3)
    m.tube([(20, 38, 9), (20, 28, 12), (30, 22, 11)], 2.0, S)
    m.lamp((29, 32, 12.6), 2.2)
    p.joint(0, 0, 'pz', (25, 40, 0), neck=False)
    p.hbox((25, 28, -1), (28, 28, 20))
    return p


PARTS = {'core_outpost-2x2': core_outpost, 'landing_pad-2x3': landing_pad, 'survey_array-1x2': survey_array,
         'spine-1x2': spine, 'node_cross-1x1': node_cross, 'defense_mount-1x1': defense_mount,
         'storage_depot-2x2': storage_depot, 'reactor-2x2': reactor, 'habitat_hulk-3x4': habitat_hulk,
         'end_cap-1x1': end_cap}


# ---------------------------------------------------------------- scene
def finish(mesh, name, colored, location=(0, 0, 0)):
    bm = mesh.bm
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.faces.ensure_lookup_table()
    codes = [f[mesh.lay] or P for f in bm.faces]
    bm.faces.layers.int.remove(mesh.lay)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    if colored:
        ca = me.color_attributes.new('Attribute', 'BYTE_COLOR', 'CORNER')
        for poly, code in zip(me.polygons, codes):
            for li in poly.loop_indices:
                ca.data[li].color = RGBA[code]
        me.color_attributes.active_color = ca
    ob = bpy.data.objects.new(name, me)
    ob.location = location
    return ob


def check_bounds(p, ob, off):
    for v in ob.data.vertices:
        x, z = v.co.x + off[0], -v.co.y + off[1]
        assert -0.01 <= x <= p.W * G + 0.01 and -0.01 <= z <= p.D * G + 0.01, \
            (p.name, ob.name, 'outside the footprint', round(x, 1), round(z, 1))


def empty(coll, parent, name, location, rot_z=0.0):
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = 'ARROWS'
    e.empty_display_size = 6.0
    e.location = location
    e.rotation_euler = (0, 0, rot_z)
    coll.objects.link(e)
    e.parent = parent


def build(folder):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    p = PARTS[folder]()
    path = os.path.join(OUT, folder, folder)
    if not FORCE:
        for ext in ('.blend', '.glb'):
            if os.path.exists(path + ext):
                raise RuntimeError(f'REFUSED: {path + ext} exists (use --force)')
    coll = bpy.data.collections.new(COLL)
    bpy.context.scene.collection.children.link(coll)
    ob = finish(p.m, p.name, True)
    coll.objects.link(ob)
    objs = [ob]
    check_bounds(p, ob, (0, 0))
    for i, h in enumerate(p.hits):
        hob = finish(h, f'{p.name}-hitbox{i + 1}-convcolonly', False)
        coll.objects.link(hob)
        check_bounds(p, hob, (0, 0))
    for origin, sm in p.spins:
        sob = finish(sm, f'{p.name}-spin', True, (origin[0], -origin[1], origin[2]))
        coll.objects.link(sob)
        sob.parent = ob
        objs.append(sob)
        check_bounds(p, sob, origin)
    for suffix, xm in getattr(p, 'extra', []):   # child meshes with their own name (the Corsair rock)
        xob = finish(xm, p.name + suffix, True)
        coll.objects.link(xob)
        xob.parent = ob
        objs.append(xob)
        check_bounds(p, xob, (0, 0))
    counts = {}
    for cx, cz, face in p.socks:
        counts[face] = counts.get(face, 0) + 1
        empty(coll, ob, f'SOCK_{p.name}_{face}_{counts[face]}', ((cx + 0.5) * G, -(cz + 0.5) * G, 0.0), FACE_ROT[face])
    for loc, size, pos in p.hards:
        empty(coll, ob, f'HardpointEmpty_{p.name}_{loc}_{size}', (pos[0], -pos[1], pos[2]))
    tris = 0
    for o in objs:
        o.data.calc_loop_triangles()
        tris += len(o.data.loop_triangles)
    assert tris < MAX_TRIS, (p.name, 'triangles', tris)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=path + '.blend')
    bpy.ops.export_scene.gltf(filepath=path + '.glb', export_format='GLB', export_yup=True)
    print(f'MADE {p.name} {folder} tris={tris} hitboxes={len(p.hits)} sockets={len(p.socks)}')


if __name__ == '__main__':   # the clan kits (build_maelstrom_station.py, ...) import the helpers
    for folder in PARTS:
        if ONLY is None or folder.startswith(ONLY):
            build(folder)

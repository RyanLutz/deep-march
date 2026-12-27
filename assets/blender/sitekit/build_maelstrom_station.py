"""Maelstrom Syndicate station module kit: one .blend and one .glb per module folder.

  /Applications/Blender.app/Contents/MacOS/Blender -b --python-exit-code 1 \
      --python assets/blender/sitekit/build_maelstrom_station.py -- [--force] [--only <part>]

Same footprints, sockets and file rules as build_pirate_station.py (its helpers are used here).
Look: gunmetal industry, every part mirrored or four-fold symmetric, no windows, red lenses and
lines at even spacing, coils, capacitor banks, cables, jamming arrays.
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_pirate_station as kit
from build_pirate_station import P, S, GL, UP, G, Vector, ring2d

kit.OUT = os.path.join(kit.ROOT, 'content', 'station_modules', 'maelstrom_syndicate')
kit.COLL = 'Maelstrom Station Parts'
OUTWARD = {'nz': (0, -1, 0), 'pz': (0, 1, 0), 'nx': (-1, 0, 0), 'px': (1, 0, 0)}


# ---------------------------------------------------------------- shapes
def poly(cx, cz, r, n=8, a0=math.pi / 8):
    return [(cx + x, cz + z) for x, z in ring2d(r, n, a0)]


def rect(cx, cz, w, d, c=4.0):
    """Plan rectangle with cut corners."""
    x, z = w / 2, d / 2
    return [(cx + a, cz + b) for a, b in ((-x + c, -z), (x - c, -z), (x, -z + c), (x, z - c),
                                          (x - c, z), (-x + c, z), (-x, z - c), (-x, -z + c))]


def hull(m, pts, h0, h1, color=P, cap=None, ch=2.0):
    """Armoured block: one closed loft with a chamfer at the top and the bottom."""
    cx = sum(p[0] for p in pts) / len(pts)
    cz = sum(p[1] for p in pts) / len(pts)

    def ring(inset, h):
        out = []
        for x, z in pts:
            d = math.hypot(x - cx, z - cz)
            k = max(d - inset, 0.0) / d
            out.append(Vector((cx + (x - cx) * k, cz + (z - cz) * k, h)))
        return out
    m.loft([ring(ch * 1.4, h0), ring(0, h0 + ch), ring(0, h1 - ch), ring(ch * 1.4, h1)], color, cap or color)


def line(m, p0, p1, w=1.2):
    """Thin red glow line lying on a surface."""
    m.beam(p0, p1, w, GL, b=0.7)


def lens(m, p, r=1.6):
    """Camera lens: dark collar, red disc on top. p = centre of the collar base."""
    p = Vector(p)
    m.cyl(p, p + UP * 1.2, r * 1.6, S, n=8)
    m.cyl(p + UP * 0.9, p + UP * 1.8, r, GL, n=8)


def eye(m, p, out, r=1.8):
    """Lens that looks sideways."""
    p, out = Vector(p), Vector(out).normalized()
    m.cyl(p, p + out * 1.4, r * 1.6, S, n=8)
    m.cyl(p + out * 1.1, p + out * 2.0, r, GL, n=8)


def coil(m, p0, p1, r, turns=6, glow=True):
    """High voltage coil: dark core, even windings, end flanges, a red ring at the middle."""
    p0, p1 = Vector(p0), Vector(p1)
    d = (p1 - p0).normalized()
    L = (p1 - p0).length
    m.cyl(p0, p1, r * 0.62, S, n=10)
    for i in range(turns):
        t = L * (i + 0.5) / turns
        half = L / turns * 0.27
        m.cyl(p0 + d * (t - half), p0 + d * (t + half), r, P, n=10)
    if glow:                                              # one thin red ring at the middle
        m.cyl(p0 + d * (L / 2 - 0.7), p0 + d * (L / 2 + 0.7), r * 1.08, GL, n=10)
    for a, b in ((0, 2.0), (L - 2.0, L)):
        m.cyl(p0 + d * a, p0 + d * b, r * 1.2, S, n=10)


def cap_can(m, x, z, h0, h1, r):
    """One capacitor can of a bank."""
    m.cyl((x, z, h0), (x, z, h1), r, P, n=10)
    m.cyl((x, z, h1 - 3.2), (x, z, h1 - 1.6), r + 0.7, S, n=10)
    m.cyl((x, z, h1), (x, z, h1 + 1.2), r * 0.62, S, n=10, r1=r * 0.45)
    m.cyl((x, z, h1 + 1.0), (x, z, h1 + 1.9), r * 0.25, GL, n=6)


def tooth(m, base, out, length, w, t=2.4, color=S):
    """Flat serration blade."""
    base, out = Vector(base), Vector(out).normalized()
    side = out.cross(UP).normalized()
    root = [base + side * a + UP * b for a, b in ((-w / 2, -t / 2), (w / 2, -t / 2), (w / 2, t / 2), (-w / 2, t / 2))]
    m.loft([root, [base + out * length + side * w * 0.3]], color)


def mast(m, x, z, h0, h1, arm, yaw=0.0):
    """Jamming mast: three dipole crossbars with tip rods, a lens on top."""
    ca, sa = math.cos(yaw), math.sin(yaw)
    m.cyl((x, z, h0), (x, z, h0 + 3), 3.4, S, n=8, r1=2.4)
    m.cyl((x, z, h0), (x, z, h1), 1.1, S, n=6)
    for k, f in enumerate((0.45, 0.68, 0.9)):
        h = h0 + (h1 - h0) * f
        a = arm * (1.0 - 0.2 * k)
        m.beam((x - a * ca, z - a * sa, h), (x + a * ca, z + a * sa, h), 1.1, P)
        for s in (-a, a):
            m.beam((x + s * ca, z + s * sa, h - 2.4), (x + s * ca, z + s * sa, h + 2.4), 0.9, P)
    m.cyl((x, z, h1), (x, z, h1 + 1.4), 1.5, GL, n=6)


class Part(kit.Part):
    def joint(self, cx, cz, face, inner=None):
        """The kit flange, and a neck that is symmetric about the socket axis."""
        kit.Part.joint(self, cx, cz, face, (0, 0, 0), neck=False)
        if inner is None:
            return
        out = Vector(OUTWARD[face])
        side = out.cross(UP)
        end = Vector(((cx + 0.5) * G, (cz + 0.5) * G, 0)) + out * 20.0
        inner = Vector(inner)
        if (inner - end).dot(out) > -2:
            return
        m = self.m
        m.beam(inner, end, 9.0, S, b=8.0)
        for sgn in (-1, 1):
            m.tube([inner + side * sgn * 7.5 - UP, end + side * sgn * 7.5 - UP], 1.9, P, n=6)
        length = (end - inner).length
        n = max(1, int(length // 9))
        for i in range(n):
            c = inner.lerp(end, (i + 0.5) / n)
            m.beam(c - side * 9.8, c + side * 9.8, 2.4, P, b=3.0)
        line(m, inner + UP * 4.2, end + UP * 4.2, 0.9)


# ---------------------------------------------------------------- parts
def core_outpost():
    """2 x 2. Four-fold: a command capacitor drum, four coil arms to the sockets, four jamming masts."""
    p = Part('maelstrom_core_outpost', 'core_outpost-2x2', 2, 2)
    m = p.m
    hull(m, poly(50, 50, 36), -12, 4, P, S)
    hull(m, poly(50, 50, 24), 3, 13, S, S)
    hull(m, poly(50, 50, 17), 12, 20, P, P)
    coil(m, (50, 50, 19), (50, 50, 35), 9.0, turns=5)
    lens(m, (50, 50, 35), 4.2)
    for i in range(4):
        a = math.pi / 2 * i

        def q(x, z, h):
            dx, dz = x - 50, z - 50
            return (50 + dx * math.cos(a) - dz * math.sin(a), 50 + dx * math.sin(a) + dz * math.cos(a), h)
        # coil pair beside the drum, on the deck
        coil(m, q(36, 26, 7), q(64, 26, 7), 4.2, turns=7, glow=True)
        # red line from the drum to the rim, over the deck
        line(m, q(50, 34, 13.3), q(50, 30, 4.6))
        # corner: serrated blades and a jamming mast
        hull(m, [q(x, z, 0)[:2] for x, z in rect(19, 19, 17, 17)], -8, 6, P, S)
        line(m, q(23, 23, 3), q(30, 30, 4.6), 1.6)
        mast(m, *q(18, 18, 0)[:2], 6, 40, 8.0, a - math.pi / 4)
        for x, z, dx, dz in ((11, 18, -1, 0), (11, 24, -1, 0), (18, 11, 0, -1), (24, 11, 0, -1)):
            b = q(x, z, -1)
            o = q(50 + dx, 50 + dz, 0)
            tooth(m, b, (o[0] - 50, o[1] - 50, 0), 8.0, 5.0)
        # cables from the drum to the corner block
        for off in (-3.5, 3.5):
            m.tube([q(39 + off, 39 - off, 14), q(30 + off, 30 - off, 15), q(21 + off * 0.6, 21 - off * 0.6, 6)],
                   1.3, S, n=6, flanges=False)
        lens(m, q(50, 30.5, 4), 1.6)
    p.joint(0, 0, 'nz', (27, 27, 0))
    p.joint(1, 0, 'px', (73, 27, 0))
    p.joint(1, 1, 'pz', (73, 73, 0))
    p.joint(0, 1, 'nx', (27, 73, 0))
    p.hbox((50, 50, -1), (62, 62, 22))
    p.hcyl((50, 50, 9), (50, 50, 36), 17)
    return p


def landing_pad():
    """2 x 3. Open mirrored deck on girders, serrated side rails, a capacitor house at the back."""
    p = Part('maelstrom_landing_pad', 'landing_pad-2x3', 2, 3)
    m = p.m
    for x in (16, 36, 64, 84):
        m.girder((x, 8, -12), (x, 112, -12), w=6, h=5, bay=28)
    for side in (-1, 1):
        for i, z in enumerate((20, 46, 72, 98)):          # deck plates, two rows with a slot between
            hull(m, rect(50 + side * 19, z, 34, 24, 3), -9, -5.5, P if i % 2 == 0 else S, ch=1.0)
        hull(m, rect(50 + side * 40, 60, 7, 98, 2), -9, -1, S)                # side rail
        for z in range(16, 109, 13):
            tooth(m, (50 + side * 43, z, -4), (side, 0, 0.15), 6.5, 7.0)
        for z in range(22, 104, 20):
            lens(m, (50 + side * 40, z, -1.4), 1.5)
        line(m, (50 + side * 30, 12, -5.2), (50 + side * 30, 106, -5.2))
        # guide posts at the mouth, clear of the lane
        hull(m, rect(50 + side * 40, 10, 9, 9, 2), -9, 8, P, S)
        lens(m, (50 + side * 40, 10, 8), 2.0)
        eye(m, (50 + side * 40, 5.5, 2), (0, -1, 0))
    for z in (24, 44, 64, 84):                              # approach chevrons
        for side in (-1, 1):
            line(m, (50, z, -5.0), (50 + side * 11, z + 9, -5.0), 1.6)
    m.tube([(50, 10, -8), (50, 112, -8)], 2.6, S)
    # capacitor house across the back
    hull(m, rect(50, 129, 84, 26, 7), -12, 6, P, S)
    for side in (-1, 1):
        for i in range(3):
            cap_can(m, 50 + side * (10 + 11 * i), 126, 5, 17, 4.6)
        coil(m, (50 + side * 7, 137, 9), (50 + side * 38, 137, 9), 3.6, turns=6, glow=False)
        mast(m, 50 + side * 38, 120, 5, 34, 5.0)
        m.tube([(50 + side * 32, 116, -4), (50 + side * 32, 108, -10), (50 + side * 20, 100, -12)], 1.8, P)
    hull(m, rect(50, 123, 8, 14, 2), 5, 11, S)
    lens(m, (50, 123, 11), 2.6)
    line(m, (13, 116.4, 6.1), (87, 116.4, 6.1))
    p.joint(0, 2, 'pz', (25, 138, -2))
    p.joint(1, 2, 'pz', (75, 138, -2))
    p.joint(0, 2, 'nx')
    p.joint(1, 2, 'px')
    p.hbox((50, 59, -9), (84, 104, 8))
    p.hbox((50, 129, -3), (84, 26, 18))
    return p


def survey_array():
    """1 x 2. A turning jamming array (two mirrored paddle banks) on a braced mast over a driver block."""
    p = Part('maelstrom_survey_array', 'survey_array-1x2', 1, 2)
    m = p.m
    hull(m, rect(25, 72, 30, 30, 8), -12, 3, P, S)
    for side in (-1, 1):
        coil(m, (25 + side * 9, 60, 7), (25 + side * 9, 84, 7), 4.4, turns=5)
        tooth(m, (25 + side * 14, 66, -3), (side, 0, 0), 8, 7)
        tooth(m, (25 + side * 14, 78, -3), (side, 0, 0), 8, 7)
        m.tube([(25 + side * 9, 60, 3), (25 + side * 9, 50, 0), (25 + side * 4, 34, -4)], 1.6, P, n=6)
    lens(m, (25, 72, 3), 2.8)
    m.girder((25, 58, -8), (25, 36, -8), w=10, h=7)
    hull(m, poly(25, 32, 13), -14, -5, S, P)
    for k in range(3):
        a = math.pi / 2 + 2 * math.pi * k / 3
        m.beam((25 + 16 * math.cos(a), 32 + 16 * math.sin(a), -9), (25, 32, 12), 2.2, S)
        m.cyl((25 + 16 * math.cos(a), 32 + 16 * math.sin(a), -13), (25 + 16 * math.cos(a), 32 + 16 * math.sin(a), -7), 3, P, n=8)
    coil(m, (25, 32, -6), (25, 32, 14), 5.0, turns=5)
    origin = (25.0, 32.0, 0.0)
    sp = kit.Mesh(origin)
    p.spins.append((origin, sp))
    hull(sp, poly(25, 32, 7), 14, 19, S, P, ch=1.2)
    sp.beam((3, 32, 17), (47, 32, 17), 2.6, S)
    for side in (-1, 1):
        for i, x in enumerate((9, 14.5, 20)):
            px = 25 + side * x
            hull(sp, rect(px, 32, 3.2, 30 - 4 * i, 0.8), 18, 23, P, S, ch=0.7)
            line(sp, (px, 32 - 12 + 2 * i, 23.2), (px, 32 + 12 - 2 * i, 23.2), 0.9)
    mast(sp, 25, 32, 19, 40, 8.0)
    p.joint(0, 1, 'pz', (25, 85, -2))
    p.hbox((25, 72, -4), (28, 30, 16))
    p.hcyl((25, 32, -14), (25, 32, 26), 21)
    return p


def spine():
    """1 x 2. A girder with a central coil and mirrored cable bundles and capacitor cans."""
    p = Part('maelstrom_spine_2', 'spine-1x2', 1, 2)
    m = p.m
    m.girder((25, 6, -2), (25, 94, -2), w=18, h=12, t=2.2)
    coil(m, (25, 30, 8), (25, 70, 8), 7.0, turns=7)
    for side in (-1, 1):
        m.tube([(25 + side * 6, 6, 6), (25 + side * 6, 18, 8), (25 + side * 13, 28, 8),
                (25 + side * 13, 72, 8), (25 + side * 6, 82, 8), (25 + side * 6, 94, 6)], 1.9, P, n=6)
        for z in (36, 50, 64):
            cap_can(m, 25 + side * 20, z, -8, 5, 4.0)
            m.beam((25 + side * 8, z, -4), (25 + side * 18, z, -4), 3.0, S)
        line(m, (25 + side * 13, 36, 10.1), (25 + side * 13, 64, 10.1), 1.0)
    for z in (18, 82):
        hull(m, rect(25, z, 24, 8, 2.5), -9, 5, S, P, ch=1.2)
        lens(m, (25, z, 5), 2.0)
    p.joint(0, 0, 'nz', (25, 12, 0))
    p.joint(0, 1, 'pz', (25, 88, 0))
    p.hbox((25, 50, 0), (20, 90, 16))
    p.hcyl((25, 30, 8), (25, 70, 8), 8.4)
    return p


def node_cross():
    """1 x 1. A switching drum: four cable arms, four corner capacitors."""
    p = Part('maelstrom_node_cross', 'node_cross-1x1', 1, 1)
    m = p.m
    hull(m, poly(25, 25, 14.5), -12, 9, P, S)
    hull(m, poly(25, 25, 8), 8, 14, S, P, ch=1.4)
    lens(m, (25, 25, 14), 3.2)
    for sx in (-1, 1):
        for sz in (-1, 1):
            cap_can(m, 25 + sx * 13.5, 25 + sz * 13.5, -8, 11, 3.8)
            tooth(m, (25 + sx * 16, 25 + sz * 16, -2), (sx, sz, 0), 9, 4.5)
    for face, pt in (('nz', (25, 13, 0)), ('px', (37, 25, 0)), ('pz', (25, 37, 0)), ('nx', (13, 25, 0))):
        d = Vector(OUTWARD[face])
        line(m, Vector((25, 25, 9.2)) + d * 7.5, Vector((25, 25, 9.2)) + d * 12.5, 1.4)
        p.joint(0, 0, face, pt)
    p.hcyl((25, 25, -12), (25, 25, 14), 14)
    return p


def defense_mount():
    """1 x 1. An empty round turret base on a coil pedestal behind a forked, serrated shield."""
    p = Part('maelstrom_defense_mount', 'defense_mount-1x1', 1, 1)
    m = p.m
    coil(m, (25, 25, -12), (25, 25, 12), 10.0, turns=5)
    hull(m, poly(25, 25, 14), 11, 18, P, S)
    m.cyl((25, 25, 18), (25, 25, 20), 9.5, P, n=12)
    m.cyl((25, 25, 19.6), (25, 25, 20.6), 6.5, S, n=12)
    for i in range(8):
        a = math.pi / 4 * i + math.pi / 8
        m.cyl((25 + 8 * math.cos(a), 25 + 8 * math.sin(a), 20), (25 + 8 * math.cos(a), 25 + 8 * math.sin(a), 21), 0.9, S, n=6)
    for side in (-1, 1):                                  # forked prow, away from the socket
        hull(m, [(25 + side * x, z) for x, z in ((6, 14), (8, 3), (13, 2), (21, 14), (18, 22))], -4, 9, P, S)
        line(m, (25 + side * 10, 5, 9.2), (25 + side * 14, 16, 9.2))
        for z in (7, 13):
            tooth(m, (25 + side * (13 + (z - 2) * 0.62), z, 2), (side, -0.5, 0), 4.5, 4.0)
        eye(m, (25 + side * 10.5, 2.6, 2), (0, -1, 0), 1.5)
        m.tube([(25 + side * 11, 30, 10), (25 + side * 18, 34, 6), (25 + side * 8, 40, 2)], 1.7, S, n=6)
    p.hards.append(('hp_top', 'large', (25, 25, 22)))
    p.joint(0, 0, 'pz', (25, 34, 0))
    p.hcyl((25, 25, -12), (25, 25, 18), 14)
    p.hbox((25, 11, 2), (40, 14, 14))
    return p


def storage_depot():
    """2 x 2. Four-fold: sealed data and cargo vaults in a girder cross around a hub."""
    p = Part('maelstrom_storage_depot', 'storage_depot-2x2', 2, 2)
    m = p.m
    posts = [(14, 14), (86, 14), (86, 86), (14, 86)]
    for i, a in enumerate(posts):
        b = posts[(i + 1) % 4]
        m.girder((a[0], a[1], -13), (b[0], b[1], -13), w=6, h=4, bay=15)
    for sx in (-1, 1):
        for sz in (-1, 1):
            cx, cz = 50 + sx * 21, 50 + sz * 21
            hull(m, rect(cx, cz, 30, 30, 6), -12, 9, P, S)
            for k in (-7, 0, 7):                            # cooling ribs on the lid
                hull(m, rect(cx + k, cz, 3.0, 22, 0.8), 8, 11, P, P, ch=0.6)
            for k in (-3.5, 3.5):
                line(m, (cx + k, cz - 9, 9.2), (cx + k, cz + 9, 9.2), 1.0)
            lens(m, (cx + sx * 11.5, cz + sz * 11.5, 9), 1.8)
            for t in (-8, 0, 8):
                tooth(m, (cx + sx * 15, cz + t, -2), (sx, 0, 0), 6, 5)
                tooth(m, (cx + t, cz + sz * 15, -2), (0, sz, 0), 6, 5)
    hull(m, poly(50, 50, 10), -10, 16, S, P)
    coil(m, (50, 50, 15), (50, 50, 29), 6.0, turns=5)
    lens(m, (50, 50, 29), 3.0)
    for dx, dz in ((1, 0), (-1, 0), (0, 1), (0, -1)):      # cables from the hub down the lanes
        for off in (-2.5, 2.5):
            m.tube([(50 + dx * 8 + dz * off, 50 + dz * 8 + dx * off, 12),
                    (50 + dx * 18 + dz * off, 50 + dz * 18 + dx * off, 4),
                    (50 + dx * 36 + dz * off, 50 + dz * 36 + dx * off, 1)], 1.4, P, n=6, flanges=False)
    p.joint(0, 0, 'nz', (27, 22, -4))
    p.joint(1, 0, 'px', (78, 27, -4))
    p.joint(1, 1, 'pz', (73, 78, -4))
    p.joint(0, 1, 'nx', (22, 73, -4))
    p.hbox((50, 50, -2), (74, 74, 26))
    return p


def reactor():
    """2 x 2. Four-fold: a ring torus of coils round a red core, capacitor banks on the diagonals."""
    p = Part('maelstrom_reactor', 'reactor-2x2', 2, 2)
    m = p.m
    hull(m, poly(50, 50, 36), -14, -4, S, S)
    hull(m, poly(50, 50, 14), -5, 8, P, S)
    m.cyl((50, 50, 8), (50, 50, 10), 8.5, GL, n=12)
    for k in range(3):                                    # guard bars over the core
        a = math.pi * k / 3
        m.beam((50 - 12 * math.cos(a), 50 - 12 * math.sin(a), 11), (50 + 12 * math.cos(a), 50 + 12 * math.sin(a), 11), 1.6, S)
    m.cyl((50, 50, 10.5), (50, 50, 14), 3.0, P, n=8)
    n = 8
    pts = [(50 + 27 * math.cos(2 * math.pi * i / n + math.pi / n), 50 + 27 * math.sin(2 * math.pi * i / n + math.pi / n)) for i in range(n)]
    for i in range(n):                                    # octagon of coils
        a, b = Vector((*pts[i], 2)), Vector((*pts[(i + 1) % n], 2))
        coil(m, a.lerp(b, 0.12), a.lerp(b, 0.88), 6.2, turns=3)
        hull(m, poly(a.x, a.y, 5), -6, 9, P, S, ch=1.2)
        lens(m, (a.x, a.y, 9), 1.5)
    for i in range(4):
        a = math.pi / 2 * i + math.pi / 4
        u, v = Vector((math.cos(a), math.sin(a), 0)), Vector((-math.sin(a), math.cos(a), 0))
        c = Vector((50, 50, 0))
        for off in (-5.5, 5.5):
            q = c + u * 41 + v * off
            cap_can(m, q.x, q.y, -12, 9, 4.8)
            m.tube([q - u * 4 + UP * 4, c + u * 30 + v * off + UP * 12, c + u * 13 + v * off * 0.6 + UP * 4], 1.6, P, n=6, flanges=False)
        line(m, c + u * 29 + UP * -3.6, c + u * 37 + UP * -3.6, 1.6)
    p.joint(0, 0, 'nz', (28, 28, -4))
    p.joint(1, 1, 'pz', (72, 72, -4))
    p.joint(0, 1, 'nx', (28, 72, -4))
    p.joint(1, 0, 'px', (72, 28, -4))
    p.hcyl((50, 50, -14), (50, 50, 14), 33)
    return p


def habitat_hulk():
    """3 x 4. A dead orbital factory: a central process spine and two mirrored sealed crew blocks."""
    p = Part('maelstrom_habitat_hulk', 'habitat_hulk-3x4', 3, 4)
    m = p.m
    cx = 75.0
    m.beam((cx, 6, -6), (cx, 194, -6), 20, S, b=12)
    for z in (48, 100, 152):
        coil(m, (cx, z - 18, 8), (cx, z + 18, 8), 10.0, turns=3)
    for z in (22, 74, 126, 178):
        hull(m, poly(cx, z, 11), -10, 12, P, S)
        lens(m, (cx, z, 12), 3.0)
    for side in (-1, 1):
        x = cx + side * 45
        for z in (50, 100, 150):
            hull(m, rect(x, z, 40, 44, 9), -16, 8, P, S, ch=3)
            hull(m, rect(x, z, 24, 30, 6), 7, 15, P, P)
            for k in (-7, 7):                               # heat fins
                hull(m, rect(x, z + k, 20, 2.6, 0.8), 14, 18.5, S, S, ch=0.6)
            for k in (0,):
                line(m, (x - 9, z + k, 15.2), (x + 9, z + k, 15.2), 1.2)
            for dz in (-15, 15):
                lens(m, (x + side * 15, z + dz, 8), 1.8)
            for dz in (-10, 10):
                tooth(m, (x + side * 20, z + dz, -4), (side, 0, 0), 9, 8)
            m.beam((cx + side * 9, z, -6), (x - side * 18, z, -6), 11, S, b=9)
            m.tube([(cx + side * 8, z + 14, 6), (cx + side * 18, z + 14, 12), (x - side * 14, z + 14, 9)], 2.2, S, n=6, flanges=False)
        for z in (75, 125):                                # links between the blocks
            for dx in (-10, 10):
                m.cyl((x + dx, z - 4, 0), (x + dx, z + 4, 0), 4.0, S, n=8)
            cap_can(m, x, z, -12, 3, 4.6)
        for z, d in ((22, -1), (178, 1)):                  # forked end jaws with a mast
            hull(m, [(x + side * a, z + d * b) for a, b in ((-12, -8), (12, -8), (14, 6), (2, 18), (-6, 4))], -10, 4, P, S)
            line(m, (x + side * 1, z + d * -5, 4.2), (x + side * 4, z + d * 11, 4.2))
            if d < 0:
                mast(m, x - side * 3, z - d * 2, 3, 34, 7.0)
            else:
                lens(m, (x, z - d * 2, 4), 2.6)
    p.joint(1, 0, 'nz', (cx, 14, -4))
    p.joint(1, 3, 'pz', (cx, 186, -4))
    for side in (-1, 1):
        p.hbox((cx + side * 45, 100, -1), (40, 150, 30))
    p.hbox((cx, 100, -1), (22, 188, 22))
    return p


def end_cap():
    """1 x 1. A forked serrated prow with a lens in the fork."""
    p = Part('maelstrom_end_cap', 'end_cap-1x1', 1, 1)
    m = p.m
    hull(m, rect(25, 33, 30, 16, 5), -10, 8, P, S)
    for side in (-1, 1):
        hull(m, [(25 + side * x, z) for x, z in ((4, 30), (6, 3), (10, 3), (17, 28), (15, 34))], -6, 5, P, S)
        line(m, (25 + side * 8, 8, 5.2), (25 + side * 10.5, 27, 5.2))
        for z in (10, 17, 24):
            tooth(m, (25 + side * (9.5 + (z - 3) * 0.28), z, -1), (side, -0.55, 0), 5.5, 4.5)
        m.tube([(25 + side * 9, 38, 8), (25 + side * 9, 31, 12), (25 + side * 9, 24, 5)], 1.6, S, n=6, flanges=False)
    coil(m, (16, 34, 11), (34, 34, 11), 3.4, turns=5)
    lens(m, (25, 27, 8), 3.0)
    eye(m, (25, 25.4, 0), (0, -1, 0), 2.4)
    p.joint(0, 0, 'pz', (25, 40, 0))
    p.hbox((25, 25, -1), (30, 30, 20))
    return p


kit.PARTS = {'core_outpost-2x2': core_outpost, 'landing_pad-2x3': landing_pad, 'survey_array-1x2': survey_array,
             'spine-1x2': spine, 'node_cross-1x1': node_cross, 'defense_mount-1x1': defense_mount,
             'storage_depot-2x2': storage_depot, 'reactor-2x2': reactor, 'habitat_hulk-3x4': habitat_hulk,
             'end_cap-1x1': end_cap}

_finish = kit.finish


def finish(mesh, name, colored, location=(0, 0, 0)):
    """Smooth shading with the hard edges marked sharp (visual meshes only)."""
    ob = _finish(mesh, name, colored, location)
    if colored:
        ob.data.shade_smooth()
        ob.data.set_sharp_from_angle(angle=math.radians(35))
    return ob


kit.finish = finish

if __name__ == '__main__':
    for folder in kit.PARTS:
        if kit.ONLY is None or folder.startswith(kit.ONLY):
            kit.build(folder)

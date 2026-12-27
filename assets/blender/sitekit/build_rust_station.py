"""Rust Warlords station module kit: one .blend and one .glb per module folder.

  /Applications/Blender.app/Contents/MacOS/Blender -b --python-exit-code 1 \
      --python assets/blender/sitekit/build_rust_station.py -- [--force] [--only <part>]

Same footprints, sockets and file rules as build_pirate_station.py (its helpers are used here).
Look: a welded scrap fort. Palisade walls of slab plate with posts and spikes, cranes, chains,
containers, pipes, exhaust stacks and plows.
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_pirate_station as kit
from build_pirate_station import P, S, GL, UP, Vector, ring2d, hull_box, container

kit.OUT = os.path.join(kit.ROOT, 'content', 'station_modules', 'rust_warlords')
kit.COLL = 'Rust Station Parts'


# ---------------------------------------------------------------- shapes
def wall(m, pts, h0, h1, rng, t=4.0, seg=13.0, spikes=True):
    """Welded palisade along a plan polyline: uneven slabs, a post at each weld, spikes outward
    (to the right of the travel direction)."""
    for a, b in zip(pts, pts[1:]):
        a, b = Vector((a[0], a[1], 0)), Vector((b[0], b[1], 0))
        d = b - a
        n = max(1, round(d.length / seg))
        u = d.normalized()
        out = Vector((u.y, -u.x, 0))
        yaw = math.atan2(u.y, u.x)
        for i in range(n):
            c = a + d * ((i + 0.5) / n)
            top = h1 + rng.uniform(-2.5, 2.5)
            col = P if rng.random() < 0.72 else S
            off = out * rng.uniform(-0.5, 0.5)
            m.box((c.x + off.x, c.y + off.y, (h0 + top) / 2), (d.length / n - 0.6, t, top - h0), col, yaw=yaw, k=0.94)
            if spikes and i % 2 == 0:
                m.spike((c.x + out.x * t / 2, c.y + out.y * t / 2, top - 3), (out.x, out.y, 0.35), 6.5, 1.8)
        for i in range(n + 1):
            c = a + d * (i / n)
            m.cyl((c.x, c.y, h0), (c.x, c.y, h1 + 2.5), 1.7, S, n=6)


def chain(m, p0, p1, sag, r=2.0, color=S):
    """Hanging chain of alternate flat and upright links."""
    p0, p1 = Vector(p0), Vector(p1)
    n = max(3, int((p1 - p0).length / (r * 1.7)))
    for i in range(n):
        t = (i + 0.5) / n
        c = p0.lerp(p1, t) - UP * sag * 4 * t * (1 - t)
        along = (p1 - p0).normalized() - UP * sag * 4 * (1 - 2 * t) / (p1 - p0).length
        along.normalize()
        side = along.cross(UP).normalized()
        flat = side if i % 2 else along.cross(side)
        normal = along.cross(flat)
        rings = []
        for k in range(7):
            a = 2 * math.pi * k / 6
            radial = along * math.cos(a) + flat * math.sin(a)
            centre = c + along * math.cos(a) * r * 1.2 + flat * math.sin(a) * r * 0.75
            rings.append([m.V(centre + x) for x in (radial * 0.45, normal * 0.45, -radial * 0.45, -normal * 0.45)])
        for x, y in zip(rings, rings[1:]):
            for j in range(4):
                m.face([x[j], x[(j + 1) % 4], y[(j + 1) % 4], y[j]], color)


def crane(m, x, z, h0, h1, tip, hook=True):
    """Lattice tower, a jib to `tip`, a counterweight, a chain and a hook."""
    top = Vector((x, z, h1))
    tip = Vector(tip)
    for dx, dz in ((-4, -4), (4, -4), (4, 4), (-4, 4)):
        m.beam((x + dx, z + dz, h0), (x + dx * 0.55, z + dz * 0.55, h1), 1.6, S)
    for f in (0.35, 0.7):
        k = 4 - 1.8 * f
        h = h0 + (h1 - h0) * f
        for i, (a, b) in enumerate(((-k, -k), (k, -k), (k, k), (-k, k))):
            c, d = ((k, -k), (k, k), (-k, k), (-k, -k))[i]
            m.beam((x + a, z + b, h), (x + c, z + d, h), 1.0, S)
    m.cyl((x, z, h1 - 1), (x, z, h1 + 3), 4.0, P, n=8)
    back = (top - tip)
    back.z = 0
    back.normalize()
    m.girder(top + UP, tip, w=4.5, h=3.5, t=1.0, bay=8)
    m.box((x + back.x * 9, z + back.y * 9, h1 + 1), (7, 6, 6), P, yaw=math.atan2(back.y, back.x))
    m.beam(top + UP, (x + back.x * 9, z + back.y * 9, h1 + 1), 2.2, S)
    if hook:
        drop = tip - UP * min(16, tip.z - h0 - 4)
        chain(m, tip, drop, 0.0, r=1.5)
        m.hook(drop, drop + Vector((5, 0, -5)), drop + Vector((-1, 0, -5)), 1.4)


def stack(m, x, z, h0, h1, r, lean=(0, 0)):
    """Exhaust stack with bands, a dark mouth and a hot core."""
    b, t = Vector((x, z, h0)), Vector((x + lean[0], z + lean[1], h1))
    m.cyl(b, t, r, S, n=9)
    for f in (0.3, 0.66):
        m.cyl(b.lerp(t, f) - UP, b.lerp(t, f) + UP, r + 0.8, P, n=9)
    m.cyl(t - UP * 2, t + UP, r + 1.2, P, n=9)
    m.cyl(t + UP * 0.9, t + UP * 1.3, r * 0.6, GL, n=9)


def tower(m, x, z, h0, h1, r, rng):
    """Six-sided plated watch tower with a spiked crown and a fire slit ring."""
    def poly(k, a0=0.0):
        return [(x + a, z + b) for a, b in ring2d(k, 6, a0)]
    m.prism(poly(r), h0, h1, P, cap=S, k=0.78)
    m.prism(poly(r * 0.95, 0.5), h1, h1 + 6, S, cap=P, k=0.9)
    for i in range(6):
        a = 2 * math.pi * i / 6 + 0.5
        m.spike((x + r * 0.78 * math.cos(a), z + r * 0.78 * math.sin(a), h1 + 4), (math.cos(a), math.sin(a), 0.9), 6, 1.6)
    for i in (0, 2, 3):
        a = 2 * math.pi * i / 6 + 0.5 + math.pi / 6
        m.box((x + r * 0.8 * math.cos(a), z + r * 0.8 * math.sin(a), h1 + 3), (1.2, r * 0.55, 1.6), GL, yaw=a)


def plow(m, c, yaw, w, h0, h1, teeth=6):
    """Cow-catcher: a bent blade with a row of teeth. It faces local -z."""
    ca, sa = math.cos(yaw), math.sin(yaw)

    def pt(u, v, h):
        return (c[0] + u * ca - v * sa, c[1] + u * sa + v * ca, h)
    for s in (-1, 1):
        m.loft([[Vector(pt(0, -7, h0)), Vector(pt(0, -3, h0)), Vector(pt(0, -1, h1)), Vector(pt(0, -5, h1))],
                [Vector(pt(s * w / 2, 3, h0)), Vector(pt(s * w / 2, 6, h0)), Vector(pt(s * w / 2, 8, h1)),
                 Vector(pt(s * w / 2, 5, h1))]], P if s < 0 else S)
    for i in range(teeth):
        u = -w / 2 + w * (i + 0.5) / teeth
        v = -6 + 10 * abs(2 * u / w)
        base = Vector(pt(u, v, h0 + 3))
        m.spike(base, Vector(pt(u, v - 1, h0 + 3.2)) - base, 7.5, 2.0)


# ---------------------------------------------------------------- parts
def core_outpost():
    """2 x 2. The warlord keep: palisade ring, a lopsided stacked citadel, stacks and a crane."""
    p = kit.Part('rust_core_outpost', 'core_outpost-2x2', 2, 2)
    m, rng = p.m, p.rng
    hull_box(m, [(24, 16), (72, 14), (86, 34), (84, 74), (66, 86), (26, 82), (14, 62), (16, 30)], -14, 2)
    # walls between the four gates
    wall(m, [(36, 15), (73, 15), (85, 17)], -4, 12, rng)
    wall(m, [(85, 36), (85, 68), (80, 82)], -4, 11, rng)
    wall(m, [(64, 86), (30, 84), (16, 84)], -4, 13, rng)
    wall(m, [(14, 64), (14, 32), (16, 18)], -4, 10, rng)
    # citadel: three plated storeys, off centre
    base = [(34, 32), (62, 28), (70, 46), (66, 66), (42, 70), (30, 52)]
    m.prism(base, 1, 12, S, cap=P, k=0.88)
    m.prism([(38, 35), (60, 34), (64, 52), (54, 62), (38, 58)], 12, 23, P, cap=S, k=0.86)
    m.scrap((48, 45, 23.6), 17, 15, rng, S, yaw=0.35, bend=1.4)
    tower(m, 55, 40, 22, 34, 9.0, rng)
    for x, z, a in ((33, 44, 2.9), (68, 56, 0.3), (50, 68.5, 1.55)):
        m.box((x, z, 8), (1.2, 11, 2.0), GL, yaw=a)
    stack(m, 40, 62, 8, 37, 3.6, (-3, 3))
    stack(m, 33, 55, 8, 30, 2.8, (-4, 1))
    stack(m, 61, 62, 8, 28, 2.4, (3, 3))
    crane(m, 72, 70, 2, 30, (92, 92, 34))
    m.drum((20, 36, 6), (20, 62, 6), 5.0, P, n=10)
    m.tube([(20, 40, 10), (28, 40, 14), (36, 40, 14)], 1.8, S, n=6)
    m.tube([(20, 58, 10), (26, 68, 12), (40, 66, 13)], 1.8, S, n=6)
    chain(m, (62, 30, 20), (84, 17, 12), 4.0)
    for x, z in ((15, 16), (86, 15), (81, 83), (15, 84)):
        m.cyl((x, z, -12), (x, z, 18), 3.2, S, n=7)
        m.spike((x, z, 18), (x - 50, z - 50, 60), 9, 2.4)
        m.lamp((x, z, 20), 1.5)
    p.joint(0, 0, 'nz', (27, 22, 0))
    p.joint(1, 0, 'px', (80, 27, 0))
    p.joint(1, 1, 'pz', (73, 80, 0))
    p.joint(0, 1, 'nx', (20, 73, 0))
    p.hbox((50, 50, -1), (70, 68, 26))
    p.hcyl((55, 40, 12), (55, 40, 40), 9)
    return p


def landing_pad():
    """2 x 3. A salvage yard deck: torn plate over girders, a short wall, a barracks can and a crane."""
    p = kit.Part('rust_landing_pad', 'landing_pad-2x3', 2, 3)
    m, rng = p.m, p.rng
    for x in (15, 38, 62, 85):
        m.girder((x, 8, -11), (x, 112, -11), w=5, h=5, bay=28)
    for z in (9, 60, 111):
        m.beam((12, z, -10), (88, z, -10), 3, S)
    z = 8.0
    row = 0
    while z < 108:
        dz = min(rng.uniform(19, 27), 110 - z)
        a = rng.uniform(40, 60)
        for i, (x0, x1) in enumerate(((17, a), (a, 83))):
            if (row, i) == (2, 1):
                continue
            m.scrap(((x0 + x1) / 2, z + dz / 2, -5.8 - rng.uniform(0, 0.8)), x1 - x0 + 0.5, dz - 1.4, rng,
                    S if (row + i) % 3 == 0 else P, yaw=rng.uniform(-0.04, 0.04), bend=0.3, jag=0.05, n=1)
        if row < 4:                                         # welded strap over the seam, two cleats
            m.beam((18, z + dz - 0.7, -4.7), (82, z + dz - 0.7, -4.7), 2.2, S, b=0.7)
            for x in (30, 70):
                m.box((x, z + dz - 0.7, -4.5), (3.5, 5.0, 0.9), S)
        z += dz
        row += 1
    for a in (0.8, -0.8):                                   # painted-over landing cross: welded strips
        m.box((50, 58, -4.6), (30, 2.4, 0.6), GL, yaw=a)
    wall(m, [(11, 108), (11, 62), (11, 34)], -9, -0.5, rng, t=3.5, seg=15)
    wall(m, [(89, 14), (89, 76)], -9, -0.5, rng, t=3.5, seg=15)
    plow(m, (11, 22), -math.pi / 2, 20, -11, -1, teeth=4)
    for x, z in ((14, 12), (86, 12), (89, 82), (12, 110)):
        m.cyl((x, z, -10), (x, z, 9), 2.6, S, n=7)
        m.lamp((x, z, 11.5), 1.8)
    chain(m, (14, 12, 8), (11, 32, 2), 4.0, r=2.8)
    chain(m, (86, 12, 8), (89, 30, 2), 4.0, r=2.8)
    # barracks: a tank lying across the back, patched, with a stack and a container
    m.drum((8, 129, -2), (60, 127, -2), 13.0, P)
    m.wrap((8, 129, -2), (34, 128, -2), 13.0, -70, 30, rng, S)
    for x in (18, 30, 42):
        m.box((x, 116.6, 1), (5, 1.2, 2.0), GL)
    stack(m, 16, 138, 0, 34, 3.4, (-2, 2))
    stack(m, 25, 139, 0, 28, 2.6)
    container(m, (76, 137, -4), 26, 13, 12, 0.06, P)
    container(m, (75, 136, 7), 20, 12, 10, 0.3, S)
    crane(m, 74, 118, -10, 26, (92, 88, 30))
    m.tube([(12, 128, 10), (22, 114, 8), (42, 112, -4), (64, 112, -6), (70, 124, -4)], 2.0, S, n=6)
    p.joint(0, 2, 'pz', (25, 133, -2))
    p.joint(1, 2, 'pz', (78, 136, -3))
    p.joint(0, 2, 'nx', (10, 126, -3), neck=False)
    p.joint(1, 2, 'px', (84, 125, -3))
    p.hbox((50, 59, -9), (84, 104, 8))
    p.hcyl((8, 129, -2), (60, 127, -2), 13)
    p.hbox((75, 132, 0), (28, 26, 22))
    return p


def survey_array():
    """1 x 2. A turning lookout: a torn dish and a long boom on a scrap tower, over a plated shed."""
    p = kit.Part('rust_survey_array', 'survey_array-1x2', 1, 2)
    m, rng = p.m, p.rng
    hull_box(m, [(12, 56), (36, 54), (42, 84), (32, 92), (10, 86)], -12, 3)
    wall(m, [(10, 58), (10, 84), (30, 93)], -8, 7, rng, t=3.0, seg=11)
    m.scrap((24, 70, 3.6), 22, 24, rng, P, yaw=0.3, bend=2.0)
    stack(m, 34, 78, 0, 24, 3.0, (3, 2))
    m.lamp((16, 66, 8), 1.8)
    m.girder((25, 60, -7), (25, 36, -9), w=9, h=6)
    for dx, dz in ((-12, -11), (12, -10), (11, 11), (-10, 12)):
        m.beam((25 + dx, 32 + dz, -14), (25 + dx * 0.25, 32 + dz * 0.25, 14), 2.0, S)
    for h, k in ((-4, 8.5), (5, 5.8)):
        c = ((-k, -k), (k, -k), (k, k), (-k, k))
        for a, b in zip(c, c[1:] + c[:1]):
            m.beam((25 + a[0], 32 + a[1], h), (25 + b[0], 32 + b[1], h), 1.2, S)
    origin = (25.0, 32.0, 0.0)
    sp = kit.Mesh(origin)
    p.spins.append((origin, sp))
    sp.cyl((25, 32, 13), (25, 32, 19), 6, P, n=9)
    sp.dish((22, 30, 19), 18, 4, 7, rng, missing=(0, 1, 12, 17))
    sp.girder((25, 32, 17), (45, 36, 22), w=4, h=3, t=0.9, bay=7)
    sp.box((45, 36, 24), (6, 6, 6), S, yaw=0.2)
    sp.lamp((45, 36, 29.5), 1.6)
    sp.cyl((24, 31, 19), (27, 33, 38), 0.9, S, n=6)
    for h in (30, 35):
        sp.beam((22, 36, h), (31, 28, h), 0.8, S)
    p.joint(0, 1, 'pz', (25, 86, -2))
    p.hbox((25, 72, -4), (30, 36, 16))
    p.hcyl((25, 32, -14), (25, 32, 26), 19)
    return p


def spine():
    """1 x 2. A girder with fat pipe runs, a half wall of plate and a chain."""
    p = kit.Part('rust_spine_2', 'spine-1x2', 1, 2)
    m, rng = p.m, p.rng
    m.girder((25, 6, -2), (25, 94, -2), w=16, h=12, t=2.2)
    m.tube([(20, 6, 7), (20, 30, 9), (9, 40, 9), (9, 66, 9), (20, 76, 9), (20, 94, 7)], 3.4, P)
    m.tube([(29, 6, 7), (29, 50, 8), (29, 94, 7)], 2.0, S)
    wall(m, [(38, 22), (38, 76)], -9, 9, rng, t=3.5, seg=11)
    stack(m, 16, 22, -2, 22, 2.8, (-3, -1))
    stack(m, 16, 82, -2, 17, 2.4, (-2, 2))
    m.drum((23, 40, 9), (27, 62, 9), 5.5, P, n=10)
    for z in (22, 76):
        m.girder((25, z, -2), (38, z, -2), w=6, h=4, t=1.0)
    chain(m, (38, 22, 12), (38, 76, 12), 5.0)
    m.lamp((29, 70, 12), 1.8)
    p.joint(0, 0, 'nz', (25, 8, 0), neck=False)
    p.joint(0, 1, 'pz', (25, 92, 0), neck=False)
    p.hbox((25, 50, 0), (20, 90, 16))
    p.hbox((38, 49, 0), (5, 54, 18))
    return p


def node_cross():
    """1 x 1. A welded junction keep with a stubby tower."""
    p = kit.Part('rust_node_cross', 'node_cross-1x1', 1, 1)
    m, rng = p.m, p.rng
    m.prism([(14, 13), (37, 12), (39, 34), (28, 39), (12, 35)], -13, 8, P, cap=S, k=0.9)
    for cx, cz, dx, dz in ((13, 13, -1, -1), (38, 12, 1, -1), (38, 36, 1, 1), (12, 36, -1, 1)):
        m.cyl((cx, cz, -12), (cx, cz, 12), 2.4, S, n=7)
        m.spike((cx, cz, 11), (dx, dz, 0.8), 9, 2.2)
    tower(m, 22, 22, 8, 17, 8.0, rng)
    stack(m, 33, 31, 6, 25, 2.8, (2, 2))
    m.scrap((31, 19, 9), 11, 12, rng, S, yaw=-0.4, bend=1.5)
    m.tube([(12, 30, 4), (8, 40, 6), (20, 45, 6), (28, 37, 8)], 2.0, S, n=6)
    for face, pt in (('nz', (25, 15, 0)), ('px', (36, 25, 0)), ('pz', (25, 36, 0)), ('nx', (14, 25, 0))):
        p.joint(0, 0, face, pt)
    p.hcyl((25, 25, -13), (25, 25, 18), 13)
    return p


def defense_mount():
    """1 x 1. An empty round turret base on a plated bastion behind a plow."""
    p = kit.Part('rust_defense_mount', 'defense_mount-1x1', 1, 1)
    m, rng = p.m, p.rng
    m.prism([(x + 25, z + 24) for x, z in ring2d(15, 7, 0.2)], -10, 14, P, cap=S, k=0.86)
    m.cyl((25, 24, 14), (25, 24, 19), 11, S, n=12)
    m.cyl((25, 24, 19), (25, 24, 20.6), 8.5, P, n=12)
    m.cyl((25, 24, 20.4), (25, 24, 21.2), 5.5, S, n=12)
    for i in range(7):
        a = 2 * math.pi * i / 7
        m.cyl((25 + 7 * math.cos(a), 24 + 7 * math.sin(a), 20.6), (25 + 7 * math.cos(a), 24 + 7 * math.sin(a), 21.8), 0.8, S, n=6)
    plow(m, (25, 13), 0.0, 36, -8, 10)
    wall(m, [(41, 16), (43, 34), (36, 38)], -8, 13, rng, t=3.0, seg=10)
    stack(m, 9, 32, -6, 24, 3.0, (-2, 3))
    m.tube([(9, 32, 6), (14, 38, 6), (22, 40, 2)], 2.0, S, n=6)
    chain(m, (8, 14, 9), (9, 30, 18), 4.0, r=1.6)
    m.lamp((38, 14, 16), 1.6)
    p.hards.append(('hp_top', 'large', (25, 24, 23)))
    p.joint(0, 0, 'pz', (25, 34, 0))
    p.hcyl((25, 24, -10), (25, 24, 19), 14)
    p.hbox((25, 9, 2), (38, 14, 16))
    return p


def storage_depot():
    """2 x 2. The scrap hoard: stacked loot containers, a wreck heap and a crane inside walls."""
    p = kit.Part('rust_storage_depot', 'storage_depot-2x2', 2, 2)
    m, rng = p.m, p.rng
    for x in (26, 50, 74):
        m.girder((x, 14, -15), (x, 86, -15), w=5, h=4, bay=24)
    wall(m, [(36, 13), (86, 12), (87, 16)], -17, -1, rng, seg=18)
    wall(m, [(88, 38), (87, 87), (84, 88)], -17, -2, rng, seg=18)
    wall(m, [(64, 88), (13, 88), (12, 84)], -17, 0, rng, seg=18)
    wall(m, [(12, 62), (12, 13), (14, 13)], -17, -3, rng, seg=18)
    for x, z, L, w, yaw, n in ((33, 30, 28, 13, 0.08, 2), (70, 27, 22, 14, -0.12, 1), (30, 50, 24, 12, -0.05, 3),
                               (72, 52, 28, 13, 1.62, 1), (32, 72, 26, 14, 0.2, 1)):
        h = -13.5
        for k in range(n):
            hh = rng.uniform(9.5, 12)
            container(m, (x + rng.uniform(-2, 2), z + rng.uniform(-2, 2), h + hh / 2), L - 2 * k, w + 1,
                      hh, yaw + rng.uniform(-0.1, 0.1), P if rng.random() < 0.6 else S)
            h += hh
    for i in range(3):                                      # heap of torn plate and pipe
        m.scrap((62 + rng.uniform(-10, 10), 68 + rng.uniform(-8, 8), -11 + i * 4.5), rng.uniform(13, 22),
                rng.uniform(9, 16), rng, P if i % 3 else S, yaw=rng.uniform(0, 3.1), bend=3.0, n=2)
    m.tube([(50, 74, -8), (60, 66, 6), (76, 70, 2)], 2.4, S, n=6)
    crane(m, 52, 46, -14, 26, (72, 74, 32))
    for x, z in ((12, 13), (87, 12), (87, 88), (12, 88)):
        m.cyl((x, z, -18), (x, z, 8), 3.0, S, n=7)
        m.spike((x, z, 7), (x - 50, z - 50, 55), 10, 2.6)
        m.lamp((x, z, 11), 1.8)
    chain(m, (12, 13, 6), (87, 12, 6), 8.0, r=3.2)
    p.joint(0, 0, 'nz', (25, 15, -8))
    p.joint(1, 0, 'px', (85, 27, -8))
    p.joint(1, 1, 'pz', (75, 85, -8))
    p.joint(0, 1, 'nx', (15, 73, -8))
    p.hbox((50, 50, -4), (76, 76, 26))
    return p


def reactor():
    """2 x 2. A furnace: an open fire pot, a second boiler, fat pipes, a row of exhaust stacks."""
    p = kit.Part('rust_reactor', 'reactor-2x2', 2, 2)
    m, rng = p.m, p.rng
    for x, z in ((18, 20), (82, 22), (80, 82), (20, 80)):
        m.girder((x, z, -12), (50, 50, -12), w=8, h=6, bay=14)
    bx, bz = 41.0, 42.0
    m.drum((bx, bz, -15), (bx, bz, 10), 20.0, P)
    m.cyl((bx, bz, 10), (bx, bz, 13), 14, S, n=12)
    m.cyl((bx, bz, 12.8), (bx, bz, 13.8), 10, GL, n=12)
    for u in (-6, 0, 6):                                    # fire grate
        m.beam((bx + u, bz - 13, 15), (bx + u, bz + 13, 15), 1.8, S)
    for i in range(9):                                      # crown of welded shield plate
        a = 2 * math.pi * i / 9
        m.box((bx + 18.5 * math.cos(a), bz + 18.5 * math.sin(a), 13 + i % 3), (3.0, 11, 8 + 2 * (i % 3)),
              S if i % 3 == 0 else P, yaw=a, k=0.85)
    m.drum((74, 66, -12), (74, 66, 14), 11.0, S, n=12)
    m.cyl((74, 66, 14), (74, 66, 18), 7, P, n=10, r1=4)
    for i, x in enumerate((20, 31, 42)):
        stack(m, x, 77, -12, 24 + 6 * i, 4.2, (-2, 3))
        m.tube([(x, 77, -2), (x + 6, 68, 2), (bx, bz + 18, 0)], 2.2, P, n=6)
    m.tube([(74, 66, 6), (74, 40, 8), (58, 40, 2)], 4.0, P)
    m.tube([(66, 70, 2), (50, 70, 4), (46, 60, 0)], 3.0, S)
    m.tube([(82, 58, 0), (88, 38, 0), (78, 16, 4), (52, 14, 4), (44, 24, 0)], 2.6, S, n=6)
    wall(m, [(86, 42), (87, 76), (68, 87)], -12, 4, rng, t=3.5, seg=12)
    wall(m, [(13, 62), (13, 30), (20, 14)], -12, 2, rng, t=3.5, seg=12)
    chain(m, (78, 16, 8), (74, 58, 18), 5.0)
    m.lamp((74, 66, 20.4), 2.4)
    p.joint(0, 0, 'nz', (28, 24, -4))
    p.joint(1, 1, 'pz', (75, 74, -4))
    p.joint(0, 1, 'nx', (24, 56, -4))
    p.joint(1, 0, 'px', (84, 28, -6))
    p.hcyl((bx, bz, -15), (bx, bz, 18), 21)
    p.hcyl((74, 66, -12), (74, 66, 16), 11)
    p.hbox((50, 50, -12), (60, 60, 8))
    return p


def habitat_hulk():
    """3 x 4. Warband barracks: welded tank hulls inside a palisade along a central yard, a plow
    at the south end, a refinery tower off centre."""
    p = kit.Part('rust_habitat_hulk', 'habitat_hulk-3x4', 3, 4)
    m, rng = p.m, p.rng
    m.girder((75, 6, -4), (75, 194, -4), w=14, h=12, t=2.2, bay=20)
    m.tube([(70, 6, 4), (70, 56, 5), (62, 66, 5), (62, 112, 5), (73, 124, 5), (73, 194, 4)], 3.0, P)
    # east: two tank hulls end to end
    for z0, z1, r, col in ((24, 82, 21.0, P), (92, 140, 17.0, S)):
        m.drum((112, z0, -3), (115, z1, -3), r, col)
        m.wrap((112, z0, -3), (115, z1, -3), r, -50, 45, rng, S if col == P else P, seg=5)
        for k in range(3):
            z = z0 + (z1 - z0) * (k + 0.5) / 3
            m.box((113.5, z, r - 2), (7, 3.0, 2.0), GL)
    # west: a long plated block hull
    hull_box(m, [(14, 58), (46, 50), (58, 68), (56, 150), (40, 162), (16, 154), (10, 100)], -16, 8)
    m.scrap((34, 80, 8.6), 30, 34, rng, P, yaw=0.12, bend=3.0, n=4)
    m.scrap((33, 114, 8.4), 34, 30, rng, S, yaw=-0.1, bend=2.0)
    m.scrap((36, 145, 8.6), 28, 24, rng, P, yaw=0.3, bend=2.4)
    for z in (66, 98, 146):
        m.beam((15, z, 12.0), (53, z, 12.0), 2.6, S, b=1.0)
    for z in (68, 98, 130):
        m.box((56.6, z, 2), (1.2, 8, 2.0), GL)
    # palisade round the two long sides
    wall(m, [(13, 176), (10, 100), (13, 46), (30, 36), (64, 34)], -10, 9, rng, seg=20)
    wall(m, [(86, 16), (128, 18), (140, 44), (139, 140), (129, 168), (88, 176)], -10, 7, rng, seg=22)
    # refinery tower, off centre, with stacks
    tower(m, 36, 120, 8, 30, 13.0, rng)
    stack(m, 22, 132, 4, 44, 4.0, (-3, 2))
    stack(m, 24, 108, 4, 34, 3.0, (-2, -2))
    stack(m, 46, 138, 4, 28, 2.6)
    # south yard: containers and a plow across the end
    container(m, (108, 156, -4), 30, 14, 13, 0.1, P)
    container(m, (104, 156, 8), 20, 12, 10, 0.35, S)
    container(m, (34, 180, -5), 28, 14, 12, -0.15, S)
    plow(m, (112, 184), math.pi, 46, -12, 6, teeth=7)
    crane(m, 90, 112, -8, 32, (60, 92, 38))
    for q0, q1 in (((80, 36, -6), (94, 36, -6)), ((80, 112, -6), (99, 112, -6)), ((56, 100, -6), (70, 100, -6)),
                   ((56, 164, -6), (70, 164, -6)), ((80, 154, -6), (92, 154, -6)), ((34, 162, -6), (34, 174, -6))):
        m.beam(q0, q1, 10, S, b=8)
    chain(m, (64, 34, 8), (86, 16, 6), 4.0, r=3.2)
    chain(m, (88, 176, 6), (40, 176, 4), 7.0, r=3.2)
    for x, z in ((13, 46), (139, 140), (13, 176)):
        m.lamp((x, z, 14), 2.2)
    p.joint(1, 0, 'nz', (75, 10, -4), neck=False)
    p.joint(1, 3, 'pz', (75, 190, -4), neck=False)
    p.hcyl((112, 24, -3), (115, 82, -3), 21)
    p.hcyl((112, 92, -3), (115, 140, -3), 17)
    p.hbox((33, 106, -3), (48, 112, 26))
    p.hbox((75, 100, -4), (16, 190, 14))
    return p


def end_cap():
    """1 x 1. A war-rig plow used as a stopper."""
    p = kit.Part('rust_end_cap', 'end_cap-1x1', 1, 1)
    m, rng = p.m, p.rng
    hull_box(m, [(12, 42), (11, 22), (22, 18), (38, 22), (39, 42)], -11, 8)
    plow(m, (25, 15), -0.12, 32, -10, 9)
    m.scrap((24, 30, 8.6), 20, 16, rng, S, yaw=0.25, bend=1.8)
    stack(m, 17, 35, 6, 25, 3.0, (-3, 3))
    stack(m, 25, 37, 6, 20, 2.4, (0, 3))
    m.tube([(34, 38, 8), (35, 28, 12), (30, 20, 6)], 2.0, S, n=6)
    chain(m, (12, 22, 9), (38, 24, 9), 5.0, r=1.6)
    m.lamp((34, 32, 11), 2.0)
    p.joint(0, 0, 'pz', (25, 40, 0), neck=False)
    p.hbox((25, 28, -1), (28, 28, 20))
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

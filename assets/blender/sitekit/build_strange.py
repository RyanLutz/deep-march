"""Strange planet sites: crystal shards, spire, labyrinth walls and heart, leviathan ribs.
The play plane is z = 0. Above it stay below about 75 m, so nothing reaches the camera."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sitekit import *


def crystal(p, base, d, L, r, code, n=6, seam=False):
    """Prism with a slanted point. seam: a thin line of light along one edge."""
    d = V(d).normalized()
    a = V(base)
    p.tube([a, a + d * L * .72, a + d * L], [r * .78, r, r * .05], code, n)
    if seam:
        s = d.orthogonal().normalized() * r * .93
        p.tube([a + d * L * .12 + s * .85, a + d * L * .7 + s], [r * .07, r * .1], LIGHT, 4)


def code_of(r, light=.12, tint=.3):
    k = r.random()
    return LIGHT if k < light else PAINT2 if k < light + tint else PAINT


def shard(name, seed, n, size, flat):
    def f():
        p = Part(name, seed)
        r = p.rng
        for i in range(n):
            a = TAU * i / n + r.uniform(-.4, .4)
            d = V((math.cos(a), math.sin(a), r.uniform(-flat, flat)))
            big = i < 2
            L = size * (r.uniform(.8, 1.0) if big else r.uniform(.3, .65))
            c = PAINT if big else code_of(r)
            crystal(p, -d * L * .16, d, L, L * r.uniform(.12, .2), c, seam=big)
        return p
    return f


def spire_core():
    p = Part("spire_core", 11)
    r = p.rng
    for i in range(26):
        a = TAU * i / 26 * 3 + r.uniform(-.2, .2)
        d = V((math.cos(a), math.sin(a), r.uniform(-.9, .8)))
        L = r.uniform(30, 62)
        crystal(p, (0, 0, -8), d, L, L * r.uniform(.12, .2), code_of(r, .14, .3), seam=i % 4 == 0)
    crystal(p, (0, 0, 10), (0, 0, -1), 150, 24, PAINT, 7, seam=True)
    return p


def spire_arm(i, ang, L, rad, lift):
    """One huge prism lying out from the core with small ones on its foot. Its own part, so its own hull."""
    def f():
        p = Part("spire_arm%d" % i, 60 + i)
        r = p.rng
        a = math.radians(ang)
        d = V((math.cos(a), math.sin(a), lift)).normalized()
        crystal(p, d * 14, d, L, rad, PAINT, 6, seam=True)
        for k in range(7):
            q = d * r.uniform(24, L * .55)
            s = (d + V((r.uniform(-1, 1), r.uniform(-1, 1), r.uniform(-.6, .8)))).normalized()
            m = r.uniform(18, 40)
            crystal(p, q, s, m, m * .15, code_of(r, .2, .4))
        return p
    return f


def wall(name, seed):
    """A 62 m piece of crystal wall along x, solid at the play plane."""
    def f():
        p = Part(name, seed)
        r = p.rng
        for i in range(11):
            x = -28 + 5.6 * i
            up = r.uniform(20, 38)
            lean = V((r.uniform(-.3, .3), r.uniform(-.35, .35), 1))
            crystal(p, (x, r.uniform(-2, 2), -12), lean, up, r.uniform(4.2, 6), code_of(r, .06, .2), seam=i % 3 == 0)
            crystal(p, (x + 2, r.uniform(-2, 2), 4), (lean.x, -lean.y, -1), up * r.uniform(.7, 1.1), r.uniform(3.6, 5.2), code_of(r, .06, .2))
        for i in range(6):
            s = r.choice((-1, 1))
            crystal(p, (r.uniform(-26, 26), 0, r.uniform(-4, 4)), (r.uniform(-.5, .5), s, r.uniform(-.2, .5)), r.uniform(9, 15), 1.7, code_of(r, .4, .4))
        return p
    return f


def heart():
    p = Part("heart", 5)
    r = p.rng
    for i in range(34):
        z = 1 - 2 * (i + .5) / 34
        a = i * 2.39996
        d = V((math.cos(a) * math.sqrt(1 - z * z), math.sin(a) * math.sqrt(1 - z * z), z))
        L = r.uniform(15, 31)
        crystal(p, d * 2, d, L, L * .13, LIGHT if i % 3 == 0 else PAINT2)
    return p


# Ribs: one rib in the plane y = 0, from the spine (x 0, z -78) out to x 92 at the play plane and in again above.
def rib_pt(t):
    a = math.radians(-90 + 146 * t)
    return V((92 * math.cos(a), 0, -8 + 70 * math.sin(a)))


def rib(name, t0, t1, seed, tip=False, snap=False):
    def f():
        p = Part(name, seed)
        r = p.rng
        n = 7
        pts, rad = [], []
        for i in range(n + 1):
            t = t0 + (t1 - t0) * i / n
            pts.append(rib_pt(t) + V((0, r.uniform(-.8, .8), 0)))
            rad.append(8.2 * (1 - .55 * t) * (.12 if tip and i == n else 1) * (1.12 if i in (0, n) and not tip else 1))
        if snap:
            pts, rad = pts[:4], rad[:4]
        p.tube(pts, rad, PAINT, 8)
        for a, b, q in zip(pts[1:-1], pts[2:], rad[1:]):   # light runs through old cracks on the inner side
            m = (V((0, 0, -8)) - a).normalized() * q * .94
            if r.random() < .75:
                p.tube([a + m, b + m], [q * .1, q * .1], LIGHT, 4)
        for k in range(3):                                 # crystals grow on the bone
            i = r.randrange(1, len(pts) - 1)
            o = (pts[i] - V((0, 0, -8))).normalized()
            crystal(p, pts[i], o + V((0, r.uniform(-.8, .8), 0)), r.uniform(12, 22), 2.6, code_of(r, .2, .6))
        return p
    return f


def vertebra():
    p = Part("vertebra", 9)
    p.loft([[(x * k, y, z * k - 84) for x, z in octo(15, 11, 5)] for y, k in ((-24, .75), (-17, 1), (15, 1), (22, .75))], PAINT)
    p.loft([[(x * k, y, z * k - 84) for x, z in octo(9, 7, 3)] for y, k in ((-30, 1), (30, 1))], DARK)
    for s in (-1, 1):
        crystal(p, (s * 10, 0, -84), (s, .2, -.55), 34, 5, PAINT)
    crystal(p, (0, 0, -90), (0, -.35, -1), 46, 6, PAINT)
    p.box((0, 0, -72.6), (4, 26, 1), LIGHT)
    return p


def skull():
    """Long horned head, +Y forward, top seen from above. Eyes and teeth of light."""
    p = Part("skull", 17)
    secs = [(-52, 26, 17, 6), (-30, 44, 27, 12), (0, 47, 26, 14), (24, 36, 19, 10), (62, 22, 12, 7), (92, 13, 7, 4), (104, 5, 3, 1.5)]
    p.loft([[(x, y, z - 4) for x, z in octo(w, h, c)] for y, w, h, c in secs], PAINT)
    p.loft([[(x, y, z + 14) for x, z in octo(w, 9, 4)] for y, w in ((-46, 8), (-20, 13), (30, 9), (70, 4))], PAINT)      # crest
    for s in (-1, 1):
        p.loft([[(s * 27 + x * k, 12 + y * k, z) for x, y in ngon(13, 8, .3)] for z, k in ((12, 1.15), (23.5, 1), (22, .8))], PAINT)
        p.loft([[(s * 27 + x * k, 12 + y * k, z) for x, y in ngon(9.5, 8, .3)] for z, k in ((20, 1), (24, .9))], DARK)
        crystal(p, (s * 27, 12, 21), (s * .2, .1, 1), 8, 4.2, LIGHT)
        for i in range(6):
            y = 30 + i * 11
            crystal(p, (s * (33 - i * 4.4), y, -8), (s * .7, .25, -.6), 13 - i, 2.2, PAINT2)
    return p


def horn(name, s):
    def f():
        p = Part(name, 3)
        p.tube([(s * 32, -32, 6), (s * 62, -52, 16), (s * 80, -92, 20), (s * 74, -134, 12)], [11, 9, 6, .6], PAINT, 7)
        for y, k in ((-50, 60), (-78, 75)):
            crystal(p, (s * k, y, 17), (s, .1, .5), 15, 2.4, PAINT2)
        return p
    return f


PARTS = [shard("shard_a", 1, 7, 34, .5), shard("shard_b", 2, 9, 26, .8), shard("shard_c", 3, 5, 46, .3), shard("shard_d", 4, 8, 18, .9),
         spire_core, spire_arm(0, 78, 172, 25, .22), spire_arm(1, 150, 118, 18, .3), spire_arm(2, 214, 140, 21, .12),
         spire_arm(3, 285, 104, 16, .35), spire_arm(4, 338, 150, 19, -.05), spire_arm(5, 32, 96, 14, .4),
         wall("wall_a", 31), wall("wall_b", 32), wall("wall_c", 33), heart,
         rib("rib_low", 0, .36, 41), rib("rib_mid", .36, .7, 42), rib("rib_tip", .7, 1, 43, tip=True), rib("rib_snap", .36, .7, 44, snap=True), vertebra, skull, horn("horn_a", 1), horn("horn_b", -1)]
if __name__ == "__main__":
    run("strange", PARTS, cols=6, gap=14, res=(1800, 1300), elev=52)

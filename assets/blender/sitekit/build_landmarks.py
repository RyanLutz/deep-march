"""Landmarks: one hand-made model each. The game looks down on them, so each one reads from above."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sitekit import *
from mathutils import noise


def _rot(v, a):
    return (v[0] * math.cos(a) - v[1] * math.sin(a), v[0] * math.sin(a) + v[1] * math.cos(a), v[2])


def monolith(p, w, d, h, broken=0.0, seam=True):
    """Tapered dark slab standing on z, glowing seams in its faces. broken: height lost at the top, cut on a slant."""
    top = h - broken
    k = 1 - .35 * top / h
    lo = octo(w / 2, d / 2, min(w, d) * .16)
    hi = [(x * k, y * k) for x, y in lo]
    r = p.rng
    a = [(x * .8, y * .8, -h * .16) for x, y in lo]
    b = [(x, y, 0) for x, y in lo]
    c = [(x, y, top + (x * .55 + r.uniform(-.6, .6) if broken else 0)) for x, y in hi]
    p.loft([a, b, c], PAINT, METAL if broken else PAINT)
    if not broken:
        p.loft([[(x, y, top) for x, y in hi], [(x * .3, y * .3, top + w * .5) for x, y in hi]], PAINT2)
    for z in (.2, .5):                                    # plinth courses
        q = 1 - .35 * z + .05
        p.loft([[(x * q, y * q, top * z - .5) for x, y in lo], [(x * q, y * q, top * z + .5) for x, y in lo]], METAL)
    if seam:
        for s in (-1, 1):
            z = top * .1
            for i in range(9):                            # glyph column: short bars of light, a pattern per slab
                L = top * r.choice((.03, .05, .08))
                if z + L > top * .86:
                    break
                q = 1 - .35 * (z + L / 2) / h
                wd = w * r.choice((.12, .3, .3, .5))
                off = w * r.choice((-.12, 0, 0, .12))
                p.box((off * q, s * d / 2 * q, z + L / 2), (wd * q, .5, L * .8), LIGHT)
                z += L + top * .018


def ancient_ruin():
    """Broken ring of stone lying on the plane, seven monoliths round a split spire, all cold and dark but the glyphs."""
    p = Part("ancient_ruin", 21)
    n = 40
    for i in range(n):                                    # the ring: thick blocks with a groove of light
        if i in (6, 7, 8, 21, 22, 30):
            continue
        a, b = TAU * i / n + .012, TAU * (i + 1) / n - .012
        sag = p.rng.uniform(-.7, .5) + (-3.0 if i in (5, 9, 20, 23) else 0)
        def ring(t, r0, r1, z0, z1):
            return [(r0 * math.cos(t), r0 * math.sin(t), z0 + sag), (r1 * math.cos(t), r1 * math.sin(t), z0 + sag),
                    (r1 * math.cos(t), r1 * math.sin(t), z1 + sag), (r0 * math.cos(t), r0 * math.sin(t), z1 + sag)]
        p.loft([ring(a, 37, 46, -3, 2), ring(b, 37, 46, -3, 2)], PAINT)
        p.loft([ring(a, 37.6, 40, 2, 3.4), ring(b, 37.6, 40, 2, 3.4)], METAL)
        p.loft([ring(a, 43, 45.4, 2, 3.4), ring(b, 43, 45.4, 2, 3.4)], METAL)
        if i % 5 not in (3,):
            p.loft([ring(a + .02, 41, 42, 1.9, 2.5), ring(b - .02, 41, 42, 1.9, 2.5)], LIGHT)
    for i in range(3):                                    # blocks that broke off the ring
        t = TAU * (7 + i * .6) / n
        p.at((50 + i * 5) * V((math.cos(t), math.sin(t), 0)) + V((0, 0, -4 + i * 3)), (30 + i * 25, 14 * i, 40 * i)).box((0, 0, 0), (7.5 - i, 5.5, 4), PAINT, .4).at()
    for i in range(7):                                    # monoliths lean out, two are broken
        t = TAU * i / 7 + .2
        c = 25 * V((math.cos(t), math.sin(t), 0))
        p.at((c.x, c.y, -5), (p.rng.uniform(-6, 6), 11 + p.rng.uniform(-4, 5), math.degrees(t)))
        monolith(p, 5.4, 9.5, 27, 11 if i in (2, 5) else 0)
        p.at()
        p.loft([[(c.x * k - c.y * s * .05, c.y * k + c.x * s * .05, z) for s, z in ((-1, -2), (1, -2), (1, -.8), (-1, -.8))] for k in (.4, 1.42)], METAL)   # spokes
    for s in (-1, 1):                                     # the spire, split down its middle
        p.at((s * 2.6, 0, -9), (0, s * 7, 0))
        sl = [(0, -5.5), (s * 5.2, -3.4), (s * 6.0, 0), (s * 5.2, 3.4), (0, 5.5)]
        p.loft([[(x * .5, y * .5, -8) for x, y in sl], [(x, y, 0) for x, y in sl], [(x * .8, y * .8, 26) for x, y in sl], [(x * .15 + s * .4, y * .2, 46 - (s > 0) * 7) for x, y in sl]], PAINT)
        p.box((s * .1, 0, 12), (.5, 5.6, 24), LIGHT)
        for z in (4, 12, 20):
            p.loft([[(x * (1.05 - z * .008), y * (1.05 - z * .008), z + q) for x, y in sl] for q in (-.6, .6)], METAL)
        p.at()
    p.lathe([(2, .2), (5, 2.3), (8, .2)], LIGHT, 8, axis="z")
    return p


def rock_r(d, R, seed, amp=.16):
    q = V(d) * 1.7 + V((seed * 3.1, seed * 1.7, seed))
    return R * (1 + amp * noise.fractal(q, 1.0, 2.0, 3, noise_basis="PERLIN_ORIGINAL") * 1.5 + .035 * noise.noise(q * 5.5))


def crystal(p, base, d, L, r, code, n=6):
    """Six-sided prism with a point."""
    d = V(d).normalized()
    a = V(base)
    p.tube([a, a + d * L * .74, a + d * L], [r * .8, r, r * .06], code, n)


def shell(p, axis, R, seed, half, thick=.2, nu=40, nv=13, crystals=60, wedge=None, at=(0, 0, 0)):
    """A piece of a hollow rock: the cap of half angle `half` round `axis`, jagged rim, crystals on the inside."""
    ax = V(axis).normalized()
    u = ax.orthogonal().normalized(); w = ax.cross(u)
    o = V(at)
    def dr(th, ph):
        return (ax * math.cos(th) + (u * math.cos(ph) + w * math.sin(ph)) * math.sin(th)).normalized()
    def lim(ph):
        q = V((math.cos(ph) * 1.6, math.sin(ph) * 1.6, seed * 2.3))
        return half * (1 + .16 * noise.noise(q) + .13 * noise.noise(q * 3.1) + .07 * noise.noise(q * 8))
    out, inn = [], []
    for k in range(nv + 1):
        f = max(k / nv, .012)
        out.append([tuple(o + d * rock_r(d, R, seed)) for d in (dr(lim(TAU * i / nu) * f, TAU * i / nu) for i in range(nu))])
        inn.append([tuple(o + d * rock_r(d, R, seed) * (1 - thick * (1 + .35 * noise.noise(d * 4)))) for d in (dr(lim(TAU * i / nu) * f * (.985 if k == nv else 1), TAU * i / nu) for i in range(nu))])
    rings = out + inn[::-1]
    N = len(rings)
    verts = [q for r in rings for q in r]
    faces, codes = [], []
    for s in range(N - 1):
        for i in range(nu):
            faces.append((s * nu + i, s * nu + (i + 1) % nu, (s + 1) * nu + (i + 1) % nu, (s + 1) * nu + i))
            codes.append(PAINT if s < nv else METAL if s == nv else DARK)
    faces += [tuple(range(nu)), tuple(range((N - 1) * nu, N * nu))]
    p.solid(verts, faces, codes + [PAINT, DARK])
    r = p.rng
    for i in range(crystals):
        ph = r.random() * TAU
        f = math.sqrt(r.random()) * .97
        d = dr(lim(ph) * f, ph)
        b = o + d * rock_r(d, R, seed) * (1 - thick * 1.12)
        L = R * r.uniform(.12, .34) * (1.25 - f * .55)
        lean = V((r.uniform(-1, 1), r.uniform(-1, 1), r.uniform(-1, 1))) * .4
        crystal(p, b, -d + lean, L, L * r.uniform(.11, .19), LIGHT if r.random() < .3 else PAINT2)


# The Split Geode: a hollow rock about 300 m across, broken open. Three parts with one origin, so each has its own
# collision hull and a ship can fly through the gap.

def geode_a():
    p = Part("geode_a", 77)
    shell(p, (-.86, .12, -.5), 118, 3, math.radians(93), nu=60, nv=18, crystals=110, at=(-26, 0, 0))
    r = p.rng
    for i in range(9):                                    # the heart: a burst of long crystals
        d = V((r.uniform(-1, .5), r.uniform(-1, 1), r.uniform(.1, 1))).normalized()
        crystal(p, (-52, 6, -44), d, r.uniform(55, 92), r.uniform(5, 9), LIGHT if i % 3 == 0 else PAINT2)
    return p


def geode_b():
    p = Part("geode_b", 78)
    shell(p, (.93, -.2, -.42), 112, 3.6, math.radians(74), nu=54, nv=15, crystals=70, at=(52, -10, 4))
    return p


def _splinter(name, c, s, seed, gem):
    p = Part(name, seed)
    r = p.rng
    pts = []
    for k in range(4):
        z = (-1, -.45, .4, 1)[k] * s
        q = (.25, .85, .75, .12)[k] * s * .72
        pts.append([(q * math.cos(TAU * j / 7) * r.uniform(.75, 1.2), q * math.sin(TAU * j / 7) * r.uniform(.75, 1.2), z) for j in range(7)])
    p.at(c, (r.uniform(0, 360), r.uniform(0, 360), 0)).loft(pts, PAINT)
    if gem:
        crystal(p, (0, 0, s * .3), (r.uniform(-.5, .5), 1, r.uniform(-.3, .5)), s * 1.5, s * .24, LIGHT if seed % 2 else PAINT2)
    return p.at()


def splinters():
    r = random.Random(5)
    out = []
    for i in range(9):
        c = V((14 + r.uniform(-24, 24), -132 + i * 33 + r.uniform(-9, 9), r.uniform(-14, 40)))
        out.append((lambda c=c, i=i, s=r.uniform(6, 15): _splinter("geode_s%d" % i, c, s, 40 + i, i % 2 == 0)))
    return out


PARTS = [ancient_ruin, geode_a, geode_b] + splinters()
if __name__ == "__main__":
    run("landmarks", PARTS, cols=3, gap=30, res=(1800, 1000), elev=52)

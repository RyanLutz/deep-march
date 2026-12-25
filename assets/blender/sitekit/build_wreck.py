"""Wreck kit: an old bulk freighter, broken apart. Bow, middle and stern parts join by mounts; loose parts are debris."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sitekit import *

W, H, C = 6.5, 4.6, 2.0     # joint profile of the freighter hull


def J(k=1.0, dz=0.0, kh=None):
    return [(x, z + dz) for x, z in split(octo(W * k, H * (kh or k), C * k), 2)]


def stripe(i, j):
    return i == 2 or (i == 5 and j % 4 < 2)


def windows(p, y0, y1, z, x, n, on=.5):
    for i in range(n):
        y = y0 + (y1 - y0) * i / max(1, n - 1)
        for s in (-1, 1):
            p.box((s * x, y, z), (.18, .75, .5), LIGHT if p.rng.random() < on else DARK)


def bow_wedge():
    p = Part("bow_wedge")
    st = [(0, 1.0), (2.6, 1.0), (5.2, 1.0), (7.8, .98), (10.4, .93), (13, .84), (15.6, .7), (18.4, .5), (20.6, .3)]
    p.hull([(y, J(k, -(1 - k) * 1.6)) for y, k in st], torn=(3, 0), miss=.05, paint2=stripe)
    p.at((0, 8.2, H))                                     # bridge block with a raked front
    p.along([(-4, octo(3.6, .2, .1)), (-3.6, octo(3.6, 1.6, .5)), (1.8, octo(3.2, 1.6, .5)), (4.2, octo(2.6, .5, .3))], PAINT2)
    p.box((0, -1.8, 2.4), (4.4, 2.8, 1.8), PAINT, .4).box((0, -.3, 2.5), (3.6, .3, .7), DARK)
    for x in (-1.3, 0, 1.3):
        p.box((x, 2.9, 1.2), (1.0, .7, .25), DARK if x else LIGHT)
    p.tube([(1.4, -2.4, 3.2), (1.4, -2.4, 6.4)], .12).tube([(1.4, -2.4, 5.2), (3.3, -1.6, 5.6)], .08)   # bent mast
    p.dish((-1.3, -2.2, 3.5), 1.3, .45)
    p.at()
    for s in (-1, 1):                                     # anchor winches and side rails
        p.lathe([(-.9, .8), (.9, .8)], METAL, 10, (s * 4.2, 13.2, 3.0), "x")
        p.tube([(s * 6.7, 3, 1.2), (s * 6.7, 8, 1.2), (s * 6.1, 12, 1.0)], .16, METAL)
        p.tube([(s * 6.7, 3, -.6), (s * 6.6, 10, -.6)], .22, METAL)
    windows(p, 5.4, 9.6, 2.0, 6.62, 5, .25)
    return p.mount("aft", (0, 0, 0))


def bow_bridge():
    p = Part("bow_bridge")
    st = [(0, 1.0, 1.0), (2.4, 1.0, 1.0), (4.8, 1.0, 1.0), (7.2, 1.06, 1.0), (9.6, 1.12, .95), (12, 1.12, .8), (14, 1.0, .55)]
    p.hull([(y, J(kw, 0, kh)) for y, kw, kh in st], torn=(2, 0), miss=.06, paint2=lambda i, j: i == 4)
    for lv, (w, d, y) in enumerate(((5.2, 7.5, 7.5), (4.0, 5.2, 7.0), (2.8, 3.4, 6.4))):   # stepped tower
        z = H - .2 + lv * 1.9
        p.box((0, y, z + .95), (w * 2, d, 1.9), PAINT2 if lv % 2 == 0 else PAINT, .35)
        for i in range(int(w * 2)):
            x = -w + .9 + i * (2 * w - 1.8) / max(1, int(w * 2) - 1)
            p.box((x, y + d / 2, z + 1.1), (.6, .24, .5), LIGHT if p.rng.random() < .3 else DARK)
    p.tube([(0, 6, 9), (0, 6, 13.5)], .16).bar((-2.4, 6, 11.6), (2.4, 6, 12.0), .14).bar((-1.4, 6, 12.8), (1.4, 6, 12.6), .12)
    for s in (-1, 1):                                     # hangar cheeks with dark mouths
        p.at((s * 8.0, 8.4, -.6))
        p.along([(-3.6, octo(1.5, 1.6, .5)), (-2.6, octo(2.1, 2.3, .6)), (3.2, octo(2.1, 2.3, .6)), (4.4, octo(1.7, 1.8, .5))], PAINT, METAL)
        p.box((0, 4.35, 0), (2.4, .3, 2.4), DARK)
        p.at()
    return p.mount("aft", (0, 0, 0))


def bow_split():
    """Bow torn open along its length."""
    p = Part("bow_split", 5)
    st = [(0, 1.0), (2.4, 1.0), (4.8, .99), (7.2, .95), (9.6, .88), (12, .76), (14.4, .58), (16.5, .36)]
    p.hull([(y, J(k)) for y, k in st], torn=(5, 0), miss=.12, metal=.3, decks=3)
    p.tube([(-3, 14.4, 2), (-4.6, 17.5, 2.6), (-7.2, 18.6, 1.6)], [.5, .35, .1], METAL)
    p.tube([(2.6, 15, 1.4), (3.2, 18.8, 1.8), (4.6, 21, 3)], [.4, .28, .08], METAL)
    return p.mount("aft", (0, 0, 0))


def mid_hold():
    p = Part("mid_hold")
    st = [(-13 + 2.6 * i, 1.0 if i not in (5,) else 1.03) for i in range(11)]
    p.hull([(y, J(k)) for y, k in st], torn=(3, 3), miss=.08, paint2=lambda i, j: i in (4, 5) and j in (4, 5, 6, 7, 12, 13, 14, 15))
    for y in (-3.6, 0, 3.6):                              # cargo hatches, one blown open
        if y == 3.6:
            p.box((0, y, H + .1), (6.2, 2.7, .3), DARK)
            p.at((2.8, y, H + 1.3), (0, 58, 6)).box((0, 0, 0), (5.8, 2.6, .28), PAINT, .1).at()
        else:
            p.box((0, y, H + .25), (6.6, 3.0, .6), METAL, .18).box((0, y, H + .5), (5.4, 1.9, .35), PAINT, .1)
    for s in (-1, 1):
        p.tube([(s * 3.9, -7, H + .4), (s * 3.9, 6, H + .4), (s * 4.6, 9, H + 1.2)], .26, METAL)
        for y in (-5, -1.5, 2, 5):
            p.box((s * (W + .2), y, 0), (.7, .7, 5.4), METAL, .12)
    return p.mount("fore", (0, 12, 0)).mount("aft", (0, -12, 0))


def mid_truss():
    """Open spine with the last containers still on it."""
    p = Part("mid_truss")
    p.truss(-14, 14, 1.7, 1.7, 3.5, .2, METAL, .12)
    p.lathe([(-12, .62), (11, .62)], METAL, 10).tube([(.9, -13, .9), (.9, 12, .9), (2, 15, 2.2)], .16)
    slots = [(s * 3.7, y, z) for y in (-9.6, -3.2, 3.2, 9.6) for s in (-1, 1) for z in (-1.6, 1.6)]
    for x, y, z in slots:
        if p.rng.random() < .28:
            continue
        crooked = p.rng.random() < .25
        p.at((x + (p.rng.uniform(.6, 1.6) * (1 if x > 0 else -1) if crooked else 0), y, z), (p.rng.uniform(-9, 9), p.rng.uniform(-14, 14), p.rng.uniform(-20, 20)) if crooked else (0, 0, 0))
        crate(p, 2.7, 6.0, 2.8, p.rng.choice((PAINT, PAINT, PAINT2, METAL)))
        p.at()
    for y in (-13.8, -6.4, 0, 6.4, 13.8):
        p.box((0, y, 0), (4.6, .5, 4.6), PAINT, .5)
    return p.mount("fore", (0, 14, 0)).mount("aft", (0, -14, 0))


def crate(p, w, d, h, code, ribs=6):
    """Shipping container centred at the origin of the current transform, long side on y."""
    p.box((0, 0, 0), (w * .94, d * .96, h * .94), code)
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.bar((sx * w * .48, -d / 2, sz * h * .48), (sx * w * .48, d / 2, sz * h * .48), .2, METAL)
    for i in range(ribs):
        y = -d * .42 + d * .84 * i / (ribs - 1)
        p.box((0, y, 0), (w, d * .035, h), code)
    for sy in (-1, 1):
        p.box((0, sy * d * .485, 0), (w * 1.02, d * .03, h * 1.02), METAL)


def mid_tanks():
    p = Part("mid_tanks")
    p.truss(-11, 11, 2.0, 1.4, 3.6, .2, METAL, .1)
    for i, y in enumerate((-6.4, 0, 6.4)):
        for s in (-1, 1):
            if i == 2 and s == 1:      # burst tank: open shell with a jagged edge
                n = 12
                for a in range(n):
                    if a in (2, 3, 4):
                        continue
                    for lv in range(4):
                        if p.rng.random() < .18 + lv * .16:
                            continue
                        q = []
                        for (u, v) in ((a, lv), (a + 1, lv), (a + 1, lv + 1), (a, lv + 1)):
                            th, ph = TAU * u / n, -1.35 + v * .62
                            r = 3.1 + (p.rng.uniform(0, .5) if lv > 2 else 0)
                            q.append((s * 4.7 + r * math.cos(th) * math.cos(ph), y + r * math.sin(th) * math.cos(ph), r * math.sin(ph)))
                        p.slab(q, .2, PAINT2 if lv % 2 else METAL, .06)
                continue
            p.lathe([(-3.1, .3), (-2.7, 1.6), (-1.6, 2.7), (0, 3.1), (1.6, 2.7), (2.7, 1.6), (3.1, .3)], PAINT2, 14, (s * 4.7, y, 0), "z")
            p.lathe([(-.28, 3.25), (.28, 3.25)], METAL, 14, (s * 4.7, y, 0), "z")
            p.lathe([(3.0, .7), (3.6, .7)], METAL, 8, (s * 4.7, y, 0), "z")
            p.bar((s * 1.8, y, 0), (s * 2.4, y, 0), 1.2, METAL)
    p.tube([(-4.7, -6.4, 3.4), (-4.7, 6.4, 3.4)], .22).tube([(4.7, -6.4, 3.4), (4.7, 1.4, 3.4), (3.6, 4.4, 5.2)], .22)
    return p.mount("fore", (0, 11, 0)).mount("aft", (0, -11, 0))


def stern_triple():
    p = Part("stern_triple")
    st = [(-15, .92), (-12.4, 1.04), (-9.8, 1.1), (-7.2, 1.1), (-4.8, 1.04), (-2.4, 1.0), (0, 1.0)]
    p.hull([(y, J(k)) for y, k in st], torn=(0, 3), miss=.05, paint2=lambda i, j: i == 1)
    for x, z, r in ((-4.4, -.4, 2.3), (4.4, -.4, 2.3), (0, .8, 2.7)):
        p.bell((x, -14.6, z), r, 4.6)
    for s in (-1, 1):                                     # radiator fins
        p.at((s * 8.0, -8.6, .6), (0, s * 12, 0))
        for k in range(5):
            if s > 0 and k == 3:
                continue
            p.box((s * 1.6, -2.8 + k * 1.4, 0), (5.2 - .4 * k, 1.1, .16), METAL if k % 2 else PAINT)
        p.bar((-1.2, -3.4, 0), (s * 1.0, 3.4, 0), .3)
        p.at()
    for x in (-2.6, 2.6):
        p.tube([(x, -12.8, H + .5), (x, -5, H + .5), (x * .5, -2.4, H + 1.4)], .3)
    p.lathe([(H, 1.5), (H + 1.6, 1.3)], PAINT, 10, (0, -8.8, 0), "z").lathe([(H + 1.6, 1.0), (H + 1.7, 1.0)], DARK, 10, (0, -8.8, 0), "z")
    return p.mount("fore", (0, 0, 0))


def stern_drum():
    """One huge engine, half its cladding gone."""
    p = Part("stern_drum")
    prof = lambda r: ngon(r, 16, TAU / 32)
    p.hull([(y, prof(r)) for y, r in ((-14, 4.2), (-11.6, 5.6), (-9.2, 6.4), (-6.8, 6.6), (-4.4, 6.4), (-2.2, 5.8), (0, 5.4))], torn=(0, 2), miss=.3, metal=.3, core=.8)
    p.bell((0, -13.4, 0), 4.4, 6.2, METAL, 18)
    for i in range(6):                                    # feed pipes over the bared core
        a = TAU * i / 6 + .3
        c, s = math.cos(a), math.sin(a)
        p.tube([(c * 6.9, -3, s * 6.9), (c * 7.0, -9, s * 7.0), (c * 5.4, -13, s * 5.4), (c * 3.0, -14.6, s * 3.0)], .3, METAL)
    return p.mount("fore", (0, 0, 0))


def stern_torn():
    """Stern with one side blown off."""
    p = Part("stern_torn", 11)
    p.hull([(y, J(k)) for y, k in ((-13, .9), (-10.6, 1.0), (-8.2, 1.04), (-5.8, 1.04), (-3.4, 1.0), (-1, 1.0), (1, 1.0))], torn=(2, 3), miss=.16, metal=.3, decks=3)
    p.bell((-3.4, -11.2, 0), 2.6, 5)
    p.at((4.6, -14, -1.2), (-14, 9, 24)).bell((0, 0, 0), 2.5, 4.4).at()
    p.tube([(4, -9, 0), (4.6, -12, -.6), (4.4, -13.6, -1.0)], .5, METAL)
    return p.mount("fore", (0, 0, 0))


# ---- loose parts (debris field, scatter of a wreck). Each is one body, about 4 to 10 m.

def _curl(name, nx, ny, sx, sy, bend, seed, hole=.12):
    p = Part(name, seed)
    f = lambda i, j: (sx * (i / nx - .5), sy * (j / ny - .5) + p2[i][j] * .3, bend * ((i / nx - .5) ** 2) * 4 + p2[i][j])
    p2 = [[p.rng.uniform(-.25, .25) for _ in range(ny + 1)] for _ in range(nx + 1)]
    for i in range(nx):
        for j in range(ny):
            if (i in (0, nx - 1) or j in (0, ny - 1)) and p.rng.random() < .22 or p.rng.random() < hole * .5:
                continue
            p.slab([f(i, j), f(i + 1, j), f(i + 1, j + 1), f(i, j + 1)], .2, PAINT if p.rng.random() > .3 else METAL, .05)
    for j in range(0, ny + 1, 2):
        p.tube([(a, b, c - .28) for a, b, c in (f(i, j) for i in range(nx + 1))], .16, METAL, 4)
    return p


def loose_plate():
    return _curl("loose_plate", 5, 4, 7.0, 5.6, 1.6, 3)


def loose_skin():
    return _curl("loose_skin", 6, 3, 9.5, 4.2, 3.2, 9, .3)


def loose_girder():
    p = Part("loose_girder", 4)
    p.truss(-4.6, 3.2, .8, .8, 1.9, .12, METAL, .2)
    p.at((0, 3.2, 0), (24, 0, -16)).truss(0, 2.8, .8, .8, 1.4, .12, METAL, .4).at()
    p.slab([(-1.0, -3, 1.0), (1.4, -3, 1.0), (1.2, .6, 1.2), (-1.2, .2, 1.1)], .18, PAINT)
    return p


def loose_rib():
    p = Part("loose_rib", 8)
    pr = octo(5, 3.8, 1.6)
    for y in (0, 2.2):
        for a, b in list(zip(pr, pr[1:]))[1:5 + (y == 0)]:
            p.bar((a[0], y, a[1]), (b[0], y, b[1]), .42)
    for i in (1, 2, 3, 4):
        p.bar((pr[i][0], -.8, pr[i][1]), (pr[i][0], 3.2 - i * .3, pr[i][1]), .24)
    for i in (1, 3):
        a, b = pr[i], pr[i + 1]
        p.slab([(a[0], 0, a[1]), (b[0], 0, b[1]), (b[0], 2.2, b[1]), (a[0], 2.2, a[1])], .22, PAINT, .1)
    return p


def loose_bell():
    p = Part("loose_bell")
    p.bell((0, 1.6, 0), 2.2, 4.0)
    p.lathe([(1.4, 1.5), (2.8, 1.1), (3.4, .5)], METAL, 10)
    for i in range(3):
        a = TAU * i / 3
        p.tube([(1.2 * math.cos(a), 2, 1.2 * math.sin(a)), (1.7 * math.cos(a), 3.4, 1.7 * math.sin(a)), (2.4 * math.cos(a + .5), 4.4, 2.0 * math.sin(a + .5))], .16)
    return p


def loose_tank():
    p = Part("loose_tank")
    p.lathe([(-3.2, .3), (-2.9, 1.2), (-2.2, 1.7), (2.0, 1.7)], PAINT2, 12, caps=DARK)
    p.lathe([(2.0, 1.45), (2.04, 1.45)], DARK, 12)
    for y in (-1.8, .2):
        p.lathe([(y - .14, 1.85), (y + .14, 1.85)], METAL, 12)
    for a in range(0, 12, 2):
        t = TAU * a / 12
        p.slab([(1.7 * math.cos(t), 2, 1.7 * math.sin(t)), (1.7 * math.cos(t + .5), 2, 1.7 * math.sin(t + .5)), (2.3 * math.cos(t + .4), 3.2, 2.3 * math.sin(t + .4)), (2.2 * math.cos(t + .1), 2.9, 2.2 * math.sin(t + .1))], .12, METAL)
    p.tube([(0, -3, 1.2), (0, -1, 2.1), (0, 1.4, 2.1)], .14)
    return p


def loose_pipes():
    p = Part("loose_pipes", 6)
    for i in range(6):
        x, z = (i % 3 - 1) * .62, (i // 3) * .62
        L = p.rng.uniform(2.6, 4.4)
        p.tube([(x, -L, z), (x, L * .5, z), (x + p.rng.uniform(-1, 1), L, z + p.rng.uniform(-.8, 1.2))], .24, METAL if i % 2 else PAINT, 7, DARK)
    for y in (-1.6, .6):
        p.box((0, y, .3), (2.3, .3, 1.6), METAL, .1)
    return p


def loose_chunk():
    p = Part("loose_chunk", 12)
    st = [(-4, .5), (-2, .56), (0, .58), (2, .54), (4, .5)]
    p.hull([(y, J(k)) for y, k in st], torn=(2, 2), miss=.12, metal=.35, decks=1)
    return p


PARTS = [bow_wedge, bow_bridge, bow_split, mid_hold, mid_truss, mid_tanks, stern_triple, stern_drum, stern_torn,
         loose_plate, loose_skin, loose_girder, loose_rib, loose_bell, loose_tank, loose_pipes, loose_chunk]
if __name__ == "__main__":
    run("wreck", PARTS, cols=6, gap=5, res=(1800, 1300))

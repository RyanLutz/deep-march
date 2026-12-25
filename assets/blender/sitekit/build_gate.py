"""Jump gate kit: ring segments. 24 segments make the ring (inner 260 m, outer 300 m). A segment stands at the top of
the ring: x along the ring, z outward from radius 280 (the origin), y along the hole axis. 15 degrees, about 73 m long."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sitekit import *

R, N = 280.0, 24
A = TAU / N / 2


def pol(t, r, y):
    """t: angle from the segment middle, r: radius from the ring centre."""
    return (r * math.sin(t), y, r * math.cos(t) - R)


def arc(p, t0, t1, prof, code, n=3, caps=None):
    """Sweep of a profile [(radial offset, y)] along the ring."""
    return p.loft([[pol(t0 + (t1 - t0) * i / n, R + q, y) for q, y in prof] for i in range(n + 1)], code, caps)


def rect(r0, r1, y, c=0.0, yc=0.0):
    if c <= 0:
        return [(r0, yc - y), (r1, yc - y), (r1, yc + y), (r0, yc + y)]
    return [(r0, yc - y + c), (r0 + c, yc - y), (r1 - c, yc - y), (r1, yc - y + c), (r1, yc + y - c), (r1 - c, yc + y), (r0 + c, yc + y), (r0, yc + y - c)]


def frame(p):
    """What every segment has: the core beam, end collars, the inner field rail with its lights."""
    arc(p, -A, A, rect(-9, 9, 11, 4), DARK, 4)
    for s in (-1, 1):
        arc(p, s * A, s * A * .9, rect(-15, 14, 16, 5), METAL, 1)
        arc(p, s * A * .87, s * A * .83, rect(-13, 12, 14, 4), PAINT, 1)
    arc(p, -A * .8, A * .8, rect(-20, -16, 5, 1.2), METAL, 4)
    arc(p, -A * .78, A * .78, rect(-20.6, -19.8, 2.0), LIGHT, 4)
    for k in range(5):
        t = A * .8 * (k / 2 - 1)
        arc(p, t - .006, t + .006, rect(-19, -8, 3.4), METAL, 1)


def gate_plain():
    p = Part("gate_plain")
    frame(p)
    rows = [(rect(9, 13, 9), 0), (rect(-8, 8, 2.2, 0, 13), 1), (rect(-8, 8, 2.2, 0, -13), 1)]
    for k in range(6):                                    # armour plates, uneven depth
        t0 = -A * .8 + A * 1.6 * k / 6
        t1 = t0 + A * 1.6 / 6 - .004
        for pr, side in rows:
            d = p.rng.choice((0, 0, .8, 1.5))
            q = [(a + (d if not side else 0), b + (d if side and b > 0 else -d if side else 0)) for a, b in pr]
            arc(p, t0, t1, q, PAINT2 if (k in (2, 3) and side) else PAINT, 1)
    for s in (-1, 1):
        arc(p, -A * .8, A * .8, rect(-13, -11, 1.0, 0, s * 9), METAL, 4)
        for k in (-1, 1):
            arc(p, k * A * .5 - .004, k * A * .5 + .004, rect(-3, 1, .5, 0, s * 15.4), LIGHT, 1)
    return p


def gate_coil():
    """Field coil: fat hoops round the beam, fed by pipes."""
    p = Part("gate_coil")
    frame(p)
    for k in range(7):
        t = A * .72 * (k / 3 - 1)
        big = k % 2 == 0
        arc(p, t - .008, t + .008, rect(-14.5 if big else -12, 17 if big else 14, 18 if big else 15, 6), PAINT if big else METAL, 1)
        if big and k not in (0, 6):
            arc(p, t - .003, t + .003, rect(16, 17.8, 6), LIGHT, 1)
    for s in (-1, 1):
        p.tube([pol(-A * .85 + A * 1.7 * i / 6, R + 13, s * 9) for i in range(7)], 1.3, METAL, 8)
        p.tube([pol(-A * .85 + A * 1.7 * i / 6, R + 15.6, s * 6) for i in range(7)], .8, METAL, 6)
    return p


def gate_tower():
    """Control tower with windows and a mast, and a docking arm under it."""
    p = Part("gate_tower")
    frame(p)
    arc(p, -A * .8, A * .8, rect(9, 15, 17, 4), PAINT, 3)
    p.at((0, 0, 15))
    p.loft([[(x, y, 0) for x, y in octo(16, 13, 5)], [(x, y, 7) for x, y in octo(14, 11.5, 4.5)]], PAINT2)
    p.loft([[(x, y, 7) for x, y in octo(10, 8, 3)], [(x, y, 20) for x, y in octo(8, 6.5, 2.5)]], PAINT)
    p.loft([[(x, y, 20) for x, y in octo(11, 9, 3.5)], [(x, y, 26) for x, y in octo(12, 10, 4)], [(x, y, 28) for x, y in octo(9, 7.5, 3)]], PAINT2)
    for s in (-1, 1):
        for k in range(6):
            p.box((-7.5 + 3 * k, s * 9.55, 23), (1.9, .8, 1.7), LIGHT if k not in (1,) else DARK)
        for z in (10, 13, 16):
            for x in (-4, 0, 4):
                p.box((x, s * 7.4, z), (1.6, 1.0, .9), LIGHT if p.rng.random() < .6 else DARK)
    p.tube([(0, 0, 28), (0, 0, 46)], [.8, .25]).bar((-5, 0, 38), (5, 0, 38), .5).bar((-3, 0, 42), (3, 0, 42), .4)
    p.dish((5.5, 0, 29), 4, 1.3).lathe([(45.5, .9), (47, .5)], LIGHT, 8, axis="z")
    p.at()
    for s in (-1, 1):
        arc(p, -A * .75, A * .75, rect(-7, 7, 2.5, 0, s * 13.5), PAINT2 if s > 0 else PAINT, 3)
    return p


def gate_emitter():
    """Field emitter: a long horn pointing to the ring centre, between two radiators."""
    p = Part("gate_emitter")
    frame(p)
    arc(p, -A * .8, A * .8, rect(9, 13, 13, 3), PAINT, 3)
    p.at((0, 0, 0))
    p.lathe([(-36, .8), (-33, 2.2), (-24, 4.6), (-21, 7.5), (-8, 8.5)], METAL, 12, axis="z")
    p.lathe([(-39, .4), (-36, 1.4), (-34, .6)], LIGHT, 10, axis="z")
    for z, r in ((-30, 4.2), (-26, 5.4), (-22, 8.6)):
        p.lathe([(z - .6, r), (z + .6, r)], PAINT, 12, axis="z")
    for s in (-1, 1):
        for k in range(6):
            y = s * (13 + k * 0)
            t = A * .7 * (k / 2.5 - 1)
            arc(p, t - .010, t + .010, rect(-6 + (k % 2), 24 - (k % 2) * 3, .5, 0, s * 15), METAL if k % 2 else PAINT, 1)
        p.tube([pol(-A * .8, R + 4, s * 14.4), pol(0, R + 4, s * 14.4), pol(A * .8, R + 4, s * 14.4)], .9, METAL)
    return p


def gate_beacon():
    """Approach light arm at the entry plane (one per side of the ring)."""
    p = Part("gate_beacon")
    frame(p)
    for s in (-1, 1):
        arc(p, -A * .8, A * .8, rect(-9, 10, 2, 0, s * 13), PAINT, 3)
        p.at((0, s * 14, 4), (0, 0, 0))
        p.truss(0 if s > 0 else -44, 44 if s > 0 else 0, 2.2, 2.2, 5.5, .35)
        for k in range(4):
            y = s * (10 + k * 10)
            p.box((0, y, 3.2), (2.4, 2.4, 1.6), LIGHT, .4)
        p.box((0, s * 45, 0), (7, 4, 7), PAINT2, 1.5).box((0, s * 47.4, 0), (3.5, 1.2, 3.5), LIGHT, .4)
        p.at()
    arc(p, -A * .7, A * .7, rect(9, 14, 10, 3), PAINT2, 3)
    return p


PARTS = [gate_plain, gate_coil, gate_tower, gate_emitter, gate_beacon]
if __name__ == "__main__":
    run("gate", PARTS, cols=3, gap=16, res=(1800, 1100), azim=-34, elev=34)

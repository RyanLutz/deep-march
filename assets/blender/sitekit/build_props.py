"""Props kit: containers, escape pod, probes, buoy, satellites, mine. One part = one body."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sitekit import *


def container(name, w, d, h, code, dents=0, open_door=False, band=None):
    p = Part(name)
    p.box((0, 0, 0), (w * .93, d * .95, h * .93), code)
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.bar((sx * w * .47, -d / 2, sz * h * .47), (sx * w * .47, d / 2, sz * h * .47), .16)
            for sy in (-1, 1):
                p.box((sx * w * .46, sy * d * .48, sz * h * .46), (.32, .32, .32), METAL, .06)
    n = 9
    for i in range(n):                                    # corrugated walls and roof
        y = -d * .4 + d * .8 * i / (n - 1)
        c = band if band is not None and i in (3, 4, 5) else code
        p.box((0, y, 0), (w * .985, d * .042, h * .985), c)
    for sy in (-1, 1):                                    # end frames
        for z in (-1, 1):
            p.bar((-w * .47, sy * d * .49, z * h * .47), (w * .47, sy * d * .49, z * h * .47), .16)
        for x in (-1, 1):
            p.bar((x * w * .47, sy * d * .49, -h * .47), (x * w * .47, sy * d * .49, h * .47), .16)
    y = d * .485
    if open_door:
        p.box((0, y, 0), (w * .84, .06, h * .84), DARK)
        p.at((w * .46, y, 0), (0, 0, -62)).box((-w * .22, 0, 0), (w * .43, .1, h * .84), code).at()
        p.at((-w * .46, y, 0), (0, 0, 14)).box((w * .22, 0, 0), (w * .43, .1, h * .84), code).at()
    else:
        for x in (-.28, -.12, .12, .28):
            p.tube([(x * w, y + .08, -h * .4), (x * w, y + .08, h * .4)], .045, METAL, 5)
        p.box((0, y + .05, .1), (.5, .12, .22), METAL, .03)
    p.box((w * .3, -d * .3, h * .5), (.36, .36, .1), LIGHT)
    p.box((-w * .3, d * .3, h * .5), (.36, .36, .1), LIGHT)
    return p


def container_a():
    return container("container_a", 2.5, 4.2, 2.5, PAINT, band=PAINT2)


def container_b():
    return container("container_b", 2.5, 4.2, 2.5, PAINT2, band=PAINT, open_door=True)


def container_tank():
    p = Part("container_tank")
    p.lathe([(-1.9, .5), (-1.6, .95), (1.6, .95), (1.9, .5)], PAINT2, 14)
    for y in (-1.0, 0, 1.0):
        p.lathe([(y - .07, 1.02), (y + .07, 1.02)], PAINT if y == 0 else METAL, 14)
    for x in (-1.15, 1.15):
        for z in (-1.15, 1.15):
            p.bar((x, -2.1, z), (x, 2.1, z), .17)
    for y in (-2.05, 2.05):
        for a, b in (((-1.15, -1.15), (1.15, -1.15)), ((1.15, -1.15), (1.15, 1.15)), ((1.15, 1.15), (-1.15, 1.15)), ((-1.15, 1.15), (-1.15, -1.15)), ((-1.15, -1.15), (1.15, 1.15))):
            p.bar((a[0], y, a[1]), (b[0], y, b[1]), .15)
    p.lathe([(.9, .34), (1.2, .34)], METAL, 8, axis="z").box((0, 0, 1.24), (.3, .3, .08), LIGHT)
    return p


def cargo_cluster():
    """Dropped cargo: three small crates and a drum netted to a pallet frame."""
    p = Part("cargo_cluster")
    for x in (-1.6, 0, 1.6):
        p.bar((x, -2.5, -1.2), (x, 2.5, -1.2), .2)
    for y in (-2.3, 0, 2.3):
        p.bar((-1.7, y, -1.05), (1.7, y, -1.05), .16)
    for (x, y, z), s, c, r in (((-.75, -1.3, -.1), (1.6, 1.9, 1.7), PAINT, 3), ((.95, -1.2, -.25), (1.5, 1.9, 1.4), PAINT2, -5), ((-.6, 1.1, -.2), (1.9, 1.8, 1.5), METAL, 7), ((-.5, -.6, 1.1), (1.5, 1.4, .9), PAINT, 18)):
        p.at((x, y, z), (0, 0, r)).box((0, 0, 0), s, c, .1)
        p.box((0, 0, 0), (s[0] * 1.04, .16, s[2] * 1.04), METAL).box((0, 0, s[2] / 2 + .03), (.3, .3, .06), LIGHT).at()
    p.lathe([(-.95, .5), (-.85, .62), (.75, .62), (.85, .5)], PAINT, 12, (1.05, 1.2, -.05), "z")
    for z in (-.4, .3):
        p.lathe([(z - .05, .67), (z + .05, .67)], METAL, 12, (1.05, 1.2, -.05), "z")
    for x in (-1.2, .5):                                   # straps
        p.tube([(x, -2.5, -1.1), (x, -2.35, .9), (x, -.6, 1.62), (x, 1.9, .75), (x, 2.45, -1.1)], .05, METAL, 4)
    return p


def escape_pod():
    p = Part("escape_pod")
    p.lathe([(-1.5, 1.15), (-1.2, 1.35), (-.2, 1.38), (.8, 1.1), (1.5, .6), (1.75, .28)], PAINT2, 14)
    p.lathe([(-.34, 1.43), (-.08, 1.43)], PAINT, 14).lathe([(-1.32, 1.42), (-1.16, 1.42)], METAL, 14)
    p.lathe([(-1.75, .95), (-1.5, 1.15)], DARK, 14)       # heat shield
    p.bell((0, -1.6, 0), .5, .6)
    for i in range(4):                                    # windows, thruster packs and grab rails
        a = TAU * i / 4 + TAU / 8
        c, s = math.cos(a), math.sin(a)
        p.tube([(c * .98, .75, s * .98), (c * 1.0, .95, s * 1.0)], .24, LIGHT if i % 2 else DARK, 8)
        b = a + TAU / 8
        c, s = math.cos(b), math.sin(b)
        p.tube([(c * 1.36, -.95, s * 1.36), (c * 1.62, -.95, s * 1.62), (c * 1.66, -1.4, s * 1.66)], [.2, .22, .3], METAL, 6, DARK)
    p.lathe([(1.7, .3), (1.86, .3)], METAL, 10).lathe([(1.86, .16), (2.02, .1)], LIGHT, 8)
    p.box((0, .1, 1.38), (.7, .9, .14), PAINT, .05).box((0, .1, 1.47), (.16, .5, .06), METAL)
    return p


def _panel(p, x0, x1, hw, z=0, code=DARK, cells=3, broken=0):
    """Solar wing along x with a frame."""
    s = 1 if x1 > x0 else -1
    L = abs(x1 - x0) / cells
    for i in range(cells):
        if i >= cells - broken:
            continue
        a, b = x0 + s * (i * L + .06), x0 + s * ((i + 1) * L - .06)
        for k in range(2):
            y0, y1 = (-hw, -.05) if k == 0 else (.05, hw)
            p.slab([(a, y0, z), (b, y0, z), (b, y1, z), (a, y1, z)] if s > 0 else [(b, y0, z), (a, y0, z), (a, y1, z), (b, y1, z)], .07, code, .03)
    e = x0 + s * (cells - broken + (.45 if broken else 0)) * L
    for y in (-hw, 0, hw):
        p.bar((x0, y, z - .04), (e if y else x1 if not broken else e, y, z - .04), .09)
    for i in range(cells + 1 - broken):
        p.bar((x0 + s * i * L, -hw, z - .04), (x0 + s * i * L, hw, z - .04), .09)


def research_probe():
    p = Part("research_probe")
    p.lathe([(-1.5, .7), (-1.3, .95), (1.1, .95), (1.4, .7)], PAINT2, 8)
    for y in (-.7, .5):
        p.lathe([(y - .08, 1.02), (y + .08, 1.02)], METAL, 8)
    p.dish((0, .1, 1.35), 1.55, .55).tube([(0, .1, .8), (0, .1, 1.45)], .22)
    for s in (-1, 1):
        p.bar((s * .9, 0, 0), (s * 1.5, 0, 0), .2)
        _panel(p, s * 1.5, s * 4.5, .95)
    p.tube([(0, 1.3, 0), (0, 3.7, 0)], .08).lathe([(3.5, .2), (3.8, .26), (4.0, .1)], METAL, 8)     # sensor boom
    p.tube([(0, 2.4, 0), (.7, 2.4, .3)], .05).box((.8, 2.4, .35), (.3, .3, .3), METAL, .05)
    p.tube([(-.5, -1.4, -.4), (-.5, -2.6, -.9)], .06).tube([(.5, -1.4, -.4), (.5, -2.6, -.9)], .06)
    for x, y in ((-.5, .9), (.5, .9)):
        p.box((x, y, .92), (.24, .24, .12), LIGHT)
    p.box((0, -.95, .95), (.7, .5, .2), PAINT, .05).bell((0, -1.45, 0), .36, .5)
    return p


def dead_probe():
    p = Part("dead_probe", 3)
    p.lathe([(-1.9, .55), (-1.6, .85), (1.2, .85), (1.7, .5)], PAINT, 8)
    p.lathe([(-.6, .92), (-.4, .92)], METAL, 8).lathe([(.7, .92), (.9, .92)], METAL, 8)
    p.box((.1, .15, .84), (.8, 1.0, .06), DARK)            # torn hatch, cover on its hinge
    p.at((.55, .15, .9), (0, -118, 8)).box((-.4, 0, 0), (.8, 1.0, .06), PAINT).at()
    for k in range(4):
        p.tube([(-.1 + k * .12, .1, .8), (-.2 + k * .2, .3 - k * .1, 1.3), (.1 + k * .3, .5 - k * .2, 1.5 + .1 * k)], .03, METAL, 4)
    p.bar((-.8, 0, 0), (-1.3, 0, .05), .18)
    _panel(p, -1.3, -4.0, .8, .05, broken=1)
    p.tube([(.8, 0, 0), (1.3, -.1, -.1), (1.6, -.5, -.5)], .09)                                       # other wing gone
    p.tube([(0, 1.6, 0), (0, 2.5, .1), (.5, 3.1, .7)], .07)
    p.at((-.3, -1.0, 1.25), (30, -24, 0)).dish((0, 0, 0), .9, .3, METAL, 12).at().tube([(-.2, -1.0, .7), (-.3, -1.0, 1.3)], .1)
    p.bell((0, -1.8, 0), .4, .6)
    return p


def memorial_buoy():
    """An upright needle with a ring of name plates and one warm light."""
    p = Part("memorial_buoy")
    p.lathe([(-3.2, .12), (-2.2, .5), (-1.6, .62), (-1.1, .4)], METAL, 8, axis="z")
    p.lathe([(-1.1, .4), (1.6, .3), (2.9, .1)], PAINT, 6, axis="z")
    p.lathe([(2.9, .16), (3.05, .2), (3.2, .05)], LIGHT, 8, axis="z")
    n = 12
    for i in range(n):
        a, b = TAU * i / n, TAU * (i + 1) / n
        p.bar((1.75 * math.cos(a), 1.75 * math.sin(a), -.3), (1.75 * math.cos(b), 1.75 * math.sin(b), -.3), .12)
        t = a + TAU / n / 2
        if i % 3:
            p.at((1.72 * math.cos(t), 1.72 * math.sin(t), 0), (0, 0, math.degrees(t))).box((0, 0, .02), (.08, .62, .7), PAINT2, .03).at()
        else:
            p.bar((.35 * math.cos(t), .35 * math.sin(t), -.6), (1.72 * math.cos(t), 1.72 * math.sin(t), -.3), .12)
    p.lathe([(-.45, .5), (-.3, .56), (-.15, .5)], LIGHT, 10, axis="z")
    for i in range(4):
        a = TAU * i / 4 + .4
        p.tube([(.5 * math.cos(a), .5 * math.sin(a), -2.0), (1.0 * math.cos(a), 1.0 * math.sin(a), -2.7)], [.16, .06], METAL, 5)
    return p


def satellite_a():
    """Old relay: long bus, one wing bent, dish cracked. About 22 m across."""
    p = Part("satellite_a", 7)
    prof = lambda k=1: split(octo(1.7 * k, 1.5 * k, .5 * k), 1)
    p.hull([(y, prof(k)) for y, k in ((-4, .85), (-2.6, 1), (-1.2, 1), (.2, 1), (1.6, 1), (3, 1), (4, .8))], miss=.08, t=.12, inset=.04, metal=.25, ribs=False, paint2=lambda i, j: i in (1, 4))
    _panel(p, 2.4, 10.4, 1.9, 0, cells=5)
    p.bar((1.6, 0, 0), (2.4, 0, 0), .3)
    p.bar((-1.6, 0, 0), (-2.4, 0, 0), .3)
    p.at((-2.4, 0, 0), (0, 26, 9))
    _panel(p, 0, -8, 1.9, 0, cells=5, broken=2)
    p.at((.2, 1.9, 2.7), (18, 12, 0)).dish((0, 0, 0), 2.7, .9, PAINT2, 18).at()
    p.tube([(0, 1.6, 1.4), (.2, 1.9, 2.8)], .3)
    p.tube([(-.8, -2.6, 1.4), (-.8, -2.6, 3.9)], .08).tube([(-.4, -3.2, 1.4), (-.1, -3.9, 3.2)], .06)
    for s in (-1, 1):
        p.lathe([(-1.0, .2), (-.8, .5), (.8, .5), (1.0, .2)], METAL, 10, (s * 1.0, -2.2, -1.9))
    p.bell((0, -3.9, 0), .7, 1.0)
    return p


def satellite_b():
    """Ring satellite: drum hub, spokes, a rim with a gap."""
    p = Part("satellite_b", 2)
    p.lathe([(-1.9, .9), (-1.6, 1.3), (1.4, 1.3), (1.8, .8)], PAINT2, 12, axis="z")
    for z in (-.9, .7):
        p.lathe([(z - .1, 1.42), (z + .1, 1.42)], PAINT, 12, axis="z")
    n = 16
    for i in range(n):
        if i in (3, 4, 5):
            continue
        a, b = TAU * i / n, TAU * (i + 1) / n
        q = lambda r, t, z: (r * math.cos(t), r * math.sin(t), z)
        p.solid([q(r, t, z) for t in (a + .02, b - .02) for r, z in ((5.0, -.5), (6.0, -.35), (6.0, .35), (5.0, .5))],
                [(0, 1, 2, 3), (7, 6, 5, 4)] + [(k, (k + 1) % 4, (k + 1) % 4 + 4, k + 4) for k in range(4)], PAINT if i % 4 else METAL)
        if i % 2 == 0:
            p.slab([q(5.15, a + .06, .5), q(5.85, a + .06, .42), q(5.85, b - .06, .42), q(5.15, b - .06, .5)], .08, DARK)
    for i in (0, 7, 11, 14):
        a = TAU * i / n
        p.bar((1.2 * math.cos(a), 1.2 * math.sin(a), 0), (5.1 * math.cos(a), 5.1 * math.sin(a), 0), .26)
    a = TAU * 4 / n
    p.tube([(1.2 * math.cos(a), 1.2 * math.sin(a), 0), (3.2 * math.cos(a), 3.2 * math.sin(a), 0), (3.9, 3.0, 1.2)], .15)
    p.dish((0, 0, 2.2), 1.7, .5).tube([(0, 0, 1.6), (0, 0, 2.3)], .2)
    p.tube([(0, 0, -1.8), (0, 0, -4.4)], .1).tube([(-.8, 0, -3.6), (.8, 0, -3.6)], .06)
    return p


def mine():
    """Unit radius body (the game scales it). Plated ball, contact horns, a socket on top for the light."""
    p = Part("mine")
    n, rows = 12, 6
    p.lathe([(-.86, .1), (-.6, .62), (0, .86), (.6, .62), (.86, .1)], DARK, 12, axis="z")
    q = lambda i, r: (.97 * math.cos(TAU * i / n) * math.cos(r), .97 * math.sin(TAU * i / n) * math.cos(r), .97 * math.sin(r))
    for k in range(rows):
        a, b = -1.2 + 2.4 * k / rows, -1.2 + 2.4 * (k + 1) / rows
        for i in range(n):
            p.slab([q(i, a), q(i + 1, a), q(i + 1, b), q(i, b)], .1, METAL if k in (2, 3) else PAINT, .03)
    p.lathe([(-.09, 1.04), (.09, 1.04)], PAINT, 12, axis="z")
    dirs = [(1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0)] + [(sx * .6, sy * .6, sz * .53) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
    for d in dirs:
        v = V(d).normalized()
        p.tube([v * .92, v * 1.12], .17, METAL, 8).tube([v * 1.12, v * 1.5], [.085, .05], METAL, 6)
        p.tube([v * 1.46, v * 1.58], .1, PAINT, 6)
    p.lathe([(.88, .32), (1.0, .26)], METAL, 10, axis="z")
    return p


PARTS = [container_a, container_b, container_tank, cargo_cluster, escape_pod, research_probe, dead_probe, memorial_buoy, mine, satellite_a, satellite_b]
if __name__ == "__main__":
    run("props", PARTS, cols=5, gap=1.6, res=(1800, 1100))

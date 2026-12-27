"""Rust Warlords War-Rig (medium raider, about 27 m). Builds content/ships/rust_war_rig/ (kit.blend, ship.tres).
    Blender -b --python pirate_rust_war_rig.py
Look: a flat wedge wider at the stern, behind one bent cow-catcher plow (port end leads), a command tower set off
to starboard, one unequal drive nacelle on each side, a mixed stern bank (drum, box, pipes)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pirate_rust_common import *

AFT, BOW = -9.0, 8.5
CREST = ((-10.8, 8.2), (-6.0, 11.2), (.6, 10.0), (6.8, 6.4))       # the plow's crest: bent, port end leads


def hull():
    p = Part()
    p.body([(AFT, -6.0, 6.0, -1.6, 1.6), (-4.0, -7.6, 7.6, -1.8, 1.8), (2.0, -5.2, 5.2, -1.7, 1.7),
            (BOW, -3.2, 3.2, -1.4, 1.2)], painter=lambda s, i: GREEN if s == 1 and i in (0, 9) else None)
    # bare metal armour squares, set into the deck
    p.slab([(-5.6, -6.5), (-2.4, -6.5), (-2.4, -1.5), (-5.6, -1.5)], 1.72, .3, GREEN)
    p.slab([(-2.2, -8.4), (.9, -8.4), (.9, -1.2), (-2.2, -1.2)], 1.82, .3, GREEN)
    p.pad(-.8, 1.6, 2.4, 1.6, 1.2)                                     # a dead turret ring, scrap
    p.pad(-.8, 1.6, 2.7, .9, 2.0)
    for s, ys in ((-1, (-5.5, -3.0, -.5, 2.0)), (1, (-1.0, 1.0, 3.0))):
        for y in ys:
            x = 7.6 if y <= -4 else 7.6 - (y + 4) * .4 if y <= 2 else 5.2 - (y - 2) * .31
            p.spike((s * x, y, .3), (s, .3, .15), 2.0, .9)
    for x in (-5.0, -3.4):          # pipes along the port deck
        p.pipe([(x, -8.6, 1.9), (x + .6, -1.0, 2.0), (x + 1.4, .6, 1.5)], .34, RED if x < -4 else GREEN)
    return p


def ram():
    p = Part()
    crest = [Vector((x, y)) for x, y in CREST]
    normals = [Vector((-(b - a).y, (b - a).x)).normalized() for a, b in zip(crest, crest[1:])]

    def section(i):
        n0, n1 = normals[max(i - 1, 0)], normals[min(i, len(normals) - 1)]
        n = (n0 + n1).normalized()
        k = 1.0 / n.dot(n1)
        return [(crest[i].x + n.x * o * k, crest[i].y + n.y * o * k, z)
                for o, z in ((-1.5, -1.9), (-1.5, 1.4), (-.5, 1.8), (.4, .3), (1.7, -1.6), (-.3, -2.3))]

    p.loft([section(i) for i in range(len(crest))],
           painter=lambda s, i: GREEN if i == 2 or (i in (3, 4) and s != 1) else None)
    for a, b, n, count in zip(crest, crest[1:], normals, (2, 3, 3)):      # the cow-catcher tines, stubs above
        for i in range(count):
            c = a.lerp(b, (i + .5) / count)

            def at(o, z):
                return (c.x + n.x * o, c.y + n.y * o, z)
            p.beam(at(-.2, 1.0), at(2.0, -1.2), .8, .7, RED)
            p.beam(at(1.6, -.9), at(4.0, -2.2), .75, .6, GREEN, .12)
            p.spike(at(-1.0, 1.6), (n.x * .5, n.y * .5, 1), 1.8, .7)
    for end, n in ((crest[0], normals[0]), (crest[-1], normals[-1])):      # end horns
        d = (end - crest[1]).normalized()
        p.spike((end.x, end.y, .2), (d.x, d.y + .4, .2), 3.6, 1.4, RED)
    # the scoop floor: solid from the hull shoulders to the whole back of the blade, no gap from above
    p.prism([(x, y - .9) for x, y in CREST] + [(5.4, 1.5), (-5.4, 1.5)], -1.45, 1.25)
    for plate in (((-8.4, 7.4), (-5.6, 9.2), (-3.4, 4.6), (-5.2, 3.2)), ((-3.6, 9.2), (-.4, 8.6), (-.8, 6.6), (-3.0, 7.0)),
                  ((2.6, 7.6), (5.2, 6.0), (4.8, 3.0), (3.0, 3.6))):
        p.slab(list(plate), 1.35, .34, GREEN)
    p.socket(-4.2, 12.7, .25, .65, 9.3)
    p.socket(3.0, 10.4, .25, .65, 7.1)
    return p


def house():
    p = Part()
    for x0, x1, y0, y1, z0, z1, col in ((1.2, 6.8, -7.8, -2.0, 1.2, 3.4, RED), (2.0, 6.2, -7.0, -2.8, 3.2, 5.0, RED)):
        p.box(x0, x1, y0, y1, z0, z1, col, shrink=.92)
    p.box(1.9, 6.3, -7.1, -2.6, 4.75, 5.2, GREEN)
    for x in (2.8, 4.1, 5.4):
        p.box(x - .45, x + .45, -3.05, -2.78, 3.9, 4.55, YELLOW)
    for y in (-6.0, -4.6):
        p.box(1.98, 2.35, y - .4, y + .4, 3.9, 4.5, YELLOW)
    for x in (2.2, 3.6, 5.0):
        p.box(x - .35, x + .35, -2.3, -1.85, 1.5, 3.0, GREEN)
    p.pad(4.1, -4.9, 5.7, 1.7, 5.0)
    p.beam((5.9, -6.8, 5.0), (5.9, -6.8, 8.2), .25, .25, GREEN, .12)
    p.beam((5.3, -6.8, 7.4), (6.5, -6.8, 7.4), .14, .14, GREEN)
    p.stack(2.4, -7.4, 3.3, 3.2, .42)
    p.stack(3.5, -7.4, 3.3, 2.6, .34, col=RED)
    return p


def engine():
    p = Part()
    p.body([(AFT - 1.0, -5.6, 5.6, -1.45, 1.45), (AFT + .4, -6.0, 6.0, -1.6, 1.6)], col=GREEN)
    p.drum(-3.3, 0, -9.7, -11.8, 1.7)
    p.box_engine(.8, -.1, -9.7, -11.2, 1.65, 1.35)
    for dx, dz, y1 in ((-.62, .62, -11.6), (.62, .62, -12.4), (0, -.55, -12.0)):
        p.drum(4.1 + dx, dz, -9.7, y1, .62, GREEN if dz < 0 else RED, 8, 1)
    p.loft([[(4.1 + a, y, c) for a, c in rect(1.35, 1.35)(0)] for y in (-9.6, -10.6)], RED)
    for x in (-3.3, .8):
        p.pipe([(x, -10.5, 1.3), (x, -10.5, 2.2), (x, -8.4, 2.2), (x, -8.4, 1.2)], .3, RED)
    return p


def sponson(s, x, y0, y1, r, yt):
    """A drive nacelle hung off one side: stub wing, drum, cone nose, a fin and a turret pad."""
    p = Part()
    p.body([(y0 - 1.6, *sorted((s * 6.0, s * x)), -.7, .6), (y0 + 2.6, *sorted((s * 5.6, s * x)), -.6, .5)], col=GREEN)
    p.drum(s * x, 0, y0, y1, r, RED, 10, 2)
    p.loft([[(s * x + a, y, c) for a, c in round_(q, 10)(0)]
            for y, q in ((y0 - .3, r * 1.06), (y0 + 1.6, r * .8), (y0 + 3.6, .12))], GREEN)
    p.slab([(s * (x + r - .3), y0 - 1.0), (s * (x + r + 2.0), y0 - 3.4), (s * (x + r + 2.0), y0 - 4.6),
            (s * (x + r - .3), y0 - 3.4)], 0, .3, RED)
    p.pad(s * x, yt, r + .55, 1.0, r - .5)
    p.spike((s * (x + r), y0 - .2, 0), (s, .5, 0), 1.6, .6)
    return p


build("rust_war_rig", "War-Rig", "medium raider built from the kit (hull, angled plow, offset tower, drives).",
      "draugr_berserker", [
    ("hull", "hull", None, hull, []),
    ("engine", "engine", (0, AFT, 0), engine, []),
    ("ram", "ram", (0, BOW, 0), ram, [("ram_fixed_1", "socket", "medium", -4.2, 11.3, .25, 0),
                                      ("ram_fixed_2", "socket", "medium", 3.0, 9.0, .25, 0)]),
    ("house", "house", (4.1, -4.9, 1.6), house, [("house_full", "turret", "medium", 4.1, -4.9, 5.7, 0)]),
    ("sponson_l", "sponson_L", (-6.6, -5.0, 0), lambda: sponson(-1, 9.2, -3.2, -10.2, 1.5, -5.4),
     [("sponson_l_partial", "turret", "small", -9.2, -5.4, 2.05, 90)]),
    ("sponson_r", "sponson_R", (6.6, -5.0, 0), lambda: sponson(1, 9.0, -4.4, -9.4, 1.25, -6.0),
     [("sponson_r_partial", "turret", "small", 9.0, -6.0, 1.8, -90)]),
])

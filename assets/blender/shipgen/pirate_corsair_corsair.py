"""Corsair Fleet Corsair (pirate medium raider, about 27 m). Builds content/ships/corsair_corsair/.
    Blender -b --python pirate_corsair_corsair.py
Look: a high-sided spiked raider with two tall boarding flaps swung out from the flanks, a deck house with the big
turret, two octagon side pods on each quarter. Helpers from pirate_corsair_skiff.py."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pirate_corsair_skiff import *

AFT, BOW = -10.0, 8.0
ST = [(AFT, 3.6, 2.0, -2.0), (-6.0, 4.4, 1.8, -2.4), (-1.0, 4.6, 1.8, -2.4), (4.0, 4.0, 1.8, -2.2), (BOW, 2.8, 1.9, -1.6)]
FLAP = (4.3, -2.0, -.6)
HOUSE = (0, -5.8, 1.7)


def hull(bm, color):
    seg, caps = hull_loft(bm, color, ST, ["GRRRG", "RRGRG", "RGRRG", "GRRGG"])
    window(bm, color, [seg[2, i] for i in (0, 9)], .7, .5, GREEN)          # cargo hatch
    plates(bm, color, seg, [(0, 1, "R"), (1, 2, "R"), (2, 1, "G"), (3, 2, "G")], .35, .25)
    window(bm, color, [seg[r, i] for r in (0, 3) for i in (3, 6)], .6, .15)
    for y in (1.6, 3.4, 5.2):      # cargo grate on the foredeck
        box(bm, color, -2.0, 2.0, y - .5, y + .5, 1.5, 2.3, GREEN, .2)


def engine(bm, color):
    front = ring(AFT, 3.6, 2.0, -2.0)
    loft(bm, color, [front, [(x * .8, AFT - 2.0, z * .75) for x, _, z in front]], GREEN,
         lambda s, i: RED if i in (2, 7) else None)
    for s in (1, -1):
        for z in (.9, -1.1):      # stacked octagon side pods
            nozzle(bm, color, octagon(1.0), .95, s * 4.2, z, AFT + 2.5, AFT - 3.2, RED, GREEN)
        box(bm, color, *sorted((s * 2.6, s * 3.8)), AFT - 1.2, AFT + .8, -1.3, 1.1, GREEN, .2)
    nozzle(bm, color, rect(1.9, .65), .65, 0, 0, AFT - 1.6, AFT - 3.0, RED, GREEN)


def ram(bm, color):
    front = ring(BOW, 2.8, 1.9, -1.6)
    seg, caps = loft(bm, color, [front, [(x * .8, BOW + 2.2, z * .8) for x, _, z in front],
                                 [(x * .35, BOW + 4.6, z * .4 - .3) for x, _, z in front]], RED,
                     lambda s, i: GREEN if s == 1 and min(i, 9 - i) != 0 else None, cap1=GREEN)
    plates(bm, color, seg, [(0, 1, "G"), (0, 3, "G")], .3, .25)
    spike(bm, color, (0, BOW + 4.3, -.3), (0, 1, 0), 3.6, .8, (0, 0, .8))
    for s in (1, -1):
        spike(bm, color, (s * 1.0, BOW + 4.0, -.3), (s * .4, 1, 0), 3.0, .6, (0, .6, 0))
        spike(bm, color, (s * 2.0, BOW + 2.4, -.5), (s * 1, .7, -.2), 2.8, .65, (0, .8, 0))
        spike(bm, color, (s * 2.6, BOW + .6, -.6), (s * 1, .3, -.2), 2.4, .6, (0, .8, 0))
        port(bm, color, (s * 1.9, BOW + 3.6, .8), (0, 1, 0), .9, 3.0, col=GREEN, lip=RED)


def house(bm, color):
    r = lambda z, w, y0, y1: [(x, y, z) for x, y in ((w - .8, y1), (w, y1 - .8), (w, y0), (-w, y0), (-w, y1 - .8), (-w + .8, y1))]
    seg, _ = loft(bm, color, [r(1.4, 3.4, -9.6, -2.4), r(3.4, 3.2, -9.4, -2.8)], RED, cap1=GREEN)
    window(bm, color, [seg[0, i] for i in (0, 4, 5)], .45, .2)
    seg, _ = loft(bm, color, [r(3.3, 2.4, -9.2, -4.6), r(4.8, 2.2, -9.0, -5.0)], GREEN, cap1=RED)
    window(bm, color, [seg[0, i] for i in (0, 1, 3, 4, 5)], .3, .15)
    seat(bm, color, 0, -7.0, 5.5, "medium", .8, RED)
    for s in (1, -1):
        rod(bm, color, (s * 2.6, -8.8, 3.2), (s * 2.6, -8.8, 6.4), .22, .1, GREEN)


def flap(bm, color, side):
    """A boarding flap: a tall armoured door swung out on two struts, a clamp hook at each end, a gun sponson."""
    main, other = (RED, GREEN) if side == "R" else (GREEN, RED)
    for y in (-4.2, .2):
        rod(bm, color, (4.2, y, -.6), (7.4, y, -.4), .45, .45, GREEN)
    sect = lambda x, z, y0, y1: [(x - .25, y0, z), (x + .25, y0, z), (x + .25, y1, z), (x - .25, y1, z)]
    seg, _ = loft(bm, color, [sect(7.0, -2.2, -5.0, 1.0), sect(7.6, .6, -6.2, 2.4), sect(9.0, 3.6, -5.2, 1.0)], main,
                  cap1=other)
    plate(bm, color, seg[1, 1], other, .5, .25)
    plate(bm, color, seg[0, 1], other, .6, .2)
    for y in (-5.6, 1.8):
        spike(bm, color, (7.6, y, .6), (.6, .5 if y > 0 else -.5, -.3), 2.4, .55)
    box(bm, color, 3.8, 6.2, -.4, 3.2, -1.4, .2, other, .4)
    seat(bm, color, 5.4, 1.4, .8, "small", .8)


if __name__ == "__main__":
    build("corsair_corsair", "Corsair", "draugr_berserker", "Corsair Fleet medium raider: a spiked high-sided hull with boarding flaps.",
          {"hull": hull, "engine": engine, "ram": ram, "house": house, "flap": flap},
          {"engine": (0, AFT, 0), "ram": (0, BOW, 0), "house": HOUSE, "flap": FLAP},
          {"ram": [("ram_fixed_1", "medium", -1.9, BOW + 3.6, .8, 0, 0), ("ram_fixed_2", "medium", 1.9, BOW + 3.6, .8, 0, 0)],
           "house": [("house_full", "medium", 0, -7.0, 5.5, 0, 360)],
           "flap": [("flap_partial_{s}", "small", 5.4, 1.4, .8, -45, 180)]},
          {"hull": "hull", "engine": "engine", "ram": "ram", "house": "house", "flap": "sponson_L"}, 1.5)

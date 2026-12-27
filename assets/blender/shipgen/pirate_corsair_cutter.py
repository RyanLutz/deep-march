"""Corsair Fleet Cutter (pirate light interceptor, about 11 m). Builds content/ships/corsair_cutter/.
    Blender -b --python pirate_corsair_cutter.py
Look: two captured noses welded side by side (a forked bow), broad delta wings, square drives side by side, a top
turret. Helpers from pirate_corsair_skiff.py."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pirate_corsair_skiff import *

AFT = -3.0
ST = [(AFT, 1.5, .7, -.7), (-.5, 1.7, .8, -.75), (1.2, 1.6, .6, -.6), (1.9, 1.3, .45, -.5)]
WING = (1.45, -1.2, 0.0)


def hull(bm, color):
    seg, _ = hull_loft(bm, color, ST, ["GRGRG", "RRGRG", "RGRRG"], cap1="R")
    plates(bm, color, seg, [(1, 1, "R")], .2, .12)
    canopy = pull(bm, color, [seg[1, 0], seg[1, 9]], RED, lambda c: Vector((c.x * .8, c.y - .4, c.z + .7)))
    window(bm, color, canopy, .16, .06)
    for s in (1, -1):      # the twin noses
        sq = lambda y, x, w, h, z: [(s * (x + a * w), y, z + b * h) for a, b in ((1, 0), (0, 1), (-1, 0), (0, -1))]
        loft(bm, color, [sq(-.2, 1.25, .75, .6, -.05), sq(2.8, 1.35, .65, .5, -.1), sq(4.6, 1.4, .42, .32, -.15),
                         sq(7.0, 1.45, .06, .05, -.2)], GREEN, lambda r, i: RED if r == 0 else None)
        port(bm, color, (s * .42, 2.9, -.05), (0, 1, 0), .42, 1.8, col=GREEN, lip=RED)
    seat(bm, color, 0, -1.9, 1.0, "small", .5)


def engine(bm, color):
    front = ring(AFT, 1.5, .7, -.7)
    loft(bm, color, [front, [(x * 1.1, AFT - .9, z * .8) for x, _, z in front]], RED)
    for s in (1, -1):
        nozzle(bm, color, rect(.72, .6), .6, s * .9, 0, AFT - .5, AFT - 2.4, GREEN, RED)


def wings(bm, color, side):
    main, other = (RED, GREEN) if side == "R" else (GREEN, RED)
    rings = [[(x, f, z), (x, a, z + t), (x, a, z - t)] for x, f, a, z, t in
             ((1.45, 2.0, -2.6, 0, .28), (3.6, -.4, -3.0, -.1, .2), (5.4, -2.2, -3.4, -.15, .12))]
    seg, _ = loft(bm, color, rings, main, lambda s, i: other if s == 1 else None)
    rod(bm, color, (5.3, -3.6, -.15), (5.3, -1.0, -.15), .28, .14, other)
    loft(bm, color, [[(x + 3.4, y, z) for y, z in ((-1.4, 0), (-2.8, 0), (-3.4, 1.5), (-2.8, 1.5))] for x in (-.1, .1)], other)


if __name__ == "__main__":
    build("corsair_cutter", "Cutter", "draugr_skirmisher", "Corsair Fleet light interceptor: a forked twin bow and delta wings.",
          {"hull": hull, "engine": engine, "wing": wings}, {"engine": (0, AFT, 0), "wing": WING},
          {"hull": [("hull_fixed_1", "small", -.42, 2.9, -.05, 0, 0), ("hull_fixed_2", "small", .42, 2.9, -.05, 0, 0),
                    ("hull_partial", "small", 0, -1.9, 1.0, 0, 270)]},
          {"hull": "hull", "engine": "engine", "wing": "blade_L"}, .6)

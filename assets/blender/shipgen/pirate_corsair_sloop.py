"""Corsair Fleet Sloop (pirate scout raider, about 17 m). Builds content/ships/corsair_sloop/.
    Blender -b --python pirate_corsair_sloop.py
Look: a slim boat hull with a long bowsprit, one big triangular solar sail each side, a low stern house, a stern
gallery row of long rectangle drives. Helpers from pirate_corsair_skiff.py."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pirate_corsair_skiff import *

AFT, BOW = -6.5, 5.0
ST = [(AFT, 1.7, .9, -.9), (-3.5, 1.9, .7, -1.1), (.5, 1.85, .7, -1.1), (3.0, 1.4, .75, -.9), (BOW, .8, .85, -.5)]
SAIL = (1.6, -1.5, .5)
STERN = (0, -4.6, .65)


def hull(bm, color):
    seg, caps = hull_loft(bm, color, ST, ["RRRGG", "GRGRG", "RRGRG", "GRRGG"])
    deck = [seg[r, i] for r in (1, 2) for i in (0, 9)]
    window(bm, color, deck, .22, .16, GREEN)                          # sunk deck hatches
    plates(bm, color, seg, [(1, 2, "R"), (2, 2, "G")], .22, .1)
    for s in (1, -1):      # gunwale rails and bow guns
        rod(bm, color, (s * 1.8, -4.4, .75), (s * 1.75, .5, .75), .18, .18, GREEN)
        port(bm, color, (s * .95, 5.0, -.1), (0, 1, 0), .4, 2.2, col=GREEN, lip=RED)
    seat(bm, color, 0, .5, 1.3, "small", .7)


def engine(bm, color):
    front = ring(AFT, 1.7, .9, -.9)
    loft(bm, color, [front, [(x * 1.25, AFT - 1.0, z * .7) for x, _, z in front]], GREEN)
    for x in (-1.3, 0, 1.3):      # stern gallery row
        nozzle(bm, color, rect(.5, .65), .5, x, 0, AFT - .7, AFT - 2.2, RED, GREEN)


def prow(bm, color):
    front = ring(BOW, .8, .85, -.5)
    loft(bm, color, [front, [(x * .5, BOW + 1.8, z * .6 + .35) for x, _, z in front]], RED,
         lambda s, i: GREEN if min(i, 9 - i) in (1, 3) else None)
    rod(bm, color, (0, BOW + 1.3, .5), (0, BOW + 6.2, 1.1), .28, .1, GREEN)      # bowsprit
    for s in (1, -1):
        spike(bm, color, (s * .4, BOW + .9, 0), (s * .5, 1, -.2), 2.2, .35, col=GREEN)


def stern(bm, color):
    r = lambda z, w, y0, y1: [(-w, y0, z), (w, y0, z), (w, y1, z), (-w, y1, z)]
    seg, _ = loft(bm, color, [r(.4, 1.5, -6.6, -3.0), r(1.8, 1.4, -6.5, -3.4)], RED, cap1=GREEN)
    window(bm, color, [seg[0, i] for i in (1, 2, 3)], .25, .1)
    for s in (1, -1):
        rod(bm, color, (s * 1.0, -6.0, 1.7), (s * 1.0, -6.2, 3.0), .12, .08, GREEN)
        box(bm, color, s * 1.0 - .2, s * 1.0 + .2, -6.4, -6.0, 2.9, 3.3, YELLOW, .06)


def sails(bm, color, side):
    sail(bm, color, [(1.4, .8, .6), (8.6, -4.8, 2.0), (1.4, -4.4, .6)], RED, GREEN, () if side == "R" else (1,))
    box(bm, color, 1.3, 2.1, -4.6, 1.0, .1, .8, GREEN, .15)


if __name__ == "__main__":
    build("corsair_sloop", "Sloop", "draugr_longship", "Corsair Fleet scout raider: a slim hull under two solar sails.",
          {"hull": hull, "engine": engine, "prow": prow, "stern": stern, "sail": sails},
          {"engine": (0, AFT, 0), "prow": (0, BOW, 0), "stern": STERN, "sail": SAIL},
          {"hull": [("hull_fixed_1", "small", -.95, 5.0, -.1, 0, 0), ("hull_fixed_2", "small", .95, 5.0, -.1, 0, 0),
                    ("hull_partial", "small", 0, .5, 1.3, 0, 300)]},
          {"hull": "hull", "engine": "engine", "prow": "prow", "stern": "stern", "sail": "oars_L"}, .9)

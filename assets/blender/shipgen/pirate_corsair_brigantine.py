"""Corsair Fleet Brigantine (pirate heavy boarding raider, about 40 m). Builds content/ships/corsair_brigantine/.
    Blender -b --python pirate_corsair_brigantine.py
Look: a fat barrel of overlapping salvaged armour bands, a blunt bow with two huge boarding claws, a command tower
aft, a 2 x 2 block of square drives with an octagon pod on each side. Helpers from pirate_corsair_skiff.py."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pirate_corsair_skiff import *

AFT, BOW = -14.0, 10.0
BRIDGE = (0, -9.0, 4.0)


def stations():
    """Armour bands: each one swells aft and drops with a step over the next."""
    out = [(AFT, 6.0, 3.4, -3.6)]
    for a, b, w in ((-13.0, -7.4, 8.2), (-7.0, -1.4, 9.6), (-1.0, 4.6, 9.6), (5.0, 9.4, 8.4)):
        out += [(a, w, w * .5, -w * .5), (b, w * .84, w * .42, -w * .42)]
    return out + [(BOW, 6.4, 3.2, -3.2)]


def hull(bm, color):
    st = stations()
    chunks = ["GGGGG", "RRGRG", "GGGGG", "RGRRG", "GGGGG", "GRRGG", "GGGGG", "RRGRG", "GGGGG"]
    seg, _ = hull_loft(bm, color, st, chunks)
    plates(bm, color, seg, [(3, 1, "R"), (5, 1, "R"), (5, 2, "G"), (7, 1, "G")], .5, .35)
    window(bm, color, [seg[r, i] for r in (3, 5) for i in (3, 6)], 1.0, .25)
    for s in (1, -1):
        for y, x in ((-4.5, 8.6), (1.8, 8.6)):
            spike(bm, color, (s * x, y, -1.0), (s, .35, -.15), 3.2, 1.0, (0, 1.2, 0))
    seat(bm, color, 0, 2.0, 5.6, "medium", 1.6)
    for s in (1, -1):
        seat(bm, color, s * 4.8, 7.0, 4.4, "small", 1.4)


def bow(bm, color):
    """The boarding jaws: a toothed bow block and two jointed claws that reach ahead."""
    front = ring(BOW, 6.4, 3.2, -3.2)
    seg, _ = loft(bm, color, [front, [(x * .9, BOW + 2.6, z * .9) for x, _, z in front],
                              [(x * .62, BOW + 4.6, z * .6) for x, _, z in front]], RED,
                  lambda s, i: GREEN if s == 0 and min(i, 9 - i) in (0, 2) else None, cap1=GREEN)
    plates(bm, color, seg, [(1, 0, "G"), (1, 2, "G")], .4, .3)
    for s in (1, -1):
        for x in (1.0, 2.8):
            spike(bm, color, (s * x, BOW + 4.4, -1.2), (0, 1, -.1), 2.6, .7, (0, 0, .7))
        port(bm, color, (s * 1.9, BOW + 5.4, .9), (0, 1, 0), 1.0, 2.0, col=GREEN, lip=RED)
        joints = [(5.2, BOW + 1.0, 0), (8.8, BOW + 4.6, 0), (8.2, BOW + 9.0, -.2), (4.6, BOW + 12.0, -.5)]
        for n, ((a, b), r0, r1) in enumerate(zip(zip(joints, joints[1:]), (1.3, 1.15, .95), (1.1, .95, .1))):
            rod(bm, color, (s * a[0], a[1], a[2]), (s * b[0], b[1], b[2]), r0, r1, (RED, GREEN, GREEN)[n])
        for x, y, r in ((8.8, BOW + 4.6, 1.5), (8.2, BOW + 9.0, 1.25)):      # knuckles
            box(bm, color, *sorted((s * (x - r * .8), s * (x + r * .8))), y - r * .8, y + r * .8, -r * .8, r * .8, RED, r * .25)
        spike(bm, color, (s * 7.6, BOW + 9.2, -.3), (-s * 1, .25, 0), 3.0, .7)


def bridge(bm, color):
    r = lambda z, w, y0, y1: [(x, y, z) for x, y in ((w - 1.4, y1), (w, y1 - 1.4), (w, y0 + 1), (w - 1, y0), (-w + 1, y0),
                                                      (-w, y0 + 1), (-w, y1 - 1.4), (-w + 1.4, y1))]
    seg, _ = loft(bm, color, [r(3.0, 5.4, -13.0, -4.6), r(6.2, 5.0, -12.6, -5.2)], RED, cap1=GREEN)
    window(bm, color, [seg[0, i] for i in (0, 1, 5, 6, 7)], .5, .25)
    seg, _ = loft(bm, color, [r(6.0, 3.6, -12.2, -6.4), r(8.6, 3.2, -11.8, -7.0)], GREEN, cap1=RED)
    window(bm, color, [seg[0, i] for i in (0, 1, 5, 6, 7)], .45, .2)
    seat(bm, color, 0, -9.2, 10.0, "large", 1.6, RED)
    for s in (1, -1):
        rod(bm, color, (s * 2.6, -11.6, 8.4), (s * 2.6, -11.8, 13.0), .3, .12, GREEN)
        box(bm, color, s * 2.6 - .35, s * 2.6 + .35, -12.15, -11.45, 12.7, 13.4, YELLOW, .1)
    seat(bm, color, 0, -4.0, 7.2, "large", 2.4, GREEN)


def engine(bm, color):
    front = ring(AFT, 6.0, 3.4, -3.6)
    loft(bm, color, [front, [(x * 1.02, AFT - 2.0, z) for x, _, z in front], [(x * .8, AFT - 3.6, z * .85) for x, _, z in front]],
         GREEN, lambda s, i: RED if i in (2, 7) else None)
    for x in (-2.4, 2.4):
        for z in (1.5, -2.1):
            nozzle(bm, color, rect(1.75, 1.45), 1.45, x, z, AFT - 2.8, AFT - 7.0, RED, GREEN)
    for s in (1, -1):
        nozzle(bm, color, octagon(2.1), 2.0, s * 7.8, -.3, AFT + 3.0, AFT - 5.0, RED, GREEN)
        box(bm, color, *sorted((s * 5.2, s * 6.8)), AFT - 1.6, AFT + 1.4, -1.6, 1.2, GREEN, .3)


if __name__ == "__main__":
    build("corsair_brigantine", "Brigantine", "draugr_jarl", "Corsair Fleet heavy boarding raider: banded armour and two boarding claws.",
          {"hull": hull, "prow": bow, "bridge": bridge, "engine": engine},
          {"prow": (0, BOW, 0), "bridge": BRIDGE, "engine": (0, AFT, 0)},
          {"hull": [("hull_full", "medium", 0, 2.0, 5.6, 0, 240), ("hull_partial_1", "small", -4.8, 7.0, 4.4, 30, 150),
                    ("hull_partial_2", "small", 4.8, 7.0, 4.4, -30, 150)],
           "prow": [("prow_fixed_1", "medium", -1.9, BOW + 5.4, .9, 0, 0), ("prow_fixed_2", "medium", 1.9, BOW + 5.4, .9, 0, 0)],
           "bridge": [("bridge_full", "large", 0, -9.2, 10.0, 0, 360), ("bridge_full_b", "large", 0, -4.0, 7.2, 0, 270)]},
          {"hull": "hull", "prow": "prow", "bridge": "bridge", "engine": "engine"}, 1.8)

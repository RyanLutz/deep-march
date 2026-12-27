"""Corsair Fleet Galleon (pirate large frigate, about 62 m). Builds content/ships/corsair_galleon/.
    Blender -b --python pirate_corsair_galleon.py
Look: a long high-sided ghost galleon: pointed spiked bow, open side docks (empty pads) in the waist, one long yard
with two triangular solar sails each side, a tall stepped sterncastle, a stern gallery row of drives.
Helpers from pirate_corsair_skiff.py."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pirate_corsair_skiff import *

AFT, BOW = -22.0, 16.0
ST = [(AFT, 6.6, 3.6, -4.2), (-13.0, 7.4, 3.0, -5.0), (-6.0, 7.4, 3.0, -5.0), (1.0, 7.4, 3.0, -5.0), (8.0, 7.4, 3.0, -5.0),
      (BOW, 5.6, 3.6, -3.8)]
CASTLE = (0, -16.0, 3.2)
YARD = (6.4, -9.0, 3.0)
BAY = (7.0, 4.0, -2.4)


def hull(bm, color):
    seg, _ = hull_loft(bm, color, ST, ["GRGRG", "RGGRG", "RRGRG", "RGRRG", "GRRGG"])
    # open dock mouths in the waist: lit, sunk into both flanks
    for i in (2, 7):
        back = pull(bm, color, [seg[r, i] for r in (2, 3)], GREEN, lambda c: Vector((c.x * .72, c.y, c.z)))
        window(bm, color, back, .7, .3)
    window(bm, color, [seg[r, i] for r in (1, 2, 3) for i in (0, 9)], .8, .5, GREEN)      # sunk deck hatches
    plates(bm, color, seg, [(0, 2, "R"), (1, 1, "R"), (4, 1, "G"), (4, 2, "G"), (1, 2, "R")], .6, .4)
    window(bm, color, [seg[r, i] for r in (0, 1, 4) for i in (3, 6)], 1.1, .25)
    for s in (1, -1):
        rod(bm, color, (s * 6.9, -13.0, 3.2), (s * 6.9, 8.0, 3.2), .5, .5, GREEN)        # gunwale
        for y in (-10.0, -8.0):
            spike(bm, color, (s * 7.2, y, -2.0), (s, .2, -.3), 3.0, .9, (0, 1.0, 0))
    seat(bm, color, 0, 12.0, 5.2, "large", 1.8)
    seat(bm, color, 0, 3.0, 5.0, "large", 2.2)


def ram(bm, color):
    front = ring(BOW, 5.6, 3.6, -3.8)
    seg, _ = loft(bm, color, [front, [(x * .75, BOW + 4.0, z * .8 + .2) for x, _, z in front],
                              [(x * .28, BOW + 8.4, z * .4 + .4) for x, _, z in front]], RED,
                  lambda s, i: GREEN if min(i, 9 - i) == (2 if s == 0 else 0) else None, cap1=GREEN)
    plates(bm, color, seg, [(0, 1, "G"), (1, 2, "G"), (0, 3, "G")], .5, .35)
    spike(bm, color, (0, BOW + 8.0, .2), (0, 1, 0), 6.0, 1.2, (0, 0, 1.4))
    for s in (1, -1):
        for x, y, z, dx, ln, r in ((1.4, 7.4, -.4, .35, 4.4, .9), (2.8, 5.6, -1.2, .7, 4.6, 1.1), (4.0, 3.4, -1.6, 1.0, 4.0, 1.1),
                                   (4.8, 1.2, -1.8, 1.4, 3.4, 1.0)):
            spike(bm, color, (s * x, BOW + y, z), (s * dx, 1, -.15), ln, r, (0, 1.0, 0))
    port(bm, color, (0, BOW + 8.6, 2.3), (0, 1, 0), 1.5, 5.0, col=GREEN, lip=RED)


def castle(bm, color):
    r = lambda z, w, y0, y1: [(x, y, z) for x, y in ((w - 1.6, y1), (w, y1 - 1.6), (w, y0), (-w, y0), (-w, y1 - 1.6), (-w + 1.6, y1))]
    seg, _ = loft(bm, color, [r(2.6, 6.8, -21.6, -10.0), r(6.2, 6.4, -21.4, -10.6)], RED, cap1=GREEN)
    window(bm, color, [seg[0, i] for i in (0, 1, 3, 4, 5)], .9, .3)
    seg, _ = loft(bm, color, [r(6.0, 5.0, -21.6, -14.0), r(9.0, 4.6, -21.8, -14.6)], GREEN, cap1=RED)
    window(bm, color, [seg[0, i] for i in (0, 1, 2, 3, 4, 5)], .7, .25)
    seg, _ = loft(bm, color, [r(8.8, 3.4, -21.0, -16.4), r(11.0, 3.0, -20.8, -16.8)], RED, cap1=GREEN)
    window(bm, color, [seg[0, i] for i in (0, 4, 5)], .5, .2)
    seat(bm, color, 0, -18.8, 12.2, "large", 1.6, GREEN)
    seat(bm, color, 0, -12.4, 7.6, "large", 1.6, GREEN)
    for s in (1, -1):
        for y, z in ((-21.2, 9.0), (-14.4, 9.0)):      # stern lanterns
            rod(bm, color, (s * 4.3, y, z - .4), (s * 4.3, y, z + 2.0), .22, .18, GREEN)
            box(bm, color, s * 4.3 - .45, s * 4.3 + .45, y - .45, y + .45, z + 1.8, z + 2.7, YELLOW, .15)
    rod(bm, color, (0, -20.4, 10.8), (0, -21.2, 17.0), .4, .15, GREEN)


def engine(bm, color):
    front = ring(AFT, 6.6, 3.6, -4.2)
    loft(bm, color, [front, [(x * 1.1, AFT - 2.4, z * .8) for x, _, z in front]], GREEN,
         lambda s, i: RED if i in (1, 8, 3, 6) else None)
    for x in (-5.0, -1.7, 1.7, 5.0):      # stern gallery: a row of tall rectangle drives
        nozzle(bm, color, rect(1.35, 2.3), 1.35, x, -.3, AFT - 1.8, AFT - 6.0, RED, GREEN)
    for s in (1, -1):
        nozzle(bm, color, octagon(2.0), 1.9, s * 8.8, -1.0, AFT + 5.0, AFT - 3.0, RED, GREEN)
        box(bm, color, *sorted((s * 6.0, s * 7.6)), AFT - .5, AFT + 3.0, -2.2, .2, GREEN, .3)


def yard(bm, color, side):
    """Half of the long yard: two triangular sails, one fore and one aft of it."""
    tip = Vector((20.0, -12.0, 7.0))
    root = Vector((5.6, -9.0, 4.0))
    rod(bm, color, root, tip, 1.0, .65, RED, 8)
    box(bm, color, 5.4, 7.4, -10.4, -7.6, 2.0, 4.6, GREEN, .35)
    on = lambda u: root.lerp(tip, u)
    sail(bm, color, [on(.07), (14.0, -.5, 5.2), on(.9)], RED, GREEN, () if side == "R" else (1,), .22, .6)
    sail(bm, color, [on(.1), (12.0, -19.0, 4.8), on(.87)], RED, GREEN, (0,) if side == "R" else (), .22, .6)
    spike(bm, color, tip - (tip - root).normalized() * .4, tip - root, 2.6, .5)


def bay(bm, color, side):
    """An open dock: an empty pad with lit brackets, end blocks, a gun on the fore block and one that looks out."""
    xs = [5.0, 7.8, 8.6, 13.4, 14.2, 15.4]
    ys = [-4.0, -2.4, -1.6, 6.8, 7.6, 9.0]
    top = [[bm.verts.new((x, y, -2.4)) for y in ys] for x in xs]
    faces = []
    for i in range(5):
        for j in range(5):
            f = bm.faces.new((top[i][j], top[i + 1][j], top[i + 1][j + 1], top[i][j + 1]))
            frame = 1 <= i <= 3 and 1 <= j <= 3 and not (i == 2 and j == 2)      # the lit berth outline
            paint(color, [f], YELLOW if frame and (i != 2 or j != 2) else (RED if i == 2 and j == 2 else GREEN))
            faces.append(f)
    edge = ([top[i][0] for i in range(6)] + [top[5][j] for j in range(1, 6)] + [top[i][5] for i in range(4, -1, -1)]
            + [top[0][j] for j in range(4, 0, -1)])
    low = [bm.verts.new((v.co.x, v.co.y, -3.6)) for v in edge]
    for k in range(len(edge)):
        n = (k + 1) % len(edge)
        faces.append(bm.faces.new((edge[k], low[k], low[n], edge[n])))
        paint(color, [faces[-1]], RED)
    faces.append(bm.faces.new(low[::-1]))
    paint(color, [faces[-1]], RED)
    bmesh.ops.recalc_face_normals(bm, faces=faces)
    main, other = (RED, GREEN) if side == "R" else (GREEN, RED)
    box(bm, color, 5.6, 12.0, 9.0, 12.0, -3.8, -.8, main, .5)
    box(bm, color, 5.6, 11.0, -6.0, -4.0, -3.8, -1.4, other, .4)
    port(bm, color, (8.4, 12.8, -2.2), (0, 1, 0), 1.0, 2.0, col=other, lip=main)
    port(bm, color, (13.4, 10.5, -2.2), (1, 0, 0), 1.0, 3.0, col=other, lip=main)
    seat(bm, color, 9.4, 10.4, -.2, "small", .8)


if __name__ == "__main__":
    build("corsair_galleon", "Galleon", "draugr_drakkar", "Corsair Fleet large frigate: a ghost galleon with solar sails and open docks.",
          {"hull": hull, "ram": ram, "castle": castle, "engine": engine, "sail": yard, "bay": bay},
          {"ram": (0, BOW, 0), "castle": CASTLE, "engine": (0, AFT, 0), "sail": YARD, "bay": BAY},
          {"hull": [("hull_full", "large", 0, 12.0, 5.2, 0, 270), ("hull_full_b", "large", 0, 3.0, 5.0, 0, 270)],
           "ram": [("ram_fixed", "large", 0, BOW + 8.6, 2.3, 0, 0)],
           "castle": [("castle_full", "large", 0, -18.8, 12.2, 0, 300), ("castle_full_b", "large", 0, -12.4, 7.6, 0, 300)],
           "bay": [("bay_partial_{s}", "small", 9.4, 10.4, -.2, -45, 150), ("bay_fixed_{s}", "medium", 13.4, 10.5, -2.2, -90, 0)]},
          {"hull": "hull", "ram": "head", "castle": "citadel", "engine": "engine",
           "sail": {"tier": 1, "hp": 50, "mass": 100, "power_draw": 1, "price": 3000, "power_regen": 6},
           "bay": "fin_L"}, 2.4)

"""Steppe Horde "Horde" (pirate medium raider, corvette). Builds content/ships/steppe_horde/kit.blend from nothing
and writes ship.tres. Safe to run again.
    Blender -b --python pirate_steppe_horde.py
Slots: hull, cupola (gun tower), engine, wing_l/r (lamellar delta wings), horn_l/r (recurved horns swept back from the wing roots).
One shape and tier (A01). Helpers, frame and colours: pirate_steppe_vanguard.py.
Extra closed shells set into a body (audit exceptions): lamellar plates, horns, struts, nozzle drums,
barbettes, gun ports, fins, masts.
"""
import os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pirate_steppe_vanguard import (RED, GREEN, YELLOW, barbette, build, gunport, hull_ring, loft, octo,
                                    recess, scale, slot, surf_of, tube)
from pirate_steppe_nozzles import pair

# (y, half beam, deck height)
HS = [(-8.0, 4.0, 1.9), (-4.0, 4.5, 2.1), (0.0, 4.2, 2.1), (4.0, 3.4, 1.8), (7.5, 2.4, 1.3), (10.0, 1.3, .7)]
at, surf = surf_of(HS)


def hull(bm, color):
    seg, _ = loft(bm, color, [hull_ring(y, w, T, min(2.0, w * .55), min(1.1, w * .5)) for y, w, T in HS], RED)
    for k in (3, 7):
        recess(bm, color, [seg[r, k] for r in range(5)], .3, .3, RED, GREEN)
    recess(bm, color, [seg[r, 11] for r in (3, 4)], .2, .4, RED)
    # lamellae: one column of three large plates a side; rows line up with the wing plates
    for y in (6.6, 2.0, -2.6):
        y1 = y - 4.9
        for s in (1, -1):
            wf, wa = at(y)[0], at(y1)[0]
            scale(bm, color, s * 1.2, s * .95 * wf, y, y1, surf, GREEN, .45, s * 1.2, s * .95 * wa, sink=.45)
    barbette(bm, color, 0, 4.6, 2.35, "small", 1.0)


# ── lamellar delta wing (right side; origin on the hull flank) ───────────────
WING_SEAT = (3.6, -2.0, 0.0)
# (x, leading edge y, trailing edge y, top z, bottom z)
WS = [(3.0, 6.4, -8.0, 1.0, -.8), (5.2, 4.0, -7.4, .9, -.75), (9.0, -.6, -7.8, .7, -.55), (12.0, -4.4, -8.8, .45, -.35),
      (13.4, -7.6, -9.4, .2, -.1)]


def wing_at(x):
    for a, b in zip(WS, WS[1:]):
        if x <= b[0]:
            k = (x - a[0]) / (b[0] - a[0])
            return [p + (q - p) * k for p, q in zip(a[1:], b[1:])]
    return list(WS[-1][1:])


def wing(bm, color):
    ox, oy, oz = WING_SEAT
    rings = []
    for x, le, te, top, bot in WS:
        d = min(1.4, (le - te) * .3)
        rings.append([(x - ox, y - oy, z - oz) for y, z in
                      ((le, 0), (le - d, top), (te + .6, top), (te, top * .3), (te + .6, bot), (le - d, bot))])
    seg, _ = loft(bm, color, rings, RED, lambda s, i: GREEN if i == 0 else None)
    recess(bm, color, [seg[s, 1] for s in (0, 1, 2)], .3, .12, RED)      # plate seams on the wing top
    def top_of(x, y):
        return wing_at(x + ox)[2] - oz
    # two armour strips, aligned with the hull rows; the wide band under the guns stays bare grey
    for x0, x1, y0, y1, sweep in ((3.9, 6.0, 2.0, -3.0, 1.0), (3.9, 6.0, -2.6, -7.4, .4), (9.2, 11.6, -2.6, -7.6, 1.8)):
        scale(bm, color, x0 - ox, x1 - ox, y0 - oy, y1 - oy, top_of, GREEN, .4, sink=.35, sweep=sweep)
    # fixed gun port in the leading edge
    gunport(bm, color, 7.4 - ox, -1.8 - oy, 3.0 - oy, 0 - oz, "medium")
    barbette(bm, color, 7.3 - ox, -5.0 - oy, 1.45 - oz, "small", 1.0)
    # exposed bracing under the trailing edge
    for x in (5.0, 8.0):
        tube(bm, color, [(3.2 - ox, -8.3 - oy, -.3), (x - ox, wing_at(x)[1] + .5 - oy, -.35)], .26, 4, GREEN)


# ── recurved bow horn (right side; origin on the hull cheek at the wing root) ─
HORN_SEAT = (2.3, 6.0, -.4)


def horn(bm, color):
    def rel(p):
        return tuple(a - b for a, b in zip(p, HORN_SEAT))
    # out from the wing root and swept back, clear ahead of the wing guns
    big = [(1.6, 5.8, -.4), (4.4, 9.6, -.45), (7.8, 11.0, -.45), (11.4, 9.6, -.4), (14.2, 6.0, -.25), (15.8, .4, .1)]
    tube(bm, color, [rel(p) for p in big], [1.2, 1.25, 1.1, .9, .6, .05], 6, RED,
         lambda s, i: GREEN if s in (1, 3) else None)


# ── cupola: the gun tower (origin on the hull deck) ──────────────────────────
CUPOLA_SEAT = (0.0, -2.8, 2.1)


def cupola(bm, color):
    seg, _ = loft(bm, color, [octo(-.9, 2.9, -4.2, 3.4, 1.3), octo(.7, 2.7, -4.0, 2.9, 1.2), octo(1.2, 2.0, -3.3, 2.0, .8),
                              octo(2.2, 1.9, -3.0, 1.8, .75), octo(2.7, 2.3, -3.0, 2.2, .9),
                              octo(3.1, 2.0, -2.7, 1.8, .8)], RED)
    recess(bm, color, [seg[2, k] for k in (0, 1, 2, 3, 4)], .16, .22, YELLOW, RED)
    recess(bm, color, [seg[0, k] for k in (0, 4, 5, 6, 7)], .25, .15, RED, GREEN)
    barbette(bm, color, 0, -.4, 3.45, "medium", .8)
    for s in (1, -1):
        scale(bm, color, s * 2.2, s * 3.6, 1.4, -3.4, lambda x, yy: 1.1 - (abs(x) - 2.2) * .5, GREEN, .3, sink=.8,
              sweep=.8)


# ── engine (origin on the hull stern, runs aft) ──────────────────────────────
def engine(bm, color):
    front = hull_ring(.2, 4.0, 1.9, 2.0, 1.1)
    loft(bm, color, [front, [(x, -2.6, z) for x, _, z in front], [(x * .82, -4.6, z * .82) for x, _, z in front]], RED)
    # staggered V of mirrored trapezoid pairs: the centre drive reaches far aft
    pair(bm, color, 0.0, 0.0, -4.0, -9.8, 2.5, 1.45, .88)
    for s in (1, -1):
        pair(bm, color, s * 4.6, -.1, -.6, -6.6, 1.85, 1.05, .68)
        for y in (-1.2, -3.8):
            tube(bm, color, [(s * 2.6, y, .5), (s * 4.0, y - .3, .4)], .45, 4)
        scale(bm, color, s * 3.0, s * 5.8, .4, -5.0, lambda x, yy: 1.5 - abs(abs(x) - 4.4) * .35, GREEN, .4, sink=.6)
        # banner horns: raked fins, far aft of the tower gun
        rings = []
        for x, k in ((-.22, 0), (0, 1), (.22, 0)):
            pts = [(-2.2, 1.3), (-5.2, 1.5), (-8.8, 4.6), (-6.6, 4.4)]
            c = (-5.0, 2.4)
            rings.append([(s * 4.4 + x, y if k else c[0] + (y - c[0]) * .93, z if k else c[1] + (z - c[1]) * .85)
                          for y, z in pts])
        loft(bm, color, rings, GREEN)


HORDE = {
    "display": "Horde", "class_type": "corvette", "role": "striker", "core": "core_civic_medium", "scale": 1.6, "size": 0.86,
    "description": "Steppe Horde medium raider built from the kit (hull, gun tower, engine, lamellar wings, swept horns). Numbers from assets/blender/shipgen/pirate_steppe_horde.py.",
    "order": ("hull", "cupola", "engine", "wing", "horn"), "pairs": ("wing", "horn"),
    "make": {"hull": hull, "cupola": cupola, "engine": engine, "wing": wing, "horn": horn},
    "seat": {"cupola": CUPOLA_SEAT, "engine": (0, -7.95, 0), "wing": WING_SEAT, "horn": HORN_SEAT},
    "mounts": {"hull": [("hull_partial", "turret", "small", 0, 4.6, 2.35, 0)],
               "cupola": [("cupola_full", "turret", "medium", 0, -.4, 3.45, 0)],
               "wing": [("wing_{s}_fixed", "socket", "medium", 7.4 - 3.6, 3.0 + 2.0, 0, 0),
                        ("wing_{s}_partial", "turret", "small", 7.3 - 3.6, -5.0 + 2.0, 1.45, -35)]},
    "arcs": {"hull_partial": 150, "cupola_full": 360, "wing_l_partial": 120, "wing_r_partial": 120},
    "parts": {
        "hull": (260, 1600, 6, 11000, {"cargo_volume": 50}, [slot("hull_shield", "shield"), slot("hull_cargo", "cargo")]),
        "cupola": (80, 450, 4, 5000, {"power_capacity": 40, "power_regen": 6},
                   [slot("cupola_sensor", "sensor", "small"), slot("cupola_utility", "utility", "small")]),
        "engine": (130, 800, 20, 10000, {"thruster_force": 110000, "max_torque": 20000}, [slot("engine_boost", "boost")]),
        "wing": (130, 600, 4, 6000, {}, [slot("wing_utility", "utility", "small")]),
        "horn": (60, 200, 0, 2000, {}, []),
    },
    "base_stats": {"cargo_volume": 50, "hp": 180, "mass": 1200, "max_speed": 290, "linear_drag": 0.23,
                   "angular_drag": 0.8, "steering_brake": 0.75, "alignment_drag_base": 0.3, "thruster_force": 270000,
                   "torque_thrust_ratio": 0.3, "gyration_radius": 3.0, "max_torque": 85000, "power_capacity": 360,
                   "power_regen": 65},
}

build("steppe_horde", HORDE)

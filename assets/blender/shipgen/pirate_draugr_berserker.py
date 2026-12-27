"""Draugr Raiders Berserker (pirate medium raider, corvette). Builds content/ships/draugr_berserker/kit.blend from
nothing and writes ship.tres. Safe to run again.
    Blender -b --python pirate_draugr_berserker.py
Slots: hull (axe haft and stern body), ram (the crescent axe blade), house (gun tower), engine,
sponson_l/r (shield pods). One shape and tier (A01). Helpers, frame and colours: pirate_draugr_longship.py.
Extra closed shells set into a body (audit exceptions): knot strands, round shields, boss, gun ports, nozzle drums.
"""
import os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pirate_draugr_longship import RED, GREEN, gunport, kit, knot, loft, shield, slot
from pirate_draugr_ports import port
from pirate_steppe_vanguard import hull_ring, octo, recess, surf_of

# (y, half beam, deck height): a broad stern body, a thin haft, a swelling at the blade
HS = [(-7.0, 3.0, 1.4), (-3.5, 3.5, 1.6), (-.5, 2.8, 1.5), (1.5, 1.8, 1.25), (6.0, 1.7, 1.2), (8.6, 2.3, 1.3)]
at, surf = surf_of(HS)
LIGHT = {0, 1, 9, 10}      # deck and upper slopes of hull_ring


def hull(bm, color):
    seg, _ = loft(bm, color, [hull_ring(y, w, T, min(1.3, w * .5), min(.55, w * .3)) for y, w, T in HS], RED,
                  lambda s, i: GREEN if i in LIGHT else None)
    recess(bm, color, [seg[r, 11] for r in (2, 3, 4)], .12, .25, RED)            # spine channel down the haft
    recess(bm, color, [seg[r, k] for r in (0, 1, 3) for k in (3, 7)], .22, .2, RED, RED)


# ── ram: the crescent axe blade (origin on the hull bow) ─────────────────────
RAM_SEAT = (0.0, 8.0, 0.0)
# (x, trailing edge y, leading edge y, half thickness): convex edge forward, the horns swept back
AXE = [(0, -1.0, 5.8, 1.25), (2.6, -.7, 5.6, 1.15), (3.8, 1.5, 5.3, 1.0), (6.2, 1.0, 4.3, .85), (8.6, -1.0, 2.6, .65),
       (10.6, -3.4, .4, .48), (12.2, -6.6, -3.2, .15)]


def blade_ring(x, te, le, ht):
    b = min(1.5, (le - te) * .42)
    return [(x, y, z) for y, z in ((te, ht * .35), (te + .4, ht), (le - b, ht), (le, 0), (le - b, -ht),
                                  (te + .4, -ht), (te, -ht * .35))]


def ram(bm, color):
    st = [(-x, te, le, ht) for x, te, le, ht in AXE[:0:-1]] + AXE
    # the broad bevel is the frost cutting edge: one light crescent from tip to tip
    loft(bm, color, [blade_ring(*s) for s in st], RED, lambda s, i: GREEN if i in (2, 3) else None)
    knot(bm, color, 0, 2.3, 1.2, 1.05, GREEN)       # knotwork on the blade root
    for s in (1, -1):
        gunport(bm, color, s * 5.2, 1.8, 4.7, 0, "medium")
        shield(bm, color, (s * 8.6, -.1, .62), (0, 0, 1), .95, GREEN)


# ── gun tower (origin on the hull deck, aft) ─────────────────────────────────
HOUSE_SEAT = (0.0, -3.4, 1.5)


def house(bm, color):
    seg, _ = loft(bm, color, [octo(-.4, 2.4, -3.0, 3.2, 1.1), octo(.6, 2.25, -2.9, 2.8, 1.0),
                              octo(1.1, 1.9, -2.4, 2.0, .7), octo(1.6, 1.9, -2.3, 2.0, .7)], RED,
                  lambda s, i: GREEN if s == 1 else None)
    recess(bm, color, [seg[0, k] for k in (0, 4)], .22, .14, GREEN, RED)
    for s in (1, -1):
        for y in (-1.0, 1.0):
            shield(bm, color, (s * 2.3, y, .35), (s, 0, .55), .75, GREEN if y > 0 else RED)


# ── shield sponson (right side; origin on the hull flank) ────────────────────
SPONSON_SEAT = (3.1, -3.8, 0.0)


def sponson(bm, color):
    ox, oy, oz = SPONSON_SEAT
    # (x of the outer wall, y, top z): a pod along the flank, its inner wall inside the hull
    st = [(4.6, -7.4, .7), (6.0, -6.2, 1.0), (6.2, -1.6, 1.0), (4.8, .2, .7), (3.2, 1.2, .35)]
    rings = [[(x - ox, y - oy, z - oz) for x, z in ((2.4, t), (xo - .6, t), (xo, t - .5), (xo, -.5), (xo - .6, -.95),
                                                   (2.4, -.95))] for xo, y, t in st]
    loft(bm, color, rings, RED, lambda s, i: GREEN if i == 0 else None)
    for n, y in enumerate((-5.6, -3.8, -2.0)):
        shield(bm, color, (6.05 + .03 * n - ox, y - oy, .4), (.55, 0, 1), .92, GREEN if n != 1 else RED)


# ── engine (origin on the hull stern, runs aft) ──────────────────────────────
def engine(bm, color):
    """Tall oval ports in a row of three, the middle one longest."""
    front = hull_ring(.2, 3.0, 1.4, 1.3, .7)
    loft(bm, color, [front, [(x, -1.6, z) for x, _, z in front], [(x * .98, -2.8, z * .9) for x, _, z in front]], RED,
         lambda s, i: GREEN if s == 1 and i in LIGHT else None)
    for x, end in ((-2.1, 4.7), (0.0, 5.5), (2.1, 4.7)):
        port(bm, color, "oval", x, 0.0, -2.4, -end, .72, 1.25)


BERSERKER = {
    "display": "Berserker", "class_type": "corvette", "role": "striker", "core": "core_civic_medium", "scale": 1.5,
    "description": "Draugr Raiders medium raider: a crescent axe-blade ram on a thin haft. Numbers from assets/blender/shipgen/pirate_draugr_berserker.py.",
    "order": ("hull", "engine", "ram", "house", "sponson"), "pairs": ("sponson",),
    "make": {"hull": hull, "engine": engine, "ram": ram, "house": house, "sponson": sponson},
    "seat": {"engine": (0, -6.95, 0), "ram": RAM_SEAT, "house": HOUSE_SEAT, "sponson": SPONSON_SEAT},
    "mounts": {"ram": [("ram_fixed_1", "socket", "medium", -5.2, 4.7, 0, 0),
                       ("ram_fixed_2", "socket", "medium", 5.2, 4.7, 0, 0)],
               "house": [("house_full", "turret", "medium", 0, -.3, 1.6, 0)],
               "sponson": [("sponson_{s}_partial", "turret", "small", 4.6 - 3.1, -3.8 + 3.8, 1.0, -90)]},
    "arcs": {"house_full": 360, "sponson_l_partial": 180, "sponson_r_partial": 180},
    "parts": {
        "hull": (240, 1500, 6, 11500, {"cargo_volume": 45}, [slot("hull_shield", "shield"), slot("hull_cargo", "cargo")]),
        "engine": (120, 750, 20, 10000, {"thruster_force": 110000, "max_torque": 20000}, [slot("engine_boost", "boost")]),
        "ram": (200, 900, 0, 8000, {}, [slot("ram_utility", "utility", "small")]),
        "house": (80, 450, 4, 5000, {"power_capacity": 40, "power_regen": 6}, [slot("house_sensor", "sensor", "small")]),
        "sponson": (90, 450, 4, 5000, {}, []),
    },
    "base_stats": {"cargo_volume": 45, "hp": 220, "mass": 1300, "max_speed": 285, "linear_drag": 0.23,
                   "angular_drag": 0.8, "steering_brake": 0.7, "alignment_drag_base": 0.3, "thruster_force": 290000,
                   "torque_thrust_ratio": 0.3, "gyration_radius": 3.0, "max_torque": 90000, "power_capacity": 360,
                   "power_regen": 65},
}

kit.build("draugr_berserker", BERSERKER)

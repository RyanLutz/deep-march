"""Draugr Raiders Skirmisher (pirate light interceptor, about 12 m). Builds content/ships/draugr_skirmisher/kit.blend
from nothing and writes ship.tres. Safe to run again.
    Blender -b --python pirate_draugr_skirmisher.py
Look: a hatchet. Slots: hull (chisel nose, canopy, knotwork braid, two round shields), engine, blade_l/r (radiator
blades swept forward, each with a gun cheek in its root). Frame: +Y forward, +Z up, metres.
RED = cold steel, GREEN = frost blue.
Mesh audit exceptions (closed shells set into the body): shields, braid strands, gun cheeks, nozzles.
"""
import math, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pirate_draugr_ports import port
from pirate_draugr_thrall import (GREEN, RED, loft, drum, casemate, at, start, build, section, body, canopy, braid,
                                  shield)

AFT = -3.0
# (y, half width, top, chine z, bottom)
KEYS = [(5.4, .22, .16, 0, -.18), (4.2, .72, .46, 0, -.42), (3.0, .9, .64, 0, -.56), (1.4, 1.0, .78, 0, -.66),
        (-1.4, 1.2, .86, 0, -.72), (AFT, 1.05, .72, 0, -.62)]
SEATS = {"engine": (0, AFT, 0), "blade": (1.05, -.8, 0)}
CHEEK = (1.85, .02)
FACE = 2.0
# blade stations (x, leading y, trailing y, half thickness)
BLADE = [(.7, .2, -2.5, .24), (1.9, .7, -2.2, .22), (3.3, 2.3, -1.9, .17), (4.7, 4.5, -1.6, .11),
         (5.25, 3.5, -.7, .03)]
GROOVES = (2.55, 3.25, 3.95)


def hull(bm, color):
    seg = body(bm, color, KEYS, [5.4, 4.2, 3.0, 1.4, -1.4, AFT])
    canopy(bm, color, seg, 2, .28)
    braid(bm, color, KEYS, -2.85, .6, .34, .14, 16)
    for s in (1, -1):
        shield(bm, color, (s * 1.3, -1.85, .46), (s * .45, 0, .89), .85, 12)


def engine(bm, color):
    """Hexagon ports in a vertical pair on a tall stern; the lower one runs further aft, so both show from above."""
    front = section(KEYS, AFT)
    rings = [front, [(x * 1.02, AFT - .5, z * 1.45) for x, _, z in front],
             [(x * .82, AFT - 1.1, z * 1.45) for x, _, z in front]]
    loft(bm, color, rings, RED, lambda s, i: GREEN if s == 0 and i in (1, 8) else None)
    for z, end in ((.56, 2.0), (-.54, 2.9)):
        port(bm, color, "hex", 0, z, AFT - .7, AFT - end, .74, .46)


def blade(bm, color):
    """A broad radiator blade, swept forward and out: frost panel, steel edges, three evenly spaced slots."""
    stations, dark = [(x, l, t, h) for x, l, t, h in BLADE], set()
    for g in GROOVES:
        for dx, deep in ((-.13, 1), (-.08, .3), (.08, .3), (.13, 1)):
            x = g + dx
            lead, trail, h = at([(-s[0], *s[1:]) for s in BLADE], -x)    # at() wants a falling first column
            stations.append((x, lead, trail, h * deep))
    stations.sort()
    for k, (a, b) in enumerate(zip(stations, stations[1:])):
        if any(abs((a[0] + b[0]) / 2 - g) < .12 for g in GROOVES):
            dark.add(k)

    def ring(x, lead, trail, t):
        c = lead - trail
        return [(x, lead, 0), (x, lead - c * .2, t), (x, trail + c * .14, t * .85), (x, trail, 0),
                (x, trail + c * .14, -t * .6), (x, lead - c * .2, -t * .7)]
    loft(bm, color, [ring(*s) for s in stations], RED, lambda s, i: GREEN if i == 1 and s not in dark else None)
    casemate(bm, color, CHEEK[0], CHEEK[1], -1.3, FACE, .42)


if __name__ == "__main__":
    start()
    build("draugr_skirmisher", "Skirmisher",
          "Draugr Raiders light interceptor built from the kit (hull, engine, forward-swept radiator blades). Numbers from assets/blender/shipgen/pirate_draugr_skirmisher.py.",
          {"hull": hull, "engine": engine, "blade": blade}, SEATS,
          {"blade": [("blade_fixed_{s}", "fixed", CHEEK[0], FACE - 2.4, CHEEK[1])]},
          {"hull": {"hp": 34, "mass": 240, "power_draw": 3, "price": 2000,
                    "module_slots": [{"id": "hull_shield", "categories": ["shield"], "size": "medium"}]},
           "engine": {"hp": 18, "mass": 130, "power_draw": 7, "price": 1300, "thruster_force": 14000, "max_speed": 15,
                      "module_slots": [{"id": "engine_boost", "categories": ["boost", "engine"], "size": "medium"}]},
           "blade_L": {"hp": 10, "mass": 40, "power_draw": 1, "price": 500, "max_torque": 300},
           "blade_R": {"hp": 10, "mass": 40, "power_draw": 1, "price": 500, "max_torque": 300}},
          {"cargo_volume": 5, "hp": 24, "mass": 180, "max_speed": 340, "linear_drag": 0.25, "angular_drag": 0.6,
           "steering_brake": 0.9, "alignment_drag_base": 0.3, "thruster_force": 92000, "torque_thrust_ratio": 0.3,
           "gyration_radius": 1.2, "max_torque": 7500, "power_capacity": 160, "power_regen": 40})

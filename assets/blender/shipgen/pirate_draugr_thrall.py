"""Draugr Raiders Thrall (pirate swarm fighter, about 9 m). Builds content/ships/draugr_thrall/kit.blend from nothing
and writes ship.tres. Safe to run again.
    Blender -b --python pirate_draugr_thrall.py
Look: a short blunt spearhead. Slots: hull (two gun cheeks, canopy, knotwork braid), engine, spike (one central prow
spike), shield_l/r (round shields). Frame: +Y forward, +Z up, metres. RED = cold steel, GREEN = frost blue.
Mesh audit exceptions (closed shells set into the body): gun cheeks, braid strands, nozzles.
The helpers at the top are shared with pirate_draugr_skirmisher.py.
"""
import math, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector
from pirate_draugr_ports import port
from pirate_steppe_scout import (RED, GREEN, YELLOW, BLUE, loft, pull, recess, drum, casemate, at, start, build)


def section(keys, y):
    """Hull ring at y from (y, half width, top, chine z, bottom). 0 top centre, 1-3 right side down, 5 keel."""
    w, T, c, B = at(keys, y)
    right = [(.3 * w, T - .04), (.78 * w, c + (T - c) * .45), (w, c), (.6 * w, B)]
    return [(x, y, z) for x, z in [(0, T)] + right + [(0, B - .05)] + [(-x, z) for x, z in right[::-1]]]


def body(bm, color, keys, stations, frost=(1, 8)):
    """The hull: large frost deck slopes, steel spine and edges. Returns the faces by (row, segment)."""
    seg, _ = loft(bm, color, [section(keys, y) for y in stations], RED,
                  lambda s, i: GREEN if i in frost else None)
    return seg


def canopy(bm, color, seg, row, height):
    top = pull(bm, color, [seg[row, i] for i in (0, 9)], RED,
               lambda c: Vector((c.x * .95, c.y, c.z + height)))
    for s in (1, -1):
        recess(bm, color, [f for f in top if f.calc_center_median().x * s > 0], .07, .05, YELLOW)


def braid(bm, color, keys, y0, y1, amp, width=.13, n=12):
    """Knotwork: two strands crossing three times down the spine."""
    for s in (1, -1):
        rings = []
        for k in range(n + 1):
            v = k / n
            y = y0 + (y1 - y0) * v
            x = s * amp * math.sin(v * math.tau * 1.5)
            z = at(keys, y)[1]
            h = .1 + s * .04 * math.cos(v * math.tau * 1.5)      # one strand over, one under, in turn
            rings.append([(x - width, y, z - .12 - s * .01), (x - width * .6, y, z + h), (x + width * .6, y, z + h),
                          (x + width, y, z - .12 - s * .01)])
        loft(bm, color, rings, GREEN)


def shield(bm, color, centre, normal, r, n=12):
    """A round shield: steel rim, frost field, raised steel boss. Starts .25 m inside the surface it sits on."""
    nz = Vector(normal).normalized()
    u = nz.orthogonal().normalized()
    w = nz.cross(u)
    st = [(1.0, -.25), (1.0, .14), (.88, .2), (.76, .13), (.34, .2), (.26, .36), (.08, .46)]
    rings = [[Vector(centre) + nz * h + (u * math.cos(a) + w * math.sin(a)) * r * k
              for a in (i * math.tau / n for i in range(n))] for k, h in st]
    loft(bm, color, rings, RED, lambda s, i: GREEN if s == 3 else None)


# ── Thrall ───────────────────────────────────────────────────────────────────
AFT = -2.0
# (y, half width, top, chine z, bottom)
KEYS = [(2.9, .66, .36, -.02, -.32), (1.6, 1.55, .64, -.02, -.55), (.2, 2.25, .76, 0, -.62),
        (-1.05, 3.1, .76, 0, -.4), (-1.3, 1.25, .73, 0, -.62), (AFT, 1.05, .62, 0, -.55)]
SEATS = {"engine": (0, AFT, 0), "spike": (0, 2.9, 0), "shield": (1.85, -.15, .42)}
CHEEK = (1.05, .3)
FACE = 2.8


def hull(bm, color):
    seg = body(bm, color, KEYS, [2.9, 1.6, .2, -1.05, -1.3, AFT], (1, 2, 7, 8))
    for v in bm.verts:           # sweep the shoulder points aft: the barbs of the spearhead
        if abs(v.co.x) > 2.9:
            v.co.y -= .8
    canopy(bm, color, seg, 1, .26)
    braid(bm, color, KEYS, -1.9, .15, .3)
    for s in (1, -1):
        casemate(bm, color, s * CHEEK[0], CHEEK[1], -.6, FACE, .42)


def engine(bm, color):
    """Hexagon ports in a row of three, the middle one longest, on a widened flat stern."""
    front = section(KEYS, AFT)
    rings = [front, [(x * 1.25, AFT - .4, z * 1.06) for x, _, z in front],
             [(x * 1.55, AFT - .9, z * .8) for x, _, z in front]]
    loft(bm, color, rings, RED, lambda s, i: GREEN if s == 0 and i in (1, 8) else None)
    for x, end in ((-1.12, 1.7), (0, 2.2), (1.12, 1.7)):
        port(bm, color, "hex", x, -.02, AFT - .6, AFT - end, .47, .4)


def spike(bm, color):
    """The prow: a frost socket ring on the blunt nose and one four-edged spike."""
    def ring(y, w, h, n=8):
        return [(w * math.cos(i * math.tau / n), y, h * math.sin(i * math.tau / n) - .02) for i in range(n)]
    loft(bm, color, [ring(2.6, .4, .28), ring(2.75, .62, .46), ring(3.25, .58, .42), ring(3.35, .36, .27),
                     ring(3.7, .3, .23), ring(4.0, .46, .3), ring(5.7, .03, .02)], RED,
         lambda s, i: GREEN if s in (1, 2, 5) else None)


if __name__ == "__main__":
    start()
    build("draugr_thrall", "Thrall",
          "Draugr Raiders swarm fighter built from the kit (hull, engine, spike prow, round shields). Numbers from assets/blender/shipgen/pirate_draugr_thrall.py.",
          {"hull": hull, "engine": engine, "spike": spike,
           "shield": lambda bm, color: shield(bm, color, SEATS["shield"], (.45, 0, .89), .9)}, SEATS,
          {"hull": [("hull_fixed_1", "fixed", -CHEEK[0], FACE - 2.4, CHEEK[1]),
                    ("hull_fixed_2", "fixed", CHEEK[0], FACE - 2.4, CHEEK[1])]},
          {"hull": {"hp": 22, "mass": 150, "power_draw": 2, "price": 900,
                    "module_slots": [{"id": "hull_shield", "categories": ["shield"], "size": "medium"}]},
           "engine": {"hp": 10, "mass": 80, "power_draw": 5, "price": 600, "thruster_force": 9000, "max_speed": 15,
                      "module_slots": [{"id": "engine_boost", "categories": ["boost", "engine"], "size": "medium"}]},
           "spike": {"hp": 8, "mass": 20, "power_draw": 0, "price": 200},
           "shield_L": {"hp": 10, "mass": 20, "power_draw": 0, "price": 150},
           "shield_R": {"hp": 10, "mass": 20, "power_draw": 0, "price": 150}},
          {"cargo_volume": 3, "hp": 12, "mass": 90, "max_speed": 370, "linear_drag": 0.25, "angular_drag": 0.6,
           "steering_brake": 0.95, "alignment_drag_base": 0.3, "thruster_force": 62000, "torque_thrust_ratio": 0.32,
           "gyration_radius": 1.0, "max_torque": 4800, "power_capacity": 110, "power_regen": 30})

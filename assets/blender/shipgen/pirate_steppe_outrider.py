"""Steppe Horde Outrider (pirate light interceptor, about 14 m). Builds content/ships/steppe_outrider/kit.blend from
nothing and writes ship.tres. Safe to run again.
    Blender -b --python pirate_steppe_outrider.py
Look: a drawn horse bow. A long arrow fuselage; each wing sweeps back and curls forward again into a horn.
Slots: hull (lamellar arrow, canopy, one small deck turret), engine (two stacked-slit pods on outboard booms), wing_l/r (bow wing with a
fixed gun at the root). Helpers and frame: pirate_steppe_scout.py.
"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True
import bmesh
from mathutils import Vector
from pirate_steppe_scout import (RED, GREEN, YELLOW, BLUE, loft, pull, recess, tube, casemate, section,
                                 fuselage, start, new_bm, mesh_of, build)
from pirate_steppe_nozzles import port, slits

AFT = -3.4
# (y, half width, top, chine z, bottom)
KEYS = [(7.2, .06, .02, -.08, -.16), (5.6, .42, .28, -.1, -.4), (3.6, .85, .55, -.08, -.62), (1.4, 1.25, .82, -.05, -.82),
        (-1.0, 1.5, .88, -.05, -.86), (AFT, 1.25, .76, -.05, -.74)]
SEATS = {"engine": (0, AFT, 0), "wing": (1.15, -.6, -.1)}
TURRET = (0, -1.7, 1.18)      # base of the turret
GUN = (2.25, -.12)            # x, z of the wing gun
FACE = 1.9                    # y of its muzzle face


def hull(bm, color):
    seg, rows = fuselage(bm, color, KEYS, [7.2, 5.3, 3.9, 1.1, -.4, -1.9, AFT], lift=.17, tip=.45,
                         plain=(2, 4), bare={(1, 1), (3, -1)}, steps=(2.6, 1.6, -1.2))
    faces = [seg[s, i] for s in rows[2] for i in (0, 9)]
    top = pull(bm, color, faces, RED,
               lambda c: Vector((c.x * .75, c.y - (.6 if c.y > 3.5 else 0), c.z + (.1 if c.y > 3.5 else .34 if c.y > 1.5 else .2))))
    for s in (1, -1):
        side = [f for f in top if f.calc_center_median().x * s > 0]
        recess(bm, color, side, .09, .05, YELLOW, RED)
    # turret seat: a grey drum out of the deck
    x, y, z = TURRET
    loft(bm, color, [[(x + r * math.cos(a), y + r * math.sin(a), h) for a in (i * math.tau / 10 for i in range(10))]
                     for r, h in ((1.12, .55), (1.05, z - .14), (.92, z))], RED)


def engine(bm, color):
    front = section(KEYS, AFT)
    mid = [(x * 1.02, AFT - .8, z * .95) for x, _, z in front]
    rear = [(x * .5, AFT - 1.9, z * .6) for x, _, z in front]
    loft(bm, color, [front, mid, rear], RED, lambda s, i: GREEN if s == 0 and i in (1, 8) else None)
    # outboard booms: a pod of two stacked slits at the end of each, its blade on top
    for s in (1, -1):
        loft(bm, color, [[(s * x, y, -.08 + z) for y, z in ((AFT - .2, -.2), (AFT - .5, .22), (AFT - 1.6, .22),
                                                            (AFT - 1.9, -.2))] for x in (.4, 2.0)], RED)
        port(bm, color, s * 2.3, -.08, AFT + .3, AFT - 1.6, .98, .98, .96, throat=False)
        slits(bm, color, s * 2.3, -.08, AFT - 1.0, AFT - 4.1, .92, .9, 2)
        loft(bm, color, [[(s * 2.3 + dx, y, z) for y, z in ((AFT - .3, .7), (AFT - 2.6, .7), (AFT - 3.9, 1.9),
                                                          (AFT - 3.0, 1.9))] for dx in (-.07, .07)], GREEN)


def wing(bm, color):
    """The bow limb: root -> swept back -> knee -> forward horn. One loft; lamella strips step along the upper face."""
    # (lead x, lead y, trail x, trail y, z, thickness, colour of the strip that starts here)
    st = [(.9, 1.0, .9, -2.6, -.08, .34, GREEN), (2.2, .15, 2.2, -3.0, -.08, .34, RED),
          (2.3, .05, 2.3, -3.04, -.08, .24, GREEN), (3.6, -.9, 3.65, -3.55, -.06, .3, RED),
          (3.7, -.95, 3.76, -3.57, -.06, .2, GREEN), (4.45, -1.3, 5.25, -3.6, -.03, .26, RED),
          (4.5, -.7, 5.6, -2.3, 0, .24, GREEN), (4.55, 1.0, 5.4, .1, .04, .2, RED),
          (4.2, 2.6, 4.75, 2.0, .1, .14, RED), (3.45, 4.0, 3.52, 3.93, .18, .03, RED)]
    rings = []
    for lx, ly, tx, ty, z, t, _ in st:
        lead, trail = Vector((lx, ly, z)), Vector((tx, ty, z))
        up, dn = Vector((0, 0, t)), Vector((0, 0, -t * .5))
        rings.append([lead, lead.lerp(trail, .3) + up, lead.lerp(trail, .75) + up * .8, trail,
                      lead.lerp(trail, .75) + dn, lead.lerp(trail, .3) + dn])
    loft(bm, color, rings, RED, lambda s, i: st[s][6] if i in (0, 1) else None)
    casemate(bm, color, GUN[0], GUN[1], -1.9, FACE, .5)


def turret():
    """A small lamellar gun house in rust red on the grey drum, two horns beside the gun. Front +Y."""
    bm, color = new_bm()
    def ring(z, hx, yb, yf, c):
        return [(hx, yb + c, z), (hx, yf - c, z), (hx - c, yf, z), (-hx + c, yf, z), (-hx, yf - c, z),
                (-hx, yb + c, z), (-hx + c, yb, z), (hx - c, yb, z)]
    loft(bm, color, [ring(0, .7, -.75, .6, .3), ring(.14, .76, -.85, .68, .32), ring(.2, .66, -.75, .6, .28),
                     ring(.85, .58, -.68, .52, .25), ring(1.1, .34, -.45, .2, .16)], GREEN,
         lambda s, i: RED if s == 0 else None)
    # mantlet round the gun
    def slab(y, hx, z0, z1):
        return [(-hx, y, z0), (hx, y, z0), (hx, y, z1), (-hx, y, z1)]
    loft(bm, color, [slab(.3, .42, .2, .95), slab(.78, .42, .2, .95), slab(.9, .3, .3, .85)], RED)
    for s in (1, -1):
        tube(bm, color, [(s * .5, .15, .45), (s * .86, .6, .5), (s * .8, 1.2, .65), (s * .58, 1.55, .85)],
             [.17, .15, .09, .01], 5)
    return mesh_of("turret_hull_full", bm), (0, .5, .57)


start()
build("steppe_outrider", "Outrider",
      "Steppe Horde light interceptor built from the kit (hull, engine, bow wings). Numbers from assets/blender/shipgen/pirate_steppe_outrider.py.",
      {"hull": hull, "engine": engine, "wing": wing}, SEATS,
      {"hull": [("hull_full", "full_turret", *TURRET)],
       "wing": [("wing_{s}_fixed", "fixed", GUN[0], FACE - 2.4, GUN[1])]},
      {"hull": {"hp": 55, "mass": 340, "power_draw": 3, "price": 2600,
                "module_slots": [{"id": "hull_shield", "categories": ["shield"], "size": "medium"},
                                 {"id": "hull_utility", "categories": ["utility"], "size": "small"}]},
       "engine": {"hp": 26, "mass": 170, "power_draw": 9, "price": 1800, "thruster_force": 24000, "max_speed": 20,
                  "module_slots": [{"id": "engine_boost", "categories": ["boost", "engine"], "size": "medium"}]},
       "wing_L": {"hp": 16, "mass": 55, "power_draw": 0.5, "price": 700, "max_torque": 600,
                  "module_slots": [{"id": "wing_utility", "categories": ["utility"], "size": "small"}]},
       "wing_R": {"hp": 16, "mass": 55, "power_draw": 0.5, "price": 700, "max_torque": 600}},
      {"cargo_volume": 8, "hp": 40, "mass": 250, "max_speed": 335, "linear_drag": 0.25, "angular_drag": 0.65,
       "steering_brake": 0.9, "alignment_drag_base": 0.32, "thruster_force": 120000, "torque_thrust_ratio": 0.32,
       "gyration_radius": 1.5, "max_torque": 9500, "power_capacity": 160, "power_regen": 40},
      turrets={"hull_full": turret()}, arcs={"hull_full": 360})

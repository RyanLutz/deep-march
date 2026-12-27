"""Maelstrom Syndicate Splice (light interceptor, about 12 m). Builds content/ships/maelstrom_splice/ from nothing.
    Blender -b --python pirate_maelstrom_splice.py
Look: two long straight serrated blades with a slim pod between them and broad swept wings. Slots: hull, engine (two X
cross drives), blade_l/r (prong, wing and fixed socket). Helpers and colours: pirate_maelstrom_spark.py.
"""
import os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pirate_maelstrom_spark import *

SEATS = {"engine": (0, -3.2, 0), "blade": (.9, -1.2, 0)}


def hull(bm, color):
    body(bm, color, [(3.6, .3, -.25, .25), (2.0, .85, -.6, .6), (-1.0, 1.1, -.75, .8), (-3.25, .95, -.65, .7)])
    for y0, y1, z in ((-2.5, -1.4, 1.35), (-1.1, 0, 1.2), (.3, 1.4, 1.0)):     # stepped armour hoops, no canopy
        tier(bm, color, [(.5, .74, y0, y1), (z, .52, y0 + .1, y1 - .2)], RED, c=.3)
        beam(bm, color, (0, y0 + .15, z), (0, y1 - .25, z), .13, GREEN)
    lens(bm, color, (0, 2.3, .62), (0, .4, 1), .3)
    spike(bm, color, (0, -1.6, 1.2), (0, -3.4, 2.5), .26, GREEN)


def blade_part(bm, color):
    # the long prong, its inner edge straight and dark
    blade(bm, color, [(-3.0, 1.45, 2.85, 0, .42), (-.5, 1.45, 3.1, 0, .46), (2.6, 1.45, 2.8, -.02, .34),
                      (6.9, 1.55, 1.68, -.05, .04)], RED, lambda r, i: GREEN if i == 5 else None)
    for y, x in ((.6, 2.95), (2.3, 2.75), (4.0, 2.35)):
        spike(bm, color, (x - .1, y, 0), (x + .65, y - .75, .05), .22, GREEN)
    for y in (1.8, 3.6):
        spike(bm, color, (1.55, y, 0), (.95, y - .6, .05), .15, GREEN)
    # root arms into the hull
    for y in (.0, -2.3):
        beam(bm, color, (.8, y, 0), (1.8, y, 0), .34, GREEN)
    # broad swept wing with a two-ended tip blade
    plate(bm, color, [(2.5, -.1), (5.0, -2.2), (5.0, -3.5), (2.5, -3.2)], -.18, .12, GREEN, .3)
    plate(bm, color, [(2.9, -1.0), (4.5, -2.35), (4.5, -2.95), (2.9, -2.8)], 0, .24, RED, .12)
    blade(bm, color, [(-4.8, 5.0, 5.06, -.02, .03), (-3.2, 4.8, 5.4, -.02, .2), (-1.9, 4.85, 5.3, -.02, .18),
                      (.4, 5.05, 5.11, -.02, .03)], RED)
    # gun box on the wing root
    body(bm, color, [(-2.6, .5, .0, .72), (.4, .5, .0, .72), (1.0, .42, .05, .55)], RED, cx=2.25)
    port(bm, color, 2.25, .6, 1.7, .3, "small")
    glow(bm, color, [(2.25, -2.3, .72), (2.25, -.1, .72)], .08)
    lens(bm, color, (2.25, -2.45, .7), (0, -.3, 1), .17)


def engine(bm, color):
    body(bm, color, [(-3.1, .98, -.66, .7), (-3.7, 1.5, -.6, .6)], GREEN)
    for s in (1, -1):
        nozzle(bm, color, cross(.98, .3), s * .95, 0, -3.55, -4.9, .08)


build("maelstrom_splice", {
    "display": "Splice", "class_type": "fighter", "role": "screen", "core": "core_civic_small", "scale": 0.6,
    "rarity": "common",
    "description": "Maelstrom Syndicate light interceptor: twin serrated blades round a blind pod. Numbers from assets/blender/shipgen/pirate_maelstrom_splice.py.",
    "order": ("hull", "engine", "blade"), "pairs": ("blade",),
    "make": {"hull": hull, "engine": engine, "blade": blade_part}, "seat": SEATS,
    "mounts": {"blade": [("blade_fixed_{s}", "small", 2.25, 1.7, .3, 0)]},
    "arcs": {},
    "parts": {
        "hull": (34, 240, 3, 2000, {}, [slot("hull_shield", "shield")]),
        "engine": (18, 130, 7, 1300, {"thruster_force": 14000, "max_speed": 15}, [slot("engine_boost", "boost engine")]),
        "blade": (10, 40, 1, 500, {"max_torque": 300}, []),
    },
    "base_stats": {"cargo_volume": 5, "hp": 24, "mass": 180, "max_speed": 340, "linear_drag": 0.25,
                   "angular_drag": 0.6, "steering_brake": 0.9, "alignment_drag_base": 0.3, "thruster_force": 92000,
                   "torque_thrust_ratio": 0.3, "gyration_radius": 1.2, "max_torque": 7500, "power_capacity": 160,
                   "power_regen": 40},
})

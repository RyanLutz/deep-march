"""Maelstrom Syndicate Gridrunner (scout raider, about 15 m). Builds content/ships/maelstrom_gridrunner/ from nothing.
    Blender -b --python pirate_maelstrom_gridrunner.py
Look: curved serrated mandibles, and two wide comb-shaped sensor arrays on open booms. Slots: hull, engine (a centre
slit between two diamonds), prow, mast (stern antenna gantry), array_l/r. Helpers and colours:
pirate_maelstrom_spark.py.
"""
import os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pirate_maelstrom_spark import *

SEATS = {"engine": (0, -4.4, 0), "prow": (0, 2.8, 0), "mast": (0, -3.0, .9), "array": (1.8, -1.0, 0)}


def hull(bm, color):
    body(bm, color, [(3.0, 1.35, -.8, .7), (1.0, 1.95, -1.0, .95), (-3.0, 1.85, -1.0, .95), (-4.45, 1.4, -.8, .8)])
    # dark deck plates, port and starboard
    for s in (1, -1):
        plate(bm, color, [(s * 1.05, 2.2), (s * 1.6, 1.6), (s * 1.6, -2.4), (s * 1.05, -2.8)], .8, 1.12, GREEN, .1)
        port(bm, color, s * 1.15, 1.8, 3.45, -.15, "small")
        # side boxes with a red slit
        body(bm, color, [(-2.4, .42, -.5, .5), (.4, .42, -.5, .5), (1.0, .2, -.3, .3)], GREEN, cx=s * 1.98)
        glow(bm, color, [(s * 2.42, -2.0, .12), (s * 2.42, .1, .12)], .09)
        pipe(bm, color, [(s * 1.6, 1.8, -.6), (s * 2.3, .8, -.8), (s * 2.3, -2.2, -.8), (s * 1.5, -3.4, -.5)], .2, GREEN)
    barbette(bm, color, 0, -.2, 1.3, .7, "small")


def prow(bm, color):
    body(bm, color, [(2.6, 1.3, -.7, .55), (3.3, 1.1, -.55, .4)], GREEN)
    for s in (1, -1):
        # a bowed mandible: out from the cheek, then in to the point
        st = ((2.9, .55, 1.6, 0, .42), (4.8, 1.25, 2.45, 0, .44), (6.6, 1.15, 2.1, -.03, .3), (9.3, .3, .42, -.08, .04))
        blade(bm, color, [(y, s * a, s * b, z, t) for y, a, b, z, t in st], RED,
              lambda r, i: GREEN if i == 5 else None)
        for x, y in ((2.1, 4.0), (2.38, 5.2), (2.0, 6.7)):
            spike(bm, color, (s * (x - .15), y, 0), (s * (x + .55), y - .6, .1), .2, GREEN)
        for x, y in ((1.2, 5.0), (1.15, 6.2), (.9, 7.3)):
            spike(bm, color, (s * (x + .05), y, 0), (s * (x - .55), y - .35, .0), .17, GREEN)
        glow(bm, color, [(s * 1.35, 3.6, .46), (s * 1.8, 4.8, .46), (s * 1.68, 6.4, .3)], .08)
    for y in (3.45, 3.8, 4.15):     # coil bars in the throat
        ycyl(bm, color, 0, -.15, [(y, .42), (y + .18, .42)], 8, GREEN)
    beam(bm, color, (0, 3.2, -.15), (0, 4.5, -.15), .18)


def mast(bm, color):
    """The stern gantry: two legs, a yard and three aerials."""
    tier(bm, color, [(.8, .8, -3.9, -2.2), (1.25, .5, -3.6, -2.6)], GREEN)
    for s in (1, -1):
        beam(bm, color, (s * .45, -3.1, 1.1), (s * 1.3, -4.1, 2.6), .14, GREEN)
        spike(bm, color, (s * 1.3, -4.1, 2.5), (s * 1.5, -4.7, 4.0), .15)
    beam(bm, color, (-1.45, -4.1, 2.6), (1.45, -4.1, 2.6), .16)
    spike(bm, color, (0, -3.3, 1.2), (0, -4.3, 3.6), .2)


def array(bm, color):
    """An open boom with a comb of receiver blades and a camera at each end."""
    for y in (.0, -2.0):
        beam(bm, color, (1.6, y, .1), (4.4, -1.0 + (y + 1.0) * .35, .1), .18, GREEN)
    beam(bm, color, (2.7, -.3, .1), (3.4, -1.55, .1), .1, GREEN)
    body(bm, color, [(-2.5, .26, -.12, .34), (.7, .26, -.12, .34)], RED, cx=4.45)
    for y in (.3, -.6, -1.5, -2.3):
        spike(bm, color, (4.6, y, .12), (6.1, y - .5, .12), .16)
    spike(bm, color, (4.45, .5, .12), (4.3, 3.0, .12), .2)
    spike(bm, color, (4.45, -2.3, .12), (4.6, -4.2, .12), .16, GREEN)
    lens(bm, color, (4.45, .7, .12), (0, 1, 0), .18)
    glow(bm, color, [(4.45, -2.3, .34), (4.45, .4, .34)], .08)


def engine(bm, color):
    body(bm, color, [(-4.3, 1.45, -.82, .82), (-5.0, 1.8, -.7, .7)], GREEN)
    nozzle(bm, color, slit(.36, 1.05), 0, 0, -4.9, -6.3, .1)
    for s in (1, -1):
        nozzle(bm, color, diamond(.82, .82), s * 1.25, 0, -4.9, -5.8, .13)


build("maelstrom_gridrunner", {
    "display": "Gridrunner", "class_type": "fighter", "role": "screen", "core": "core_civic_small", "scale": 0.9,
    "description": "Maelstrom Syndicate scout raider: serrated mandibles and two comb sensor arrays. Numbers from assets/blender/shipgen/pirate_maelstrom_gridrunner.py.",
    "order": ("hull", "engine", "prow", "mast", "array"), "pairs": ("array",),
    "make": {"hull": hull, "engine": engine, "prow": prow, "mast": mast, "array": array}, "seat": SEATS,
    "mounts": {"hull": [("hull_fixed_1", "small", -1.15, 3.45, -.15, 0), ("hull_fixed_2", "small", 1.15, 3.45, -.15, 0),
                        ("hull_partial", "small", 0, -.2, 0, 0)]},
    "arcs": {"hull_partial": 300},
    "parts": {
        "hull": (80, 500, 6, 4200, {"cargo_volume": 12}, [slot("hull_shield", "shield"), slot("hull_cargo", "cargo", "small")]),
        "engine": (40, 250, 10, 3200, {"thruster_force": 45000, "max_torque": 5000}, [slot("engine_boost", "boost")]),
        "prow": (30, 90, 0, 900, {}, [slot("prow_sensor", "sensor", "small")]),
        "mast": (20, 70, 0, 700, {"power_capacity": 20}, []),
        "array": (20, 90, 0, 700, {"power_regen": 3}, []),
    },
    "base_stats": {"cargo_volume": 12, "hp": 55, "mass": 320, "max_speed": 385, "linear_drag": 0.25,
                   "angular_drag": 0.7, "steering_brake": 0.9, "alignment_drag_base": 0.35, "thruster_force": 125000,
                   "torque_thrust_ratio": 0.32, "gyration_radius": 1.8, "max_torque": 16000, "power_capacity": 150,
                   "power_regen": 36},
})

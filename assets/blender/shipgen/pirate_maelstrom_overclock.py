"""Maelstrom Syndicate Overclock (medium raider, about 27 m). Builds content/ships/maelstrom_overclock/ from nothing.
    Blender -b --python pirate_maelstrom_overclock.py
Look: a broad flat arrowhead with a short two-tusk boarding ram and a coil mouth. Slots: hull, engine (a cross cluster:
one X with four diamonds), ram, head (blind sensor house with a turret), wing_l/r. Helpers and colours:
pirate_maelstrom_spark.py.
"""
import os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pirate_maelstrom_spark import *

SEATS = {"engine": (0, -9.0, 0), "ram": (0, 7.5, 0), "head": (0, -3.0, 2.0), "wing": (6.0, -4.0, 0)}


def hull(bm, color):
    body(bm, color, [(8.0, 3.8, -1.8, 1.3), (2.0, 5.4, -2.4, 2.0), (-4.0, 6.6, -2.6, 2.2), (-9.1, 5.0, -2.4, 2.0)], c=.6)
    for s in (1, -1):
        # two dark armour lanes that follow the arrow
        plate(bm, color, [(s * 1.6, 7.2), (s * 2.4, 7.2), (s * 4.4, -1.5), (s * 4.4, -8.2), (s * 3.5, -8.2), (s * 3.5, -1.0)],
              1.5, 2.55, GREEN, .3)
        # red slit box on the flank
        body(bm, color, [(-4.6, .5, -.8, .6), (-1.0, .5, -.8, .6)], GREEN, cx=s * 6.75)
        glow(bm, color, [(s * 7.3, -4.2, -.1), (s * 7.3, -1.4, -.1)], .18)
        for y in (-5.6, -6.9, -8.2):
            pipe(bm, color, [(s * 2.6, y, 2.0), (s * 3.4, y, 3.4), (s * 4.8, y, 3.2), (s * 5.4, y, 1.8)], .42, GREEN)
        lens(bm, color, (s * 3.95, 5.4, 1.55), (s * .3, .4, 1), .42)


def ram(bm, color):
    body(bm, color, [(7.3, 4.1, -1.85, 1.35), (9.2, 3.9, -1.6, 1.1)], GREEN, c=.5)
    for s in (1, -1):
        st = ((8.6, 1.5, 4.6, 0, 1.45), (11.5, 1.5, 4.3, -.1, 1.25), (14.0, 1.55, 3.2, -.2, .8), (17.6, 1.6, 1.85, -.3, .1))
        blade(bm, color, [(y, s * a, s * b, z, t) for y, a, b, z, t in st], RED,
              lambda r, i: GREEN if i == 5 else None)
        for x, y in ((4.3, 10.2), (3.95, 12.4), (3.05, 14.4)):      # outer serrations
            spike(bm, color, (s * (x - .3), y, 0), (s * (x + 1.2), y - 1.2, .2), .5, GREEN)
        for y in (10.6, 12.4, 14.2):                                # inner teeth
            spike(bm, color, (s * 1.65, y, -.2), (s * .45, y + .5, -.3), .38)
        port(bm, color, s * 3.55, 9.2, 11.6, .9, "medium")
    for x in (-.96, -.32, .32, .96):      # the coil mouth: dark bars with red between them
        ycyl(bm, color, x, -.2, [(9.0, .24), (10.6, .24), (10.9, .12)], 6, GREEN)
    for x in (-.64, 0, .64):
        glow(bm, color, [(x, 9.15, -.2), (x, 10.0, -.2)], .14)


def head(bm, color):
    """A blind armoured sensor prow: wedge, one red slit, a crest of spikes each side of the turret."""
    tier(bm, color, [(1.8, 3.0, -7.6, 2.0), (3.2, 2.6, -7.4, 1.0), (4.3, 2.0, -6.8, -.2)], c=.5)
    body(bm, color, [(.3, 1.5, 2.1, 3.4), (2.4, 1.15, 2.1, 3.0)], GREEN)
    glow(bm, color, [(-.8, 2.45, 2.6), (.8, 2.45, 2.6)], .24)
    barbette(bm, color, 0, -3.6, 4.7, 4.1, "medium")
    for s in (1, -1):
        for y in (-2.2, -4.4, -6.4):
            spike(bm, color, (s * 1.9, y, 3.8), (s * 3.3, y - 1.4, 5.4), .4, GREEN)
        glow(bm, color, [(s * 1.5, 1.6, 3.25), (s * 2.6, .2, 3.2)], .12)


def wing(bm, color):
    plate(bm, color, [(5.0, 3.4), (13.6, -6.2), (14.4, -11.6), (9.4, -8.6), (5.0, -8.6)], -.9, .7, GREEN, .5)
    plate(bm, color, [(6.4, .0), (11.6, -5.8), (11.8, -8.0), (6.4, -7.4)], .3, 1.25, RED, .35)
    barbette(bm, color, 9.2, -5.2, 1.7, .9, "small")
    for y, x in ((-3.4, 11.0), (-6.2, 13.0)):
        spike(bm, color, (x - .4, y, -.1), (x + 1.3, y - 1.3, -.1), .55, RED)
    spike(bm, color, (13.9, -10.4, 0), (15.0, -15.2, 0), .5)
    spike(bm, color, (8.6, -8.2, 0), (8.8, -11.8, 0), .4)
    glow(bm, color, [(6.4, -8.0, .7), (9.4, -8.0, .7), (12.6, -9.8, .7)], .14)


def engine(bm, color):
    body(bm, color, [(-8.9, 5.3, -2.35, 1.95), (-10.8, 4.8, -2.1, 1.9)], GREEN, c=.5)
    nozzle(bm, color, cross(1.75, .52), 0, -.1, -10.6, -13.4, .15)
    for s in (1, -1):
        for z, y1 in ((.9, -12.6), (-1.0, -12.0)):
            nozzle(bm, color, diamond(1.05, .9), s * 3.3, z, -10.4, y1, .2)


build("maelstrom_overclock", {
    "display": "Overclock", "class_type": "corvette", "role": "striker", "core": "core_civic_medium", "scale": 1.5,
    "description": "Maelstrom Syndicate medium raider: a flat arrowhead with a serrated boarding ram. Numbers from assets/blender/shipgen/pirate_maelstrom_overclock.py.",
    "order": ("hull", "engine", "ram", "head", "wing"), "pairs": ("wing",),
    "make": {"hull": hull, "engine": engine, "ram": ram, "head": head, "wing": wing}, "seat": SEATS,
    "mounts": {"ram": [("ram_fixed_1", "medium", -3.55, 11.6, .9, 0), ("ram_fixed_2", "medium", 3.55, 11.6, .9, 0)],
               "head": [("head_full", "medium", 0, -3.6, 0, 0)],
               "wing": [("wing_{s}_partial", "small", 9.2, -5.2, 0, -40)]},
    "arcs": {"head_full": 360, "wing_l_partial": 180, "wing_r_partial": 180},
    "parts": {
        "hull": (240, 1500, 6, 11500, {"cargo_volume": 45}, [slot("hull_shield", "shield"), slot("hull_cargo", "cargo")]),
        "engine": (120, 750, 20, 10000, {"thruster_force": 110000, "max_torque": 20000}, [slot("engine_boost", "boost")]),
        "ram": (200, 900, 0, 8000, {}, [slot("ram_utility", "utility", "small")]),
        "head": (80, 450, 4, 5000, {"power_capacity": 40, "power_regen": 6}, [slot("head_sensor", "sensor", "small")]),
        "wing": (90, 450, 4, 2500, {}, []),
    },
    "base_stats": {"cargo_volume": 45, "hp": 220, "mass": 1300, "max_speed": 285, "linear_drag": 0.23,
                   "angular_drag": 0.8, "steering_brake": 0.7, "alignment_drag_base": 0.3, "thruster_force": 290000,
                   "torque_thrust_ratio": 0.3, "gyration_radius": 3.0, "max_torque": 90000, "power_capacity": 360,
                   "power_regen": 65},
})

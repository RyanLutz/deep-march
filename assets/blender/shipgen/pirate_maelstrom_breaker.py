"""Maelstrom Syndicate Breaker (heavy boarding raider, about 40 m). Builds content/ships/maelstrom_breaker/ from nothing.
    Blender -b --python pirate_maelstrom_breaker.py
Look: a hooped armoured barrel with two great hydraulic claws, open boarding gangways on the flanks, stacked drive
pods. Slots: hull, claws, bridge (twin large turret), engine (two columns of diamonds round two slits). Helpers and
colours: pirate_maelstrom_spark.py. The gangways stay empty (real ships dock there).
"""
import os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pirate_maelstrom_spark import *

SEATS = {"claws": (0, 10.0, 0), "bridge": (0, -7.0, 4.0), "engine": (0, -12.0, 0)}
HOOPS = ((5.2, 8.6), (-1.2, 2.2), (-7.6, -4.2))


def hull(bm, color):
    body(bm, color, [(10.2, 5.4, -3.6, 3.4), (8.0, 6.0, -4.0, 4.0), (-12.1, 6.0, -4.0, 4.0)], GREEN, c=.55)
    for y0, y1 in HOOPS:      # light armour hoops over the dark barrel
        body(bm, color, [(y0, 6.5, -4.4, 4.4), (y0 + .4, 6.9, -4.8, 4.8), (y1 - .4, 6.9, -4.8, 4.8), (y1, 6.5, -4.4, 4.4)],
             c=.55)
        for s in (1, -1):
            spike(bm, color, (s * 5.6, (y0 + y1) / 2, 3.6), (s * 8.4, (y0 + y1) / 2 - 1.8, 5.8), .7, GREEN)
    for s in (1, -1):
        for y0, y1 in ((2.6, 4.8), (-3.8, -1.6)):
            # boarding bay: a red-lit hatch and an open gangway with rails
            box(bm, color, s * 5.6, s * 6.2, y0, y1, -1.8, 1.4, GREEN)
            for y in (y0 + .6, (y0 + y1) / 2, y1 - .6):
                glow(bm, color, [(s * 6.3, y, -1.3), (s * 6.3, y, 1.0)], .16)
            box(bm, color, s * 5.8, s * 10.4, y0, y1, -2.2, -1.7, RED)
            for y in (y0 + .15, y1 - .15):
                for x in (8.2, 10.2):
                    beam(bm, color, (s * x, y, -1.9), (s * x, y, .2), .15, GREEN)
                beam(bm, color, (s * 6.0, y, .2), (s * 10.35, y, .2), .16)
        port_y = 8.9
        lens(bm, color, (s * 4.6, port_y, 3.5), (s * .2, 1, .7), .5)
        trace(bm, color, [(s * 2.6, -9.0), (s * 2.6, 9.0)], .14)
        barbette(bm, color, s * 4.3, -.0 + .5, 5.5, 4.4, "small")
    barbette(bm, color, 0, 6.9, 5.8, 4.4, "medium")


def claws(bm, color):
    body(bm, color, [(9.8, 5.3, -3.5, 3.3), (12.0, 4.8, -3.1, 2.9), (13.0, 3.6, -2.4, 2.2)], c=.55)
    for x in (-1.7, -.85, 0, .85, 1.7):       # the burner comb between the arms
        box(bm, color, x - .25, x + .25, 12.5, 13.5, -1.8, 1.6, GREEN)
    for x in (-1.27, -.42, .42, 1.27):
        glow(bm, color, [(x, 13.05, -1.5), (x, 13.05, 1.3)], .15)
    for s in (1, -1):
        port(bm, color, s * 3.2, 11.0, 13.9, -.8, "medium")
        shoulder, elbow, wrist = (s * 4.6, 11.4, .2), (s * 9.8, 15.6, .4), (s * 8.4, 21.0, .4)
        beam(bm, color, shoulder, elbow, 1.25)
        beam(bm, color, elbow, wrist, 1.05)
        for p, r in ((shoulder, 1.55), (elbow, 1.7), (wrist, 1.35)):
            x, y, z = p
            loft(bm, color, [[(x + r * k * math.cos(i * math.tau / 8), y + r * k * math.sin(i * math.tau / 8), z + h)
                              for i in range(8)] for h, k in ((-1.3, .8), (-.8, 1.0), (.8, 1.0), (1.3, .8))], GREEN)
        pipe(bm, color, [(s * 4.6, 12.4, 1.6), (s * 6.0, 14.6, 2.2), (s * 8.6, 16.2, 1.8)], .34, GREEN)
        # the hand: an outer hooked talon and an inner one, closing on the prey
        for a, b, c, r in (((8.6, 21.4), (8.6, 24.8), (5.0, 27.6), 1.15), ((7.8, 21.2), (5.4, 22.6), (3.4, 24.6), .8)):
            pipe(bm, color, [(s * a[0], a[1], .4), (s * b[0], b[1], .4)], r, RED, 6)
            spike(bm, color, (s * b[0], b[1] - .3, .4), (s * c[0], c[1], .4), r * 1.05, RED, 6)
        spike(bm, color, (s * 10.4, 16.0, .4), (s * 13.0, 15.0, .4), .7, GREEN)
        lens(bm, color, (s * 9.8, 15.6, 1.75), (0, 0, 1), .55)


def bridge(bm, color):
    """A stepped blind house aft: red slit band, twin large turret, raked spikes."""
    tier(bm, color, [(3.8, 4.4, -12.0, -2.8), (5.6, 4.0, -11.6, -3.4), (7.6, 3.2, -11.2, -4.6), (8.4, 2.8, -10.8, -5.4)])
    body(bm, color, [(-4.6, 2.0, 5.7, 7.2), (-2.9, 1.7, 5.7, 6.6)], GREEN)
    glow(bm, color, [(-1.2, -2.85, 6.15), (1.2, -2.85, 6.15)], .28)
    barbette(bm, color, 0, -8.0, 9.2, 8.2, "large")
    for s in (1, -1):
        for y in (-5.4, -8.2, -11.0):
            spike(bm, color, (s * 3.3, y, 6.4), (s * 5.6, y - 2.0, 8.6), .6, GREEN)
        glow(bm, color, [(s * 3.0, -3.7, 6.8), (s * 3.55, -5.2, 7.0), (s * 3.55, -10.4, 7.0)], .14)


def engine(bm, color):
    body(bm, color, [(-11.9, 5.9, -3.9, 3.9), (-14.0, 5.2, -3.4, 3.4)], GREEN, c=.55)
    for s in (1, -1):
        nozzle(bm, color, slit(.7, 2.7), s * 1.6, 0, -13.8, -16.8, .2)
        for z, y1 in ((2.6, -19.4), (-2.4, -17.8)):
            x = s * 7.4
            ycyl(bm, color, x, z, [(-9.4, 1.0), (-10.4, 2.0), (-15.6, 2.0), (-16.0, 1.6)], 8, RED,
                 lambda st, i: GREEN if st == 0 else None)
            nozzle(bm, color, diamond(1.9, 1.9), x, z, -15.5, y1, .36)
            beam(bm, color, (s * 4.6, -11.4, z * .6), (x, -12.6, z), .8, GREEN)
        pipe(bm, color, [(s * 4.0, -12.4, 3.4), (s * 4.4, -15.0, 4.6), (s * 7.2, -14.0, 4.6)], .5, RED)


build("maelstrom_breaker", {
    "display": "Breaker", "class_type": "corvette", "role": "striker", "core": "core_civic_medium", "scale": 1.8,
    "description": "Maelstrom Syndicate heavy boarding raider: a hooped barrel with two hydraulic claws. Numbers from assets/blender/shipgen/pirate_maelstrom_breaker.py.",
    "order": ("hull", "claws", "bridge", "engine"), "pairs": (),
    "make": {"hull": hull, "claws": claws, "bridge": bridge, "engine": engine}, "seat": SEATS,
    "mounts": {"hull": [("hull_full", "medium", 0, 6.9, 0, 0), ("hull_partial_1", "small", -4.3, .5, 0, 70),
                        ("hull_partial_2", "small", 4.3, .5, 0, -70)],
               "claws": [("claws_fixed_1", "medium", -3.2, 13.9, -.8, 0), ("claws_fixed_2", "medium", 3.2, 13.9, -.8, 0)],
               "bridge": [("bridge_full", "large", 0, -8.0, 0, 0), ("bridge_full_b", "large", 0, -8.0, 0, 0)]},
    "arcs": {"hull_full": 240, "hull_partial_1": 150, "hull_partial_2": 150, "bridge_full": 360},
    "parts": {
        "hull": (360, 1900, 10, 17000, {"cargo_volume": 50, "power_capacity": 30},
                 [slot("hull_shield", "shield"), slot("hull_cargo", "cargo"), slot("hull_utility", "utility", "small")]),
        "claws": (260, 1100, 4, 9000, {}, []),
        "bridge": (110, 450, 8, 8000, {"power_regen": 6}, [slot("bridge_sensor", "sensor", "small")]),
        "engine": (140, 700, 22, 12000, {"thruster_force": 150000, "max_torque": 16000}, [slot("engine_boost", "boost")]),
    },
    "base_stats": {"cargo_volume": 40, "hp": 180, "mass": 1100, "max_speed": 250, "linear_drag": 0.45,
                   "angular_drag": 2.2, "steering_brake": 0.55, "alignment_drag_base": 0.3, "thruster_force": 200000,
                   "torque_thrust_ratio": 0.28, "gyration_radius": 2.2, "max_torque": 34000, "power_capacity": 220,
                   "power_regen": 45},
})

"""Maelstrom Syndicate Mainframe (large frigate, about 60 m). Builds content/ships/maelstrom_mainframe/ from nothing.
    Blender -b --python pirate_maelstrom_mainframe.py
Look: a long spine with stacked capacitor banks on both sides, a three-point serrated prow, short forward outriggers,
a capacitor tower with a red-banded camera mast, two armoured nacelles. Slots: hull, head, citadel, engine (two X
crosses, two diamonds, two slits), fin_l/r (the outriggers). Helpers and colours: pirate_maelstrom_spark.py.
"""
import os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pirate_maelstrom_spark import *

SEATS = {"head": (0, 13.0, 0), "citadel": (0, -10.0, 3.0), "engine": (0, -19.0, 0), "fin": (3.6, 11.0, 0)}
BANKS = (7.2, 3.6, 0.0, -3.6, -7.2, -10.8)


def hull(bm, color):
    body(bm, color, [(13.2, 4.0, -3.0, 2.8), (10.0, 4.4, -3.4, 3.2), (-19.1, 4.4, -3.4, 3.2)], c=.5)
    for s in (1, -1):
        for y in BANKS:       # capacitor banks: a dark drum on its side, a light clamp and a red charge line
            loft(bm, color, [octa(yy, w, lo, hi, s * 5.3, .65) for yy, w, lo, hi in
                             ((y - 1.3, 1.9, -1.0, 3.2), (y - .9, 2.2, -1.4, 3.9), (y + .9, 2.2, -1.4, 3.9),
                              (y + 1.3, 1.9, -1.0, 3.2))], GREEN)
            box(bm, color, s * 6.6, s * 7.8, y - .5, y + .5, -.6, 3.45, RED)
            if y in BANKS[1::2]:
                glow(bm, color, [(s * 4.4, y, 3.98), (s * 6.4, y, 3.98)], .22)
        for y0, y1 in ((-19.0, -12.4), (9.0, 12.4)):
            body(bm, color, [(y0, 1.3, -1.6, 3.6), (y1, 1.3, -1.6, 3.6)], cx=s * 4.6, c=.5)
        pipe(bm, color, [(s * 4.6, 11.0, 3.4), (s * 5.6, 9.6, 5.0), (s * 5.4, 7.4, 3.8)], .5, GREEN)
    plate(bm, color, [(-2.4, 12.6), (2.4, 12.6), (3.2, 9.0), (3.2, -2.0), (-3.2, -2.0), (-3.2, 9.0)], 3.0, 4.0, GREEN, .4)
    for s in (1, -1):
        trace(bm, color, [(s * 1.3, -2.0), (s * 1.3, 2.0), (s * 2.7, 4.0), (s * 2.7, 9.0), (s * 1.3, 11.0), (s * 1.3, 12.4)], .18)
    barbette(bm, color, 0, 5.4, 5.2, 3.8, "large")


def head(bm, color):
    body(bm, color, [(12.8, 4.1, -3.1, 2.9), (17.0, 3.4, -2.6, 2.4), (20.0, 2.2, -1.8, 1.6)], c=.5)
    body(bm, color, [(19.4, 1.9, -1.4, 1.5), (25.0, 1.3, -1.1, 1.1), (34.0, .15, -.25, .25)], c=.6)      # centre ram
    for s in (1, -1):
        st = ((14.0, 3.0, 5.4, -.6, 1.6), (20.0, 2.8, 5.2, -.8, 1.3), (25.0, 2.4, 4.0, -1.0, .8), (31.0, 2.0, 2.25, -1.1, .1))
        blade(bm, color, [(y, s * a, s * b, z, t) for y, a, b, z, t in st], GREEN,
              lambda r, i: RED if i == 0 else None)
        for x, y in ((5.2, 17.6), (4.85, 21.2), (3.9, 24.6)):
            spike(bm, color, (s * (x - .4), y, -.8), (s * (x + 1.7), y - 1.7, -.6), .7, RED)
        for y in (21.4, 24.0, 26.6):
            spike(bm, color, (s * 2.55, y, -1.0), (s * 1.0, y + .7, -.9), .45, RED)
        lens(bm, color, (s * 2.5, 17.8, 2.1), (s * .25, .5, 1), .55)
        glow(bm, color, [(s * 3.9, 15.0, .95), (s * 3.8, 20.0, .45), (s * 3.1, 24.5, -.2)], .2)
    for y in (13.8, 15.2, 16.6):        # coil ridges on the deck
        box(bm, color, -1.6, 1.6, y, y + .6, 2.0, 3.25 - (y - 13.8) * .12, GREEN)
    port(bm, color, 0, 21.0, 27.2, 1.45, "large")


def citadel(bm, color):
    """Stacked capacitor decks, a forward turret deck and a blind mast with red bands."""
    tier(bm, color, [(2.8, 3.6, -18.0, -3.0), (4.8, 3.6, -18.0, -3.0), (5.6, 3.0, -17.4, -3.6)], c=.3)
    for s in (1, -1):
        trace(bm, color, [(s * 3.1, -16.8), (s * 3.1, -5.0), (s * 2.0, -3.8)], .16)
    for i, z in enumerate((5.4, 6.7)):
        tier(bm, color, [(z, 2.6 - .3 * i, -17.0, -11.4), (z + .9, 2.6 - .3 * i, -17.0, -11.4)], GREEN, c=.5)
    tier(bm, color, [(7.2, 1.5, -15.8, -12.8), (10.6, 1.1, -15.4, -13.2)], c=.4)
    tier(bm, color, [(10.4, 2.0, -16.4, -11.8), (11.4, 2.3, -16.6, -11.4), (12.6, 1.6, -16.0, -12.4)], c=.5)
    glow(bm, color, [(-1.7, -11.6, 10.95), (-.9, -11.25, 10.95), (.9, -11.25, 10.95), (1.7, -11.6, 10.95)], .32)
    for s in (1, -1):
        spike(bm, color, (s * 1.0, -14.6, 12.4), (s * 1.4, -16.6, 16.0), .34)
        spike(bm, color, (s * 1.9, -13.6, 11.6), (s * 4.0, -15.6, 13.4), .5, GREEN)
        for y in (-13.0, -15.6):
            pipe(bm, color, [(s * 2.2, y, 6.4), (s * 4.2, y, 6.2), (s * 4.5, y, 4.0), (s * 4.3, y, 2.6)], .5, GREEN)
    barbette(bm, color, 0, -7.2, 7.0, 5.4, "large")


def fin(bm, color):
    """A serrated outrigger: armoured pod with a slit intake, gun port, small turret deck."""
    body(bm, color, [(3.0, 1.4, -1.4, 1.4), (5.0, 2.1, -1.8, 1.8), (13.0, 2.1, -1.8, 1.8), (17.0, 1.2, -1.0, 1.0)], cx=10.8)
    for y in (2.0, 7.4):
        beam(bm, color, (3.8, y - 3.0, 0), (9.6, y + 4.0, 0), .85, GREEN)
    box(bm, color, 12.4, 13.1, 5.8, 10.6, -1.0, 1.0, GREEN)
    for y in (2.6, 3.8, 5.0):
        glow(bm, color, [(13.15, y + 4.0, -.7), (13.15, y + 4.0, .7)], .2)
    blade(bm, color, [(14.0, 9.8, 12.0, 0, .7), (17.5, 10.0, 11.4, 0, .5), (23.0, 10.1, 10.3, 0, .08)], GREEN)
    for y, x in ((6.0, 12.8), (12.2, 12.8), (15.4, 11.7)):
        spike(bm, color, (x - .5, y, 0), (x + 1.8, y - 1.6, .1), .65, GREEN)
    plate(bm, color, [(9.4, 3.6), (12.4, 3.6), (14.0, -.6), (10.0, 1.4)], -.6, .6, GREEN, .4)
    port(bm, color, 11.7, 13.6, 16.6, 1.15, "medium")
    barbette(bm, color, 10.4, 7.6, 2.4, 1.5, "small")
    lens(bm, color, (10.4, 13.3, 1.75), (0, .5, 1), .45)
    glow(bm, color, [(10.4, 9.4, 1.82), (10.4, 12.7, 1.82)], .16)


def engine(bm, color):
    body(bm, color, [(-18.9, 5.6, -3.2, 3.4), (-24.0, 5.0, -2.9, 3.0)], GREEN, c=.5)
    nozzle(bm, color, diamond(1.7, 1.55), 0, 1.3, -23.8, -27.0, .36)
    for s in (1, -1):
        nozzle(bm, color, slit(.55, 1.7), s * 2.9, -.4, -23.8, -26.4, .16)
        nozzle(bm, color, diamond(.95, .95), s * 1.1, -1.6, -23.8, -25.8, .22)
        x = s * 9.0
        body(bm, color, [(-11.0, 1.7, -2.0, 2.2), (-13.0, 2.9, -3.2, 3.4), (-23.0, 2.9, -3.2, 3.4), (-24.4, 2.5, -2.8, 3.0)],
             cx=x, c=.5)
        body(bm, color, [(-18.6, 3.2, -3.5, 3.7), (-16.2, 3.2, -3.5, 3.7)], GREEN, cx=x, c=.5)
        nozzle(bm, color, cross(2.6, .75), x, 0, -24.2, -28.6, .22)
        glow(bm, color, [(x, -22.4, 3.42), (x, -19.0, 3.42)], .22)
        lens(bm, color, (x, -10.9, .2), (0, 1, 0), .6)
        for y in (-13.4, -17.0, -21.0):
            pipe(bm, color, [(s * 4.8, y, 1.6), (s * 5.8, y, 3.6), (s * 7.2, y, 3.0)], .5, RED)
        for y in (-15.0, -21.4):
            spike(bm, color, (s * 11.5, y, 1.0), (s * 13.6, y - 2.0, 1.4), .7, RED)


build("maelstrom_mainframe", {
    "display": "Mainframe", "class_type": "frigate", "role": "striker", "core": "core_civic_large", "scale": 2.4,
    "description": "Maelstrom Syndicate large frigate: capacitor banks on a long spine and a three-point prow. Numbers from assets/blender/shipgen/pirate_maelstrom_mainframe.py.",
    "order": ("hull", "head", "citadel", "engine", "fin"), "pairs": ("fin",),
    "make": {"hull": hull, "head": head, "citadel": citadel, "engine": engine, "fin": fin}, "seat": SEATS,
    "mounts": {"hull": [("hull_full", "large", 0, 5.4, 0, 0), ("hull_full_b", "large", 0, 5.4, 0, 0)],
               "head": [("head_fixed", "large", 0, 27.2, 1.45, 0)],
               "citadel": [("citadel_full", "large", 0, -7.2, 0, 0), ("citadel_full_b", "large", 0, -7.2, 0, 0)],
               "fin": [("fin_{s}_partial", "small", 10.4, 7.6, 0, -30), ("fin_{s}_fixed", "medium", 11.7, 16.6, 1.15, 0)]},
    "arcs": {"hull_full": 270, "citadel_full": 300, "fin_l_partial": 150, "fin_r_partial": 150},
    "parts": {
        "hull": (600, 3100, 12, 36000, {"cargo_volume": 90, "power_capacity": 40},
                 [slot("hull_shield", "shield"), slot("hull_shield_2", "shield"), slot("hull_cargo", "cargo"),
                  slot("hull_utility", "utility")]),
        "head": (240, 900, 5, 12000, {}, [slot("head_sensor", "sensor")]),
        "citadel": (220, 800, 10, 15000, {"power_capacity": 30, "power_regen": 6}, [slot("citadel_utility", "utility", "small")]),
        "engine": (260, 1200, 28, 22000, {"thruster_force": 220000, "max_torque": 16000},
                   [slot("engine_boost", "boost"), slot("engine_utility", "utility", "small")]),
        "fin": (110, 420, 7, 7500, {"thruster_force": 30000, "max_torque": 4000}, [slot("fin_utility", "utility", "small")]),
    },
    "base_stats": {"cargo_volume": 100, "hp": 330, "mass": 1900, "max_speed": 230, "linear_drag": 0.5,
                   "angular_drag": 2.5, "steering_brake": 0.55, "alignment_drag_base": 0.3, "thruster_force": 280000,
                   "torque_thrust_ratio": 0.28, "gyration_radius": 2.2, "max_torque": 36000, "power_capacity": 340,
                   "power_regen": 60},
})

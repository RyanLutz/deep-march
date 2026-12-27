"""Rust Warlords Scrapper (swarm fighter, about 9 m). Builds content/ships/rust_scrapper/ (kit.blend, ship.tres).
    Blender -b --python pirate_rust_scrapper.py
Look: a blunt flat-nosed cab, one big broad wing of bare metal to port, a short rust wing with a tip tank to
starboard, one leaning tail fin, one oil drum engine with a small side pipe."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pirate_rust_common import *

AFT = -2.0


def hull():
    p = Part()
    p.body([(AFT, -1.15, 1.15, -.65, .6), (.2, -1.3, 1.3, -.7, .75), (2.6, -1.05, 1.05, -.65, .55),
            (3.5, -1.05, 1.05, -.6, .4)], painter=lambda s, i: GREEN if s == 2 and i in (0, 1, 8, 9) else None,
           cap1=GREEN)
    p.box(-.7, .7, 3.4, 3.75, -.42, .2, RED)                       # the flat intake: a frame and three slats
    for z in (-.3, -.12, .06):
        p.box(-.55, .55, 3.7, 3.85, z, z + .07, GREEN)
    p.canopy(0, -.3, 2.5, .68, .68, .55)
    p.teeth((-.95, 3.45, -.5), (.95, 3.45, -.5), 3, (0, 1, -.15), .7, .34)
    for s in (-1, 1):
        p.socket(s * 1.32, 2.9, -.3, .3, .2)
    return p


def engine():
    p = Part()
    p.body([(-3.0, -.9, 1.0, -.55, .55), (AFT + .25, -1.15, 1.15, -.65, .6)], col=GREEN)
    p.drum(.28, 0, -2.5, -5.0, .92)
    p.drum(-1.2, -.12, -2.0, -4.1, .38, GREEN, 8, 1)
    p.pipe([(-1.0, -2.0, .4), (-1.0, -2.6, .9), (-1.0, -3.9, .9)], .14, RED, 6, False, GREEN)
    return p


def fin():
    p = Part()
    p.fin((-.35, -.7, -2.2, .5), (-1.05, -2.1, -3.0, 2.3), .2, GREEN)
    p.beam((-.75, -1.55, 1.5), (-1.08, -2.05, 2.35), .26, .3, RED)
    return p


def wing_l():
    p = Part()
    p.slab([(-1.0, .5), (-4.4, -1.3), (-4.6, -2.7), (-3.4, -2.5), (-1.0, -1.7)], -.15, .24, GREEN)
    p.slab([(-1.6, -.3), (-3.5, -1.2), (-3.5, -1.9), (-1.6, -1.45)], -.02, .14, RED)
    p.beam((-4.45, -2.6, -.15), (-4.45, .1, -.15), .22, .22, RED, .1)      # a welded hook blade on the tip
    p.spike((-4.4, -1.5, -.15), (-1, .5, 0), .7, .3)
    return p


def wing_r():
    p = Part()
    p.slab([(1.0, .1), (3.1, -.9), (3.1, -2.1), (1.0, -1.75)], -.15, .26, RED)
    p.pipe([(3.15, -2.5, -.15), (3.15, -.2, -.15)], .36, GREEN, 8, True)
    p.spike((3.15, -.2, -.15), (0, 1, 0), 1.0, .5, RED)
    p.slab([(1.7, -.7), (2.4, -1.0), (2.4, -1.8), (1.7, -1.6)], 0, .14, GREEN)
    return p


build("rust_scrapper", "Scrapper", "swarm fighter built from the kit (hull, engine, tail fin, two wings).",
      "draugr_thrall", [
    ("hull", "hull", None, hull, [("hull_fixed_1", "socket", "small", -1.32, 1.1, -.3, 0),
                                  ("hull_fixed_2", "socket", "small", 1.32, 1.1, -.3, 0)]),
    ("engine", "engine", (0, AFT, 0), engine, []),
    ("fin", "spike", (-.35, -1.4, .55), fin, []),
    ("wing_l", "shield_L", (-1.1, -.7, -.15), wing_l, []),
    ("wing_r", "shield_R", (1.1, -.8, -.15), wing_r, []),
])

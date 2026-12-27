"""Rust Warlords Pursuer (light interceptor, about 14 m). Builds content/ships/rust_pursuer/ (kit.blend, ship.tres).
    Blender -b --python pirate_rust_pursuer.py
Look: a catamaran of junk. A slim cockpit, a very long spiked lance to port that reaches far past the nose, twin
oil drum nacelles of unequal size, one canted tail blade, a starboard vane with a gun stick."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pirate_rust_common import *

AFT = -2.6


def hull():
    p = Part()
    p.body([(AFT, -.75, 1.25, -.55, .65), (.4, -.65, 1.15, -.6, .7), (3.2, -.3, .8, -.45, .25),
            (4.4, -.02, .52, -.3, .02)], painter=lambda s, i: GREEN if s == 2 else None, cap1=GREEN)
    p.canopy(.25, -.2, 2.9, .6, .6, .55)
    p.slab([(-2.2, .2), (-.4, 1.0), (-.4, -2.2), (-2.2, -1.6)], -.1, .26, GREEN)     # the deck out to the lance
    p.beam((-2.1, -.6, .15), (.1, -.6, .45), .24, .24, RED)
    p.teeth((.5, -1.9, .6), (.5, -.4, .65), 3, (.1, -.3, 1), .55, .26)
    tail(p)
    return p


def lance():
    p = Part()
    p.body([(-3.2, -2.75, -1.75, -.5, .4), (1.6, -2.8, -1.7, -.55, .45), (4.0, -2.55, -1.95, -.35, .2)],
           painter=lambda s, i: GREEN if s == 0 and i in (0, 9) else None, cap1=GREEN)
    p.beam((-2.25, 3.8, -.1), (-2.25, 6.6, -.1), .44, .4, RED, .3)
    p.spike((-2.25, 6.6, -.1), (0, 1, 0), 3.6, .7, GREEN, .45)
    for i, y in enumerate((1.0, 2.4, 3.8, 5.2)):
        p.spike((-2.25, y, .3 if i < 2 else .08), (0, .55, 1), .85 - i * .08, .36)
    p.spike((-2.75, 2.2, -.2), (-.5, 1, 0), 1.8, .45, RED)
    p.socket(-2.95, 1.9, -.25, .3, -1.2)
    p.stack(-2.25, -2.3, .4, 1.0, .18)
    return p


def engine():
    p = Part()
    p.body([(-3.3, -.7, 1.4, -.45, .5), (AFT + .25, -.75, 1.25, -.55, .65)], col=GREEN)
    p.drum(1.95, 0, -.3, -4.9, .82)                  # the big nacelle, along the starboard side
    p.loft([[(1.95 + a, y, c) for a, c in round_(r, 10)(0)] for y, r in ((-.5, .86), (.5, .6), (.9, .2))], GREEN)
    p.drum(-.35, .1, -2.9, -4.3, .52, GREEN, 8, 1)
    for y in (-1.4, -3.0):
        p.beam((.8, y, 0), (1.6, y, 0), .4, .5, RED)
    return p


def tail(p):
    p.fin((.6, -.9, -2.5, .55), (1.25, -2.4, -3.2, 2.5), .18, RED)
    p.spike((1.2, -2.6, 2.3), (.3, -.2, 1), .7, .3)


def vane():
    p = Part()
    p.slab([(1.0, -.6), (2.55, -1.0), (5.2, -2.6), (5.2, -3.7), (2.55, -3.0), (1.0, -2.4)], -.05, .24, RED)
    p.slab([(3.2, -1.9), (4.4, -2.6), (4.4, -3.1), (3.2, -2.75)], .08, .14, GREEN)
    p.socket(5.25, -.9, -.05, .28, -3.6)
    p.spike((5.3, -3.2, -.05), (.4, -1, 0), 1.2, .4)
    return p


build("rust_pursuer", "Pursuer", "light interceptor built from the kit (hull, engine, lance, vane).",
      "draugr_skirmisher", [
    ("hull", "hull", None, hull, []),
    ("engine", "engine", (0, AFT, 0), engine, []),
    ("lance", "blade_L", (-2.0, -.5, -.1), lance, [("lance_fixed_l", "socket", "small", -2.95, .8, -.25, 0)]),
    ("vane", "blade_R", (2.7, -2.0, -.05), vane, [("vane_fixed_r", "socket", "small", 5.25, -2.0, -.05, 0)]),
])

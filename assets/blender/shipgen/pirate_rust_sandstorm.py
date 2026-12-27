"""Rust Warlords Sandstorm (scout raider, about 18 m). Builds content/ships/rust_sandstorm/ (kit.blend, ship.tres).
    Blender -b --python pirate_rust_sandstorm.py
Look: a long square-nosed needle. A thin sensor boom far ahead to port with a box head, a huge square side intake
to starboard, two curling exhaust pipes and a square box engine aft, one tall tail fin, one small dorsal turret."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pirate_rust_common import *

AFT, NOSE = -4.4, 3.6


def hull():
    p = Part()
    p.body([(AFT, -1.35, 1.35, -.8, .8), (-1.5, -1.65, 1.65, -.9, .95), (1.5, -1.45, 1.45, -.85, .9),
            (NOSE, -1.05, 1.05, -.7, .6)], painter=lambda s, i: GREEN if s == 1 and i in (0, 1, 8, 9) else None)
    p.canopy(0, -.2, 3.0, .88, .68, .65)
    p.pad(0, -2.2, 1.35, .95, .5)
    for s in (-1, 1):
        p.socket(s * 1.45, 2.2, -.35, .32, -.6)
        p.pipe([(s * 1.55, -3.8, -.55), (s * 1.62, -.4, -.55), (s * 1.3, .5, -.55)], .17, GREEN)
    return p


def prow():
    p = Part()
    p.body([(NOSE - .25, -1.0, 1.0, -.68, .58), (7.0, -.72, .72, -.55, .3), (8.6, -.72, .72, -.55, .22)],
           painter=lambda s, i: GREEN if s == 1 else None, cap1=GREEN)
    for x in (-.4, 0, .4):
        p.box(x - .07, x + .07, 8.5, 8.75, -.4, .08, RED)
    for s in (-1, 1):
        p.beam((s * .62, 6.6, -.45), (s * .95, 10.2, -.45), .16, .16, GREEN, .08)
    p.teeth((0, 4.0, .5), (0, 6.6, .3), 3, (0, .25, 1), .65, .32)
    return p


def stern():
    p = Part()
    p.fin((0, -3.0, -4.6, .7), (.35, -4.7, -5.6, 3.0), .24, GREEN)
    p.beam((.1, -3.8, 1.7), (.36, -4.9, 3.05), .3, .35, RED)
    p.slab([(-1.5, -3.2), (1.5, -3.2), (1.3, -4.6), (-1.3, -4.6)], .82, .2, RED)
    for s in (-1, 1):           # the two curling exhausts
        p.pipe([(s * 1.1, -3.6, .6), (s * 2.0, -4.3, .8), (s * 2.0, -5.3, .5), (s * 2.5, -6.0, 1.1),
                (s * 2.5, -6.7, 1.15)], .28, GREEN if s < 0 else RED, 6, False, GREEN)
    return p


def engine():
    p = Part()
    p.body([(-5.2, -1.15, 1.15, -.7, .65), (AFT + .25, -1.35, 1.35, -.8, .8)], col=GREEN)
    p.box_engine(0, -.05, -4.9, -7.2, 1.05, .72)
    return p


def boom():
    p = Part()
    p.slab([(-3.6, -.9), (-1.4, .3), (-1.4, -1.9), (-3.6, -2.2)], -.1, .3, RED)
    p.body([(-2.6, -3.9, -3.1, -.45, .3), (.4, -3.85, -3.15, -.4, .25)], col=GREEN)
    p.beam((-3.5, .2, -.05), (-3.5, 7.2, -.05), .3, .3, GREEN, .2)
    p.beam((-3.5, 1.8, -.05), (-2.0, -.2, -.05), .16, .16, RED)
    p.box(-4.0, -3.0, 7.0, 8.3, -.45, .4, GREEN)
    p.box(-3.8, -3.2, 8.2, 8.45, -.25, .2, YELLOW)
    for y in (3.0, 5.0):
        p.box(-3.75, -3.25, y, y + .22, -.3, .2, RED)
    p.spike((-3.7, -2.4, .0), (-.4, -1, .25), 1.5, .45)
    return p


def intake():
    p = Part()
    p.body([(-3.6, 1.45, 3.4, -.7, .5), (-1.0, 1.2, 4.3, -.9, .85), (.9, 1.25, 4.2, -.9, .85)],
           painter=lambda s, i: GREEN if s == 1 and i in (0, 1, 2) else None)
    p.box(1.55, 3.9, .75, 1.25, -.8, .75, GREEN)           # the lip, a dark mouth and its slats
    p.box(1.8, 3.65, 1.15, 1.32, -.55, .5, RED)
    for x in (2.2, 2.7, 3.2):
        p.box(x - .09, x + .09, 1.25, 1.42, -.55, .5, GREEN)
    p.slab([(3.9, -1.3), (5.3, -2.5), (5.3, -3.1), (3.7, -2.7)], -.1, .18, RED)
    p.stack(2.4, -2.4, .5, 1.3, .24)
    return p


build("rust_sandstorm", "Sandstorm", "scout raider built from the kit (hull, engine, nose, tail, sensor boom, side intake).",
      "draugr_longship", [
    ("hull", "hull", None, hull, [("hull_fixed_1", "socket", "small", -1.45, 1.2, -.35, 0),
                                  ("hull_fixed_2", "socket", "small", 1.45, 1.2, -.35, 0),
                                  ("hull_partial", "turret", "small", 0, -2.2, 1.35, 0)]),
    ("engine", "engine", (0, AFT, 0), engine, []),
    ("prow", "prow", (0, NOSE, 0), prow, []),
    ("stern", "stern", (0, -3.9, .8), stern, []),
    ("boom", "oars_L", (-1.5, -.8, -.1), boom, []),
    ("intake", "oars_R", (1.45, -1.0, -.1), intake, []),
])

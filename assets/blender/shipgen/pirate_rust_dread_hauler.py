"""Rust Warlords Dread-Hauler (large frigate, about 62 m). Builds content/ships/rust_dread_hauler/ (kit.blend,
ship.tres).
    Blender -b --python pirate_rust_dread_hauler.py
Look: a long narrow ore barge. An offset spiked spur jaw (port jaw reaches far past starboard), an open salvage
deck full of scrap, a refinery tower with tall chimneys and tanks aft to starboard, unequal side outriggers."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pirate_rust_common import *

AFT, BOW = -18.0, 19.0


def hull():
    p = Part()
    p.body([(AFT, -7.2, 7.2, -4.0, 0.2), (BOW, -6.8, 6.8, -4.0, 0.2)], painter=lambda s, i: GREEN if i in (0, 9, 1, 8) else None)
    for x0, x1, top in ((-8.4, -6.8, 2.6), (6.8, 8.2, 1.6)):           # the trough walls, port higher
        p.box(x0, x1, AFT, 10.0, -2.4, top)
        for i in range(7):
            y = -16.0 + 4.0 * i
            s = -1 if x0 < 0 else 1
            out = x0 if s < 0 else x1
            p.box(*sorted((out - s * .3, out + s * .5)), y - .45, y + .45, -2.6, top + .4, GREEN)
            if i % 2:
                p.spike((out, y + 2.0, top - .7), (s, 0, .35), 2.4, 1.2)
    # the raised bow deck with its big turret
    p.body([(9.0, -8.4, 8.2, -3.0, 2.4), (15.0, -7.8, 7.6, -3.0, 2.4), (BOW, -5.6, 5.4, -3.2, 1.8)],
           painter=lambda s, i: GREEN if s == 0 and i in (1, 8) else None)
    for x0, x1 in ((-5.0, -3.0), (2.6, 4.8)):                          # dark steel plates beside the turret
        p.slab([(x0, 9.4), (x1, 9.4), (x1, 14.8), (x0, 14.8)], 2.45, .3, GREEN)
    p.slab([(-3.6, 16.6), (3.2, 16.6), (2.6, 18.6), (-3.0, 18.6)], 2.0, .5, GREEN)
    p.pad(-.3, 13.5, 3.2, 3.1, 2.2)
    for s in (-1, 1):
        p.teeth((s * 6.9, 10.0, 1.4), (s * 5.5, 17.0, 1.2), 4, (s, .2, .5), 2.0, .9)
    # salvage: two heaps on an open floor, girders across
    p.box(-6.0, -2.4, -3.0, 2.6, 0, 2.2, RED, GREEN)
    p.prism([(1.4, 3.2), (5.6, 4.0), (4.8, 8.4), (.8, 7.6)], 0, 1.5, RED)
    p.pipe([(2.4, -3.0, 1.0), (5.0, -1.0, 1.0)], 1.2, RED, 8, True, GREEN)
    for a, b in (((-6.9, -6.0, 2.2), (6.9, -4.6, 1.2)), ((-6.9, 8.6, 2.2), (6.9, 9.0, 1.2))):
        p.beam(a, b, .7, .7, RED)
    # deck crane amidships to port
    p.box(-8.7, -6.5, -1.2, 1.2, 2.3, 4.0, GREEN)
    p.beam((-7.6, 0, 3.8), (-7.6, 0, 8.0), 1.0, 1.0, RED, .7)
    tip = Vector((-1.8, 4.0, 8.4))
    p.beam((-7.6, 0, 7.6), tip, .75, .75, GREEN, .5)
    p.beam((-7.6, 0, 5.0), Vector((-7.6, 0, 7.6)).lerp(tip, .55), .35, .35, RED)
    p.chain(tip, (tip.x, tip.y, 3.6), 0, 1.2)
    p.box(tip.x - .9, tip.x + .9, tip.y - .9, tip.y + .9, 2.4, 3.8, RED)
    p.chain((-8.8, -12.0, .8), (-8.8, -2.0, .8), 2.4, 1.6)
    return p


def head():
    p = Part()
    # port jaw: the long spur
    p.body([(BOW - .6, -5.2, -.6, -3.4, 1.4), (25.0, -5.8, -1.4, -3.2, .8), (29.0, -5.4, -2.4, -2.6, .2)],
           cap1=GREEN, painter=lambda s, i: GREEN if s == 1 and i in (0, 9, 1, 8) else None)
    p.spike((-3.9, 29.0, -1.2), (-.1, 1, 0), 6.0, 2.2, GREEN, 1.2)
    p.teeth((-1.4, 21.0, -.2), (-2.6, 29.0, -.6), 5, (1, .5, .5), 2.2, 1.0)
    p.teeth((-5.4, 20.5, .2), (-5.6, 27.5, -.2), 4, (-1, .5, .6), 2.0, 1.0)
    # starboard jaw: short, with the big gun
    p.body([(BOW - .6, .6, 5.0, -3.4, 1.4), (23.5, 1.4, 4.8, -3.0, .9)], cap1=GREEN)
    p.teeth((1.0, 20.0, -.2), (1.8, 23.4, -.2), 3, (-1, .5, .5), 2.0, .9)
    p.socket(3.0, 25.4, .6, 1.25, 20.0)
    p.box(-1.4, 1.4, BOW - .6, 20.6, -3.0, -.8, RED)
    return p


def citadel():
    p = Part()
    cx, cy = 1.4, -11.5
    p.box(-4.9, 6.9, cy - 6.0, cy + 6.0, -.2, 3.4, RED)
    p.box(-4.9, 6.9, cy - 6.0, cy + 6.0, 3.2, 3.9, GREEN)
    p.box(cx - 2.2, cx + 4.6, cy - 3.6, cy + 4.4, 3.7, 7.2, RED, shrink=.9)
    p.box(cx - 1.8, cx + 4.2, cy - 3.0, cy + 3.8, 7.0, 7.8, GREEN)
    for i in range(3):
        x = cx - 1.0 + 2.2 * i
        p.box(x - .55, x + .55, cy + 3.9, cy + 4.4, 5.0, 6.0, YELLOW)
    p.pad(cx + 1.2, cy + .6, 8.9, 3.1, 7.6)
    # refinery: two tall banded chimneys and two tanks
    for x, y, h, r in ((4.2, cy - 4.4, 17.0, 1.2), (1.0, cy - 4.8, 14.0, .95)):
        octa_ring(p, x, y, [(3.6, r * 1.25), (6.0, r), (h, r * .85), (h, r * 1.15), (h + 1.0, r * 1.15),
                            (h + 1.0, r * .6), (h + .4, r * .55)], 8)
        for z in (8.5, h - 3.0):
            octa_ring(p, x, y, [(z, r * 1.2), (z + .7, r * 1.2)], 8, GREEN)
    for y in (cy - 3.2, cy + 2.4):
        octa_ring(p, -3.0, y, [(3.6, 1.6), (6.6, 1.6), (7.4, .7)], 10, GREEN)
        octa_ring(p, -3.0, y, [(4.8, 1.75), (5.4, 1.75)], 10, RED)
    p.pipe([(-3.0, cy + 2.4, 7.2), (-3.0, cy + 2.4, 8.2), (-3.0, cy - 3.2, 8.2), (-3.0, cy - 3.2, 7.2)], .35, RED)
    p.pipe([(-3.0, cy - 1.0, 8.2), (1.0, cy - 4.8, 8.2)], .35, GREEN)
    return p


def engine():
    p = Part()
    p.body([(AFT - 2.2, -7.2, 7.2, -4.0, 1.4), (AFT + .4, -5.8, 5.8, -4.0, .2)], col=GREEN)
    p.box_engine(-4.0, -1.4, AFT - 1.6, -28.0, 2.7, 2.5)
    p.drum(2.2, -1.2, AFT - 1.6, -26.0, 2.6)
    for dz, y1 in ((.7, -30.0), (-2.6, -27.5)):
        p.drum(6.4, dz, AFT - 1.6, y1, 1.35, GREEN if dz > 0 else RED, 8, 2)
    for x in (-5.2, -2.8):
        p.stack(x, -20.6, 1.0, 5.0, .65)
    return p


def fin_l():
    """Port outrigger: a braced armoured tank with a gun turret and a fixed gun."""
    p = Part()
    p.body([(-8.0, -13.8, -10.4, -2.2, .8), (-1.0, -14.2, -10.2, -2.4, 1.0), (3.0, -13.4, -10.8, -2.0, .6)],
           painter=lambda s, i: GREEN if s == 0 and i in (0, 9, 1, 8) else None, cap1=GREEN)
    for y in (-6.0, .2):
        p.beam((-8.0, y, -1.0), (-11.2, y, -1.0), 1.4, 1.6, GREEN)
    p.beam((-8.0, -6.0, -1.0), (-11.2, .2, -1.0), .7, .7, RED)
    p.pad(-12.2, -1.8, 2.0, 1.3, .6)
    p.socket(-12.2, 5.2, -.6, .75, 2.0)
    p.spike((-14.0, -3.0, -.6), (-1, .2, .2), 2.6, 1.2)
    p.spike((-13.8, -7.0, -.6), (-1, -.3, .2), 2.6, 1.2)
    return p


def fin_r():
    """Starboard outrigger: an open girder sponson with two scrap drums, a turret and a fixed gun."""
    p = Part()
    for x in (10.0, 12.4):
        p.beam((x, -10.0, -.4), (x, 3.0, -.4), .8, .8, GREEN)
    for y in (-9.6, -5.4, -1.2, 2.6):
        p.beam((7.8, y, -.4), (12.6, y, -.4), .7, .7, RED)
    for y in (-8.6, -4.6):
        p.pipe([(9.4, y, .9), (13.2, y, .9)], 1.35, RED, 8, True, GREEN)
    p.box(9.8, 12.8, -1.6, 2.4, -.6, .9, RED)
    p.pad(11.3, .4, 1.9, 1.3, .7)
    p.socket(11.2, 6.4, -.4, .75, 2.2)
    p.chain((12.7, -9.6, -.8), (12.7, 2.6, -.8), 2.0, 1.5)
    return p


build("rust_dread_hauler", "Dread-Hauler",
      "large frigate built from the kit (hull, spur jaw, refinery tower, engines, two outriggers).",
      "draugr_drakkar", [
    ("hull", "hull", None, hull, [("hull_full", "turret", "large", -.3, 13.5, 3.2, 0)]),
    ("head", "head", (0, BOW, 0), head, [("head_fixed", "socket", "large", 3.0, 24.6, .6, 0)]),
    ("citadel", "citadel", (1.4, -11.5, .2), citadel, [("citadel_full", "turret", "large", 2.6, -10.9, 8.9, 0)]),
    ("engine", "engine", (0, AFT, 0), engine, []),
    ("fin_l", "fin_L", (-8.2, -3.0, -1.0), fin_l, [("fin_l_partial", "turret", "small", -12.2, -1.8, 2.0, 90),
                                                   ("fin_l_fixed", "socket", "medium", -12.2, 4.6, -.6, 0)]),
    ("fin_r", "fin_R", (8.0, -3.0, -.4), fin_r, [("fin_r_partial", "turret", "small", 11.3, .4, 1.9, -90),
                                                 ("fin_r_fixed", "socket", "medium", 11.2, 5.8, -.4, 0)]),
])

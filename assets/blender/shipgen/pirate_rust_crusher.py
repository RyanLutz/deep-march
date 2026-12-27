"""Rust Warlords Crusher (heavy boarding raider, about 40 m). Builds content/ships/rust_crusher/ (kit.blend, ship.tres).
    Blender -b --python pirate_rust_crusher.py
Look: a thick banded block with two giant unequal grapple claws (look only; the grapple weapon comes later), an
outrigger crane gantry to port, a tall castle tower aft to starboard, stacked drum engines."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pirate_rust_common import *

AFT, BOW = -13.0, 9.0


def hull():
    p = Part()
    p.body([(AFT, -5.6, 5.6, -2.8, 2.6), (-8.0, -6.0, 6.0, -3.0, 2.8), (6.0, -6.0, 6.0, -3.0, 2.8),
            (BOW, -5.0, 5.0, -2.6, 2.4)])
    for y, hw, col in ((-6.4, 6.55, GREEN), (-1.0, 6.55, RED), (4.6, 6.55, GREEN)):     # thick armour bands
        p.body([(y - 1.5, -hw, hw, -3.2, 3.15), (y + 1.5, -hw, hw, -3.2, 3.15)], col=col,
               painter=(lambda s, i: GREEN if i in (2, 7) else None) if col == RED else None)
        for s in (-1, 1):
            p.spike((s * hw, y, .8), (s, .25, .35), 2.6, 1.2, RED if col == GREEN else GREEN)
    p.pad(0, 1.8, 4.1, 2.2, 2.8)
    for s, y in ((-1, -3.7), (1, -3.7)):
        p.pad(s * 6.6, y, 2.4, 1.2, 1.0)
        p.box(*sorted((s * 5.2, s * 7.0)), y - 1.0, y + 1.0, .2, 1.8, GREEN)
    # outrigger crane gantry to port: a lattice deck, then a leaning crane with its chain and hook
    for y in (-.5, 5.5):
        p.beam((-5.5, y, -1.2), (-12.0, y, -1.2), .7, .7, GREEN)
        p.beam((-5.5, y, 1.6), (-12.0, y, -1.0), .5, .5, RED)
    for x in (-8.0, -10.2, -12.0):
        p.beam((x, -.8, -1.2), (x, 5.8, -1.2), .55, .55, GREEN)
    p.beam((-6.2, -.5, -1.2), (-12.0, 5.5, -1.2), .4, .4, RED)
    p.chain((-12.0, -.5, -1.4), (-12.0, 5.5, -1.4), 1.4, 1.3)
    p.box(-6.6, -3.8, -10.9, -8.3, 2.3, 3.9, GREEN)
    foot, tip = Vector((-5.2, -9.6, 3.6)), Vector((-11.5, -2.0, 9.6))
    for dx in (-.55, .55):
        p.beam(foot + Vector((dx, 0, 0)), tip + Vector((dx * .4, 0, 0)), .5, .5, RED)
    for i in range(1, 6):
        c, k = foot.lerp(tip, i / 6), .55 - .33 * i / 6
        p.beam(c - Vector((k + .2, 0, 0)), c + Vector((k + .2, 0, 0)), .32, .32, GREEN)
    p.beam((-5.2, -10.0, 3.6), (-5.2, -10.0, 7.6), .7, .7, GREEN, .4)
    p.beam((-5.2, -10.0, 7.4), tip, .36, .36, GREEN)
    p.pipe([tip - Vector((.7, 0, 0)), tip + Vector((.7, 0, 0))], .6, GREEN, 6, False)
    hook = Vector((tip.x, tip.y, 4.6))
    p.chain(tip, hook, 0, 1.1)
    p.box(hook.x - .6, hook.x + .6, hook.y - .6, hook.y + .6, 3.5, 4.8, RED)
    p.spike((hook.x, hook.y, 3.6), (0, .5, -1), 1.3, .6)
    p.chain((6.3, -5.0, -.4), (6.3, 3.0, -.4), 2.0, 1.4)
    return p


def prow():
    p = Part()
    p.body([(BOW - .4, -4.8, 4.8, -2.5, 2.2), (12.0, -5.4, 5.4, -2.6, 1.8), (13.0, -4.8, 4.8, -2.4, 1.4)],
           cap1=GREEN, painter=lambda s, i: GREEN if s == 0 and i in (0, 1, 8, 9) else None)
    for i in range(6):                       # the grille bars
        x = -2.5 + i * 1.0
        p.beam((x, 12.4, 1.75), (x, 13.5, 1.0), .42, .42, RED)
        p.beam((x, 13.35, 1.2), (x, 13.35, -1.9), .42, .42, RED)
    p.teeth((-4.4, 13.0, -1.8), (4.4, 13.0, -1.8), 6, (0, 1, .1), 2.0, .8)
    for s in (-1, 1):
        p.socket(s * 4.3, 14.6, .1, .7, 11.6)
    # the claws: a giant one to port, a smaller one to starboard; two jaws each on one wrist
    for s, k in ((-1, 1.0), (1, .68)):
        sh = Vector((s * 5.2, 11.2, -.4))
        el = sh + Vector((s * 3.4, 4.5, .3)) * k
        wr = sh + Vector((s * 1.8, 10.0, 0)) * k
        p.pipe([sh - Vector((s * 1.0, 0, 0)), sh + Vector((s * 1.2, 0, 0))], 1.5 * k, GREEN, 8, True)
        p.beam(sh, el, 1.9 * k, 1.9 * k, RED, 1.6 * k)
        p.beam(el, wr, 1.6 * k, 1.6 * k, GREEN, 1.3 * k)
        for q, r in ((el, 1.3), (wr, 1.2)):
            p.pipe([q - UP * 1.3 * k, q + UP * 1.3 * k], r * k, RED, 8, False)
        for d in (-1, 1):
            p.claw([wr, wr + Vector((d * 2.6, 2.4, 0)) * k, wr + Vector((d * 2.5, 5.0, -.2)) * k,
                    wr + Vector((d * .4, 7.2, -.6)) * k], 1.3 * k)
    return p


def bridge():
    p = Part()
    cx, cy = 1.8, -8.6
    p.box(cx - 3.6, cx + 3.6, cy - 3.6, cy + 3.6, 2.4, 4.8, RED, shrink=.9)
    p.box(cx - 2.4, cx + 2.4, cy - 2.4, cy + 2.4, 4.6, 9.4, RED, shrink=.86)
    p.box(cx - 3.2, cx + 3.2, cy - 3.2, cy + 3.2, 9.2, 10.9, GREEN)
    for d in (-1.2, 0, 1.2):
        p.box(cx + d - .4, cx + d + .4, cy + 3.05, cy + 3.35, 9.7, 10.4, YELLOW)
        p.box(cx + d - .3, cx + d + .3, cy + 2.1, cy + 2.5, 5.4, 8.2, GREEN)
        for s in (-1, 1):
            p.box(*sorted((cx + s * 3.05, cx + s * 3.35)), cy + d - .4, cy + d + .4, 9.7, 10.4, YELLOW)
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.spike((cx + sx * 2.9, cy + sy * 2.9, 10.8), (sx * .2, sy * .2, 1), 2.2, .8)
    p.pad(cx, cy, 11.7, 3.0, 10.7)
    p.beam((cx - 2.9, cy - 3.0, 10.6), (cx - 2.9, cy - 3.0, 15.0), .35, .35, GREEN, .15)
    p.stack(cx + 3.6, cy - 2.2, 4.3, 5.0, .6)
    return p


def engine():
    p = Part()
    p.body([(AFT - 1.4, -6.6, 6.6, -3.0, 2.8), (AFT + .4, -5.6, 5.6, -2.8, 2.6)], col=GREEN)
    # stacked drums: two to port, two smaller to starboard, one box between
    for x, z, r, y1 in ((-4.6, 1.3, 1.85, -20.0), (-4.3, -1.9, 1.5, -18.4), (4.7, 1.2, 1.6, -18.0),
                        (4.4, -1.8, 1.3, -20.4)):
        p.drum(x, z, AFT - .8, y1, r)
    p.box_engine(0, -.5, AFT - .8, -17.4, 2.0, 1.6)
    for x in (-1.4, 1.4):
        p.pipe([(x, -14.0, 2.4), (x, -14.8, 4.2), (x, -17.2, 4.6), (x, -18.2, 4.6)], .7, RED, 8, True, GREEN)
    return p


build("rust_crusher", "Crusher", "heavy boarding raider built from the kit (hull, claw prow, tower, engines).",
      "draugr_jarl", [
    ("hull", "hull", None, hull, [("hull_full", "turret", "medium", 0, 1.8, 4.1, 0),
                                  ("hull_partial_1", "turret", "small", -6.6, -3.7, 2.4, 90),
                                  ("hull_partial_2", "turret", "small", 6.6, -3.7, 2.4, -90)]),
    ("prow", "prow", (0, BOW, 0), prow, [("prow_fixed_1", "socket", "medium", -4.3, 14.0, .1, 0),
                                         ("prow_fixed_2", "socket", "medium", 4.3, 14.0, .1, 0)]),
    ("bridge", "bridge", (1.8, -8.6, 2.6), bridge, [("bridge_full", "turret", "large", 1.8, -8.6, 11.7, 0)]),
    ("engine", "engine", (0, AFT, 0), engine, []),
])

"""Draugr Raiders Drakkar (pirate large frigate). Builds content/ships/draugr_drakkar/kit.blend from nothing and
writes ship.tres. Safe to run again. Draugr helpers and turrets come from pirate_draugr_jarl.py.
    Blender -b --python pirate_draugr_drakkar.py
Slots: hull, head (dragon bow), citadel, engine, fin_l/r. One shape and tier (A01).
Silhouette: a long serpent of overlapping segments with swept dragon ribs and shield rows, a horned dragon head.
Extra closed shells set into a body (audit exceptions): ribs, shields, crest blades, horns, frills, teeth, lower jaw,
radiator blades, barbettes, nozzle drums, gun ports.
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pirate_draugr_ports import port, oar_bank
from pirate_draugr_jarl import (kit, RED, GREEN, YELLOW, loft, recess, tube, octo, deck_octo, gunport, disc,
                                knot, barbette, blade, section)

SEGMENTS = (-20, -15, -10, -5, 0, 5, 10, 15)


def ring(y, k, t):
    """Hull section at y, width factor k, deck height t."""
    return section(y, 2.9 * k, 4.2 * k, t, -1.5 * k, -3.0 * k)


def hull(bm, color):
    rings = [ring(-20, .95, 2.7)]
    for i, (a, b) in enumerate(zip(SEGMENTS, SEGMENTS[1:])):
        fore = 1.0 - max(0, i - 4) * .09   # the serpent narrows to its neck
        rings += [ring(a + .5, 1.12 * fore, 3.2), ring(a + 3.6, 1.0 * fore, 2.9), ring(b, .66 * fore, 2.3)]
    loft(bm, color, rings, RED, lambda s, i: GREEN if i == 7 and s % 3 != 0 else None)
    for i, a in enumerate(SEGMENTS[:-1]):
        k = 1.0 - max(0, i - 4) * .09
        for s in (1, -1):
            disc(bm, color, (s * 3.6 * k, a + 2.3, 2.35), (s * 1.3, 0, 1.6), 1.8 * k)
            # dragon rib: out of the shoulder, swept aft and down
            tube(bm, color, [(s * x * k, y, z) for x, y, z in
                             ((3.4, a + 1.0, 1.5), (7.0, a + .2, 1.3), (8.4, a - 1.8, -.2), (7.2, a - 3.8, -1.6))],
                 [.8, .68, .48, .12], 4, GREEN)
    # dorsal crest: one swept blade per segment, left out where a turret stands
    for y in (-9.6, -4.6, -.6, 9.4):
        blade(bm, color, (0, y + 2.6, 2.5), (0, y, 2.5), (0, y - 1.4, 4.9), .3, RED)
    barbette(bm, color, 0, 5.6, 4.4, "large", 1.7)


def head(bm, color):
    """Origin on the hull bow. Neck, horned skull, long snout, open lower jaw with the fixed gun between the jaws."""
    def sec(y, w, lo, hi):
        return [(w * .55, y, hi), (w, y, hi - (hi - lo) * .45), (w, y, lo + .25), (w * .6, y, lo),
                (-w * .6, y, lo), (-w, y, lo + .25), (-w, y, hi - (hi - lo) * .45), (-w * .55, y, hi)]
    skull, _ = loft(bm, color, [sec(*r) for r in (
        (-.4, 2.9, -2.2, 2.5), (2.6, 2.3, -1.8, 2.7), (4.6, 4.6, -1.4, 3.3), (7.0, 4.2, .5, 3.6),
        (8.8, 2.3, .7, 2.4), (12.2, 1.6, .7, 1.8), (13.6, 2.1, .7, 2.2), (15.2, .9, .8, 1.4))], RED,
        lambda s, i: GREEN if (i == 7 and s not in (3,)) or (i in (0, 6) and s == 2) else None)
    bm.normal_update()
    recess(bm, color, [skull[3, 0], skull[3, 6]], .3, .25, YELLOW, GREEN)          # eyes
    loft(bm, color, [sec(*r) for r in ((3.4, 3.2, -2.6, -.9), (7.0, 2.4, -3.0, -1.7), (11.6, 1.4, -2.7, -1.7),
                                        (13.2, .7, -2.2, -1.6))], RED, lambda s, i: GREEN if i == 7 else None)
    for s in (1, -1):
        for y, w in ((9.2, 1.9), (10.6, 1.65), (12.0, 1.45)):   # teeth
            tube(bm, color, [(s * w, y, 1.0), (s * (w + .3), y + .2, -.7)], [.3, .04], 4, GREEN)
        tube(bm, color, [(s * 2.8, 6.4, 2.9), (s * 5.2, 3.6, 4.2), (s * 6.8, .2, 4.4), (s * 6.6, -2.4, 3.8)],
             [1.0, .75, .45, .05], 5, GREEN)                                       # horns
        for y, out in ((5.0, 3.0),):                                               # frill
            blade(bm, color, (s * 3.9, y, .9), (s * 3.9, y - 1.6, .9), (s * (4.4 + out), y - 3.4, 1.3))
    gunport(bm, color, 0, 12.6, -.5, 1.0, 3.0)


def citadel(bm, color):
    """Origin on the aft deck. A two-step tower with a lit slit, shields round it, the large turret on the roof."""
    seg, _ = loft(bm, color, [deck_octo(-.8, 3.9, -5.0, 4.6, 1.8), deck_octo(1.1, 3.6, -4.6, 4.0, 1.7),
                              deck_octo(1.7, 2.7, -3.6, 2.6, 1.1), deck_octo(3.0, 2.7, -3.6, 2.6, 1.1),
                              deck_octo(3.5, 3.4, -3.9, 3.4, 1.3), deck_octo(4.3, 3.0, -3.5, 3.0, 1.2)], RED,
                  lambda s, i: GREEN if s in (0, 4) else None)
    recess(bm, color, [seg[2, k] for k in (0, 1, 2, 3, 4)], .16, .3, YELLOW, RED)
    for s in (1, -1):
        for y in (-2.8, .2, 3.0):
            disc(bm, color, (s * 3.75, y, .4), (s, 0, .5), 1.05)
        blade(bm, color, (s * 2.2, -3.0, 3.0), (s * 2.2, -4.6, 3.0), (s * 4.4, -7.2, 6.0))
    barbette(bm, color, 0, -.2, 5.0, "large", .9)


def engine(bm, color):
    """Origin on the hull stern. The tail block: a vertical pair of tall oval ports, a row of oar ports along each
    flank, radiator blade arrays and a flat tail fluke."""
    front = [(x, 0, z) for x, _, z in ring(-20, .95, 2.7)]
    loft(bm, color, [front, [(x * 1.2, -1.4, z * 1.05) for x, _, z in front],
                     [(x * 1.2, -5.0, z * 1.05) for x, _, z in front],
                     [(x * .7, -6.6, z * .8) for x, _, z in front]], RED,
         lambda s, i: GREEN if i == 7 and s == 1 else None)
    for z, end in ((.95, 9.8), (-2.0, 11.4)):
        port(bm, color, "oval", 0, z, -5.0, -end, 1.3, 1.3)
    oar_bank(bm, color, 1.5, (2.55, 3.85, 5.15), (-9.4, -8.2, -7.0), -.5, .52, -4.6, .9)
    for s in (1, -1):
        for y in (-1.4, -4.0):   # short radiator blades
            blade(bm, color, (s * 5.4, y, .4), (s * 5.4, y - 1.8, .4), (s * 8.4, y - 2.8, 1.8))
    blade(bm, color, (0, -3.4, 2.4), (0, -6.2, 2.0), (0, -9.4, 5.6), .35, GREEN)


def fin(bm, color):
    """Right side; origin on the hull side. A swept shield-hung sponson: gun in the nose, small turret on top."""
    def sec(y, x1, z0, z1):
        return [(x, y, z) for x, z in ((-1.2, z0), (-1.2, z1), (x1 * .55, z1), (x1, z1 - .7), (x1, z0 + .3), (x1 * .7, z0))]
    seg, _ = loft(bm, color, [sec(*r) for r in ((-6.0, 2.2, -1.2, .8), (-3.4, 5.4, -1.5, 1.4), (1.4, 3.8, -1.5, 1.4),
                                                 (4.6, 2.6, -1.2, .9))], RED, lambda s, i: GREEN if i == 1 and s != 1 else None)
    disc(bm, color, (3.9, .6, .9), (.5, 0, 1), 1.1)
    gunport(bm, color, 1.5, 7.0, -.3, .9, 2.0)
    barbette(bm, color, 2.0, -2.8, 2.3, "small", 1.0)


DRAKKAR = {
    "class_id": "draugr_drakkar", "name": "Drakkar", "class_type": "frigate", "core_size": "large",
    "core": "core_civic_large", "fit_power": 240, "boom": 2.4,
    "description": "Draugr Raiders large frigate: a long dragon-ribbed serpent hull hung with round shields, a horned dragon head at the bow. Numbers from assets/blender/shipgen/pirate_draugr_drakkar.py.",
    "builders": {"hull": hull, "head": head, "citadel": citadel, "engine": engine, "fin": fin},
    "pairs": ("fin",),
    "seat": {"head": (0, 15.0, 0), "citadel": (0, -14.4, 3.0), "engine": (0, -20.0, 0), "fin": (4.1, -1.4, -.2)},
    "mounts": {   # id, kind, size, x, y, z, yaw, arc
        "hull": [("hull_full", "turret", "large", 0, 5.6, 4.4, 0, 270)],
        "head": [("head_fixed", "socket", "large", 0, 12.5, -.5, 0, 0)],
        "citadel": [("citadel_full", "turret", "large", 0, -.2, 5.0, 180, 300)],
        "fin": [("fin_{s}_partial", "turret", "small", 2.0, -2.8, 2.3, -90, 150),
                ("fin_{s}_fixed", "socket", "medium", 1.5, 6.9, -.3, 0, 0)],
    },
    "parts": {   # hp, mass, power, price, stats, module slots; pairs: one side, the price is for the pair
        "hull": (600, 3100, 12, 36000, {"cargo_volume": 90, "power_capacity": 40},
                 [("hull_shield", "shield", "medium"), ("hull_shield_2", "shield", "medium"),
                  ("hull_cargo", "cargo", "medium"), ("hull_utility", "utility", "medium")]),
        "head": (240, 900, 5, 12000, {}, [("head_sensor", "sensor", "medium")]),
        "citadel": (220, 800, 10, 15000, {"power_capacity": 30, "power_regen": 6},
                    [("citadel_utility", "utility", "small")]),
        "engine": (260, 1200, 28, 22000, {"thruster_force": 220000, "max_torque": 16000},
                   [("engine_boost", "boost", "medium"), ("engine_utility", "utility", "small")]),
        "fin": (110, 420, 7, 15000, {"thruster_force": 30000, "max_torque": 4000},
                [("fin_utility", "utility", "small")]),
    },
    "base_stats": {"cargo_volume": 100, "hp": 330, "mass": 1900, "max_speed": 230, "linear_drag": 0.5, "angular_drag": 2.5,
                   "steering_brake": 0.55, "alignment_drag_base": 0.3, "thruster_force": 280000,
                   "torque_thrust_ratio": 0.28, "gyration_radius": 2.2, "max_torque": 36000, "power_capacity": 340,
                   "power_regen": 60},
}

kit.build(DRAKKAR)

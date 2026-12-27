"""Steppe Horde Khanate (pirate large frigate). Builds content/ships/steppe_khanate/kit.blend from nothing and writes
ship.tres. Safe to run again. Mesh helpers, turrets and the writer come from pirate_steppe_warlord.py.
    Blender -b --python pirate_steppe_khanate.py
Slots: hull, citadel, engine, jaw (the bow spear), flank_l/r (swept shoulder sponsons). One shape and tier (A01).
Silhouette: long lance with a spiked dorsal spine, one long spear ram at the bow, two swept lamellar shoulders, twin
armoured drive nacelles.
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pirate_steppe_warlord import (RED, GREEN, YELLOW, ARMOUR, loft, recess, tube, octo, deck_octo, section,
                                   lamellar, bracing, spike, barbette, gunport, build)
from pirate_steppe_nozzles import port, ring, slits

# (y, deck half width, half beam, deck z, side bottom z, keel z)
HULL = [(-16, 3.4, 7.6, 3.4, -2.0, -3.6), (-7, 3.8, 8.6, 3.8, -2.2, -4.2), (2, 3.6, 8.2, 3.7, -2.2, -4.0),
        (11, 2.6, 6.2, 3.1, -2.0, -3.4), (19, 1.3, 3.3, 2.0, -1.6, -2.4)]
STRIPS = (-16, -12, -8, -4, 0, 3.8, 7.6, 11.4, 15.2, 19)
NACELLE = [(-11, 1.6, 3.3, 3.0, -2.2, -2.8), (-4, 1.8, 3.6, 3.3, -2.4, -3.0), (0, 1.4, 3.0, 2.6, -2.0, -2.6)]
# shoulder sponson, centred on its own x = 0
FLANK = [(-10, 2.2, 4.4, 1.5, -1.2, -1.9), (-5, 2.0, 4.8, 1.9, -1.4, -2.3), (2, 1.3, 3.2, 1.7, -1.3, -2.0),
         (9, .5, 1.3, .9, -.9, -1.3)]
FLANK_X = 3.6


def hull(bm, color):
    seg = lamellar(bm, color, HULL, STRIPS, .6, 1.1, bare=(3, 4, 5))
    recess(bm, color, [seg[s, i] for s in range(9) for i in (4, 8)], .25, .45, RED)
    bracing(bm, color, HULL, [-15.5 + i * 2.6 for i in range(14)])
    # dorsal spine: a raised grey keel carrying the spikes, broken by the fore turret
    for y0, y1, n in ((-2.6, 1.2, 1), (8.6, 17.4, 3)):
        z = lambda y: 3.8 - max(0, y - 2) * .105
        loft(bm, color, [[(x, y, z(y) + h) for x, h in ((-.7, -.3), (-.3, .5), (.3, .5), (.7, -.3))] for y in (y0, y1)], RED)
        for i in range(n):
            y = y0 + .9 + i * (y1 - y0 - 1.4) / max(n - 1, 1)
            for x in (-1, 1):     # paired and splayed, so the crest reads from above
                spike(bm, color, (x * .3, y, z(y) + .3), (x * 1.9, y - 1.3, z(y) + 2.9 - i * .14), .55)
    # deck-edge conduits, either side of the spine
    for s in (1, -1):
        tube(bm, color, [(s * x, y, zz) for x, y, zz in ((3.3, -8, 3.95), (3.2, 2, 3.9), (2.3, 11, 3.3), (1.2, 18.6, 2.2))],
             .3, 6)
    barbette(bm, color, 0, 5.0, 5.2, "large", 2.1)      # high enough for the barrels to clear the spine spikes


def citadel(bm, color):
    """Origin on the aft deck: two-step tower with a slit window band, horned roof, small turret wings, banner mast."""
    seg, _ = loft(bm, color, [deck_octo(-.8, 5.4, -6.0, 5.2, 2.0), deck_octo(1.2, 5.0, -5.6, 4.6, 1.9),
                              deck_octo(1.9, 3.2, -4.4, 2.8, 1.2), deck_octo(3.6, 3.0, -4.2, 2.5, 1.2),
                              deck_octo(4.1, 3.9, -4.4, 3.7, 1.4), deck_octo(5.2, 3.9, -4.4, 3.9, 1.4),
                              deck_octo(6.6, 3.2, -3.8, 3.0, 1.2)], RED, lambda s, i: GREEN if s in (1, 5) else None)
    recess(bm, color, [seg[4, k] for k in (0, 1, 2, 3, 4)], .16, .35, YELLOW, RED)
    recess(bm, color, [seg[0, k] for k in (1, 2, 3)], .4, .3, RED, GREEN)
    for s in (1, -1):
        spike(bm, color, (s * 3.3, 2.0, 5.0), (s * 5.2, 4.6, 7.4), .55)
        tube(bm, color, [(s * 2.6, -3.0, 3.0), (s * 3.9, -5.6, 3.3), (s * 3.8, -7.4, 1.6), (s * 3.2, -8.2, -.3)], .4, 6, GREEN)
        barbette(bm, color, s * 3.9, 3.0, 2.6, "small", 1.8)
    loft(bm, color, [deck_octo(z, 1.6, -5.8, -3.6, .6) for z in (1.0, 6.0)], RED)      # aft mast house
    for x, h in ((.8, 12.0), (-.8, 10.4)):
        tube(bm, color, [(x, -4.8, 5.8), (x, -7.6, h)], [.2, .09], 4)
    barbette(bm, color, 0, -.4, 7.3, "medium", .9)


def engine(bm, color):
    """Origin on the hull stern. Short centre block, two armoured nacelles with oversized drives, braced to each other."""
    front = [(x, 0, z) for x, _, z in section(HULL, -16)]
    seg, _ = loft(bm, color, [front, [(x * .95, -2.2, z) for x, _, z in front],
                              [(x * .6, -5.5, z * .8) for x, _, z in front]], RED,
                  lambda s, i: GREEN if s == 1 and i in ARMOUR else None)
    for s in (1, -1):
        start = len(bm.verts)
        lamellar(bm, color, NACELLE, (-11, -7.4, -3.8, 0), .45, .8, bare=(1,))
        bm.verts.ensure_lookup_table()
        for v in bm.verts[start:]:
            v.co.x += s * 6.6
        slits(bm, color, s * 6.9, -.1, -9.0, -18.0, 2.7, 2.7, 3)     # outboard: three stacked slits each
        for y in (-3.2, -7.0):
            tube(bm, color, [(s * 4.2, y, 2.2), (s * 1.2, y - 1.6, 2.4)], .28, 4)
        tube(bm, color, [(s * 3.9, -1.0, 2.8), (s * 3.0, -4.0, 3.6), (s * 1.8, -6.0, 1.6)], .36, 6, GREEN)
    ring(bm, color, 0.0, -.6, -4.0, -11.5, 2.3)                       # centre: one ring
    barbette(bm, color, 0, -4.2, 4.0, "medium", 2.2)


def jaw(bm, color):
    """Origin on the hull bow. A collar, one long spear ram low on the centre line and the long fixed gun above it."""
    loft(bm, color, [octo(-.4, -3.3, 3.3, -2.4, 2.0, 1.1), octo(1.8, -3.9, 3.9, -2.8, 2.3, 1.3),
                     octo(3.0, -3.9, 3.9, -2.8, 2.3, 1.3), octo(5.0, -2.2, 2.2, -2.6, .4, .8)], RED,
         lambda s, i: GREEN if s == 1 else None)

    def blade(y, w, h):     # diamond section, its top stays under the gun barrel
        return [(w, y, -1.75), (0, y, -1.75 + h), (-w, y, -1.75), (0, y, -1.75 - h)]
    loft(bm, color, [blade(*r) for r in ((3.6, 1.3, .85), (9.0, .65, .6), (9.3, 2.3, .65), (11.4, 1.7, .7),
                                          (15.5, .05, .05))], RED, lambda s, i: GREEN if s == 1 else None)
    for y in (5.4, 7.4):          # binding rings on the shaft
        k = (y - 3.6) / 5.4
        loft(bm, color, [blade(yy, 1.55 - .65 * k, 1.0 - .25 * k) for yy in (y, y + .7)], GREEN)
    gunport(bm, color, 0, 8.4, .6, 1.4, 2.0)


def flank(bm, color):
    """Right side; origin on the hull side. A swept lamellar shoulder with a turret on top and a gun in the point."""
    seg = lamellar(bm, color, FLANK, (-10, -6.2, -2.4, 1.4, 5.2, 9), .5, 1.0, bare=(2,))
    recess(bm, color, [seg[s, i] for s in range(4) for i in (4,)], .2, .3, RED)
    for v in bm.verts:
        v.co.x += FLANK_X
    port(bm, color, FLANK_X, -.2, -8.6, -12.6, 1.9, 1.9, 1.15)
    for y in (-6.6, -.6):
        spike(bm, color, (FLANK_X + 4.0, y, -.1), (FLANK_X + 6.4, y - 2.6, .2), .6)
    gunport(bm, color, FLANK_X, 10.6, -.1, .95, 6.0)
    barbette(bm, color, FLANK_X + .2, -3.6, 3.2, "medium", 1.6)


KHANATE = {
    "class_id": "steppe_khanate", "name": "Khanate", "class_type": "frigate", "core_size": "large",
    "core": "core_civic_large", "fit_power": 240, "boom": 2.4,
    "description": "Steppe Horde large frigate built from the kit (hull, citadel, engine, spear ram, swept shoulders). Numbers from assets/blender/shipgen/pirate_steppe_khanate.py.",
    "builders": {"hull": hull, "citadel": citadel, "engine": engine, "jaw": jaw, "flank": flank},
    "pairs": ("flank",),
    "seat": {"citadel": (0, -9.0, 3.7), "engine": (0, -16.0, 0), "jaw": (0, 19.0, 0), "flank": (7.8, -4.0, -.2)},
    "mounts": {   # id, kind, size, x, y, z, yaw, arc
        "hull": [("hull_full", "turret", "large", 0, 5.0, 5.2, 0, 300)],
        "citadel": [("citadel_full", "turret", "medium", 0, -.4, 7.3, 0, 360),
                    ("citadel_partial_1", "turret", "small", 3.9, 3.0, 2.6, -40, 140),
                    ("citadel_partial_2", "turret", "small", -3.9, 3.0, 2.6, 40, 140)],
        "engine": [("engine_partial", "turret", "medium", 0, -4.2, 4.0, 180, 180)],
        "jaw": [("jaw_fixed", "socket", "large", 0, 6.5, .6, 0, 0)],
        "flank": [("flank_{s}_partial", "turret", "medium", FLANK_X + .2, -3.6, 3.2, -90, 150),
                  ("flank_{s}_fixed", "socket", "medium", FLANK_X, 9.9, -.1, 0, 0)],
    },
    "parts": {   # hp, mass, power, price, stats, module slots; pairs: one side, the price is for the pair
        "hull": (550, 2900, 12, 34000, {"cargo_volume": 80, "power_capacity": 40},
                 [("hull_shield", "shield", "medium"), ("hull_shield_2", "shield", "medium"),
                  ("hull_cargo", "cargo", "medium"), ("hull_utility", "utility", "medium")]),
        "citadel": (220, 800, 10, 15000, {"power_capacity": 30, "power_regen": 6},
                    [("citadel_sensor", "sensor", "medium"), ("citadel_utility", "utility", "small")]),
        "engine": (260, 1200, 28, 22000, {"thruster_force": 220000, "max_torque": 16000},
                   [("engine_boost", "boost", "medium"), ("engine_utility", "utility", "small")]),
        "jaw": (200, 700, 5, 10000, {}, []),
        "flank": (120, 450, 7, 16000, {"thruster_force": 30000, "max_torque": 4000},
                  [("flank_utility", "utility", "small")]),
    },
    "base_stats": {"cargo_volume": 100, "hp": 300, "mass": 1800, "max_speed": 240, "linear_drag": 0.5, "angular_drag": 2.5,
                   "steering_brake": 0.55, "alignment_drag_base": 0.3, "thruster_force": 280000,
                   "torque_thrust_ratio": 0.28, "gyration_radius": 2.2, "max_torque": 36000, "power_capacity": 340,
                   "power_regen": 60},
}

build(KHANATE)

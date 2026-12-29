"""Part stats of the civic shuttle: writes part_stats in content/ships/civic_shuttle/ship.tres.
The shape letter is the role (kind), the number is the tier. Tune the numbers here, then run: python3 civic_stats.py
Kinds: system-loadout.md §5.
"""
import json, os, re
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sizes import omf_parts

TRES = os.path.dirname(os.path.abspath(__file__)) + "/../../../content/ships/civic_shuttle/ship.tres"
CORE_FIT_POWER, DEFAULT_EXTRAS = 60, 8 + 6      # core_civic_small; shield_standard + pulse_laser


def slot(name, categories):
    return {"id": name, "categories": categories.split()}


SHIELD = slot("hull_shield", "shield")
CARGO = slot("hull_cargo", "cargo")
BOOST = slot("engine_boost", "boost")
SENSOR = slot("cab_sensor", "sensor")
WING = slot("wing_utility", "utility cargo")

# position -> letter: (kind, hp, mass, power, stats, [slots of tier 1, added at tier 2, added at tier 3])
# Wings and nacelles: one side. Module slots are on the left side only.
PARTS = {
    "hull": {
        "A": ("standard", 80, 700, 4, {}, [[SHIELD, CARGO], [slot("hull_utility", "utility")],
                                           [slot("hull_cargo_2", "cargo")]]),
        "B": ("limousine", 90, 780, 4, {"steering_brake": 0.05, "alignment_drag_base": 0.04},
              [[SHIELD, slot("hull_utility", "utility")], [slot("hull_cargo_2", "cargo")],
               [slot("hull_utility_2", "utility")]]),
        "C": ("yacht", 75, 650, 5, {"power_capacity": 30, "power_regen": 4},
              [[SHIELD, slot("hull_utility", "utility")], [slot("hull_sensor", "sensor")],
               [slot("hull_utility_2", "utility")]]),
        "D": ("cargo", 120, 950, 3, {"cargo_volume": 60}, [[SHIELD, CARGO], [slot("hull_cargo_2", "cargo")],
                                                           [slot("hull_cargo_3", "cargo")]]),
    },
    "cab": {
        "A": ("standard", 30, 150, 3, {}, [[SENSOR], [slot("cab_utility", "utility")], []]),
        "B": ("survey", 28, 170, 4, {"power_capacity": 10},
              [[SENSOR], [slot("cab_utility", "utility")], [slot("cab_sensor_2", "sensor")]]),
        "C": ("sport", 22, 110, 3, {"max_speed": 8, "max_torque": 800}, [[SENSOR], [], [slot("cab_utility", "utility")]]),
        "D": ("touring", 35, 190, 3, {"power_regen": 3},
              [[SENSOR, slot("cab_utility", "utility")], [slot("cab_cargo", "cargo")], []]),
    },
    "engine": {
        "A": ("standard", 30, 150, 12, {}, [[BOOST], [], [slot("engine_utility", "utility")]]),
        "B": ("cruiser", 35, 170, 10, {"thruster_force": 4000, "power_regen": 4},
              [[BOOST], [slot("engine_utility", "utility")], []]),
        "C": ("sprint", 30, 210, 13, {"thruster_force": 14000, "max_speed": 25, "max_torque": -1000},
              [[BOOST], [], [slot("engine_boost_2", "boost")]]),
        "D": ("agile", 28, 160, 12, {"thruster_force": 2000, "max_torque": 2500},
              [[BOOST], [], [slot("engine_utility", "utility")]]),
    },
    "wing": {
        "A": ("standard", 20, 80, 2, {}, [[WING], [], []]),
        "B": ("cargo", 30, 140, 1, {"cargo_volume": 15}, [[WING], [slot("wing_cargo", "cargo")], []]),
        "C": ("sport", 16, 55, 2, {"max_torque": 600, "max_speed": 4}, [[WING], [], []]),
        "D": ("utility", 28, 110, 2, {"max_torque": 200},
              [[WING], [slot("wing_utility_2", "utility")], [slot("wing_sensor", "sensor")]]),
    },
    "nacelle": {
        "A": ("standard", 30, 120, 4, {"thruster_force": 8000}, [[], [], [slot("nacelle_utility", "utility")]]),
        "B": ("efficient", 26, 110, 3, {"thruster_force": 6500, "power_regen": 2},
              [[], [slot("nacelle_utility", "utility")], []]),
        "C": ("heavy", 40, 180, 5, {"thruster_force": 13000}, [[], [], [slot("nacelle_utility", "utility")]]),
        "D": ("agile", 28, 130, 4, {"thruster_force": 7000, "max_torque": 1200},
              [[], [], [slot("nacelle_utility", "utility")]]),
    },
}


# Base price of the tier 1 part in credits; a wing or nacelle price is for the pair. Economy may scale it.
PRICE = {
    "hull":    {"A": 2400, "B": 3200, "C": 3600, "D": 3000},
    "cab":     {"A": 900, "B": 1300, "C": 1200, "D": 1400},
    "engine":  {"A": 1500, "B": 1800, "C": 2200, "D": 2000},
    "wing":    {"A": 800, "B": 1000, "C": 1200, "D": 1400},
    "nacelle": {"A": 1200, "B": 1400, "C": 2000, "D": 1800},
}
TIER_PRICE = (1, 1.8, 3)


def entry(part, letter, tier, side):
    kind, hp, mass, power, stats, slots = PARTS[part][letter]
    up = tier - 1
    out = {"kind": kind, "tier": tier, "hp": round(hp * (1 + 0.15 * up)), "mass": round(mass * (1 + 0.05 * up)),
           # a pair draws one more for each tier, the same as a single part
           "power_draw": power + (up * 0.5 if side else up),
           "price": round(PRICE[part][letter] * TIER_PRICE[up] / (2 if side else 1))}
    for name, value in stats.items():      # a higher tier makes the good side of the role stronger
        value = value * (1 + 0.25 * up) if value > 0 else value
        out[name] = round(value, 3) if isinstance(value, float) and value < 1 else round(value)
    found = [s for group in slots[:tier] for s in group]
    if found and side != "R_":
        out["module_slots"] = found
    if part == "hull":
        out["hardpoints"] = {f"turret_hull_{letter}{tier:02d}_1_hp_1": "OMF120"}
    return out


stats, worst = {}, 0
for part, letters in PARTS.items():
    sides = ("L_", "R_") if part in ("wing", "nacelle") else ("",)
    worst += max(sum(entry(part, l, 3, s)["power_draw"] for s in sides) for l in letters)
    for letter in letters:
        for tier in (1, 2, 3):
            for side in sides:
                stats[f"{part}_{side}{letter}{tier:02d}"] = entry(part, letter, tier, side)
# every part mix must still take the default shield and weapon
assert worst + DEFAULT_EXTRAS <= CORE_FIT_POWER, f"power {worst} + {DEFAULT_EXTRAS} > {CORE_FIT_POWER}"

text = open(TRES).read()
text, n = re.subn(r"^part_stats = .*$", lambda m: f"part_stats = {json.dumps(omf_parts(stats))}", text, flags=re.M)
assert n == 1
open(TRES, "w").write(text)
print(f"STATS {len(stats)} entries, highest part power {worst}")

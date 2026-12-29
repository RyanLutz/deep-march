"""Side and reverse thrust of each ship class (system-physics_and_movement.md, Thruster Budget).

Writes reverse_thrust / left_thrust / right_thrust after each thruster_force in ship.tres that
has none yet, so hand-tuned values stay. Run after a shipgen script rewrites a ship.tres:
    python3 assets/blender/shipgen/thrust.py
"""
import glob
import os
import re

ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "..", "content")
# (forward / reverse, forward / each side) by role: the start values, edit the .tres after.
ROLES = {
    (4, 3): "corsair_skiff corsair_cutter draugr_thrall draugr_skirmisher maelstrom_spark "
            "maelstrom_splice rust_scrapper rust_pursuer steppe_scout steppe_outrider "
            "steppe_horde steppe_vanguard",                                      # small, flankers
    (3, 3.5): "maelstrom_gridrunner maelstrom_overclock civic_roadster axum-fighter-1 luminary",
    (4.5, 4): "corsair_sloop corsair_corsair draugr_longship rust_sandstorm steppe_warlord "
              "civic_shuttle civic_grand_tourer",                                # medium
    (6, 5): "corsair_brigantine draugr_berserker draugr_jarl maelstrom_breaker rust_crusher "
            "rust_war_rig",                                                      # charge / ram
    (4.5, 6): "corsair_galleon draugr_drakkar steppe_khanate maelstrom_mainframe "
              "rust_dread_hauler steppe_kagan civic_sovereign civic_liner civic_atlas "
              "accord_frigate corvette_patrol zenith",                           # large
    (5, 7): "corsair_manowar draugr_jormungandr maelstrom_blackwall rust_doomsday",  # capital
}
TABLE = {name: div for div, names in ROLES.items() for name in names.split()}
FORWARD = re.compile(r'"thruster_force": (-?[0-9.]+)(?!, "reverse_thrust")(?![0-9.])')


def fill(path, rev, side):
    s = open(path).read()
    out = FORWARD.sub(lambda m: '%s, "reverse_thrust": %d, "left_thrust": %d, "right_thrust": %d' % (
        m.group(0), round(float(m.group(1)) / rev), round(float(m.group(1)) / side),
        round(float(m.group(1)) / side)), s)
    if out != s:
        open(path, "w").write(out)


if __name__ == "__main__":
    for path in sorted(glob.glob(os.path.join(ROOT, "ships", "*", "ship.tres"))):
        name = os.path.basename(os.path.dirname(path))
        if "thruster_force" not in open(path).read():
            continue
        if name not in TABLE:
            print("no role for", name)
        fill(path, *TABLE.get(name, (4.5, 4)))
    for path in glob.glob(os.path.join(ROOT, "modules", "*", "module.tres")):
        fill(path, 4.5, 4)

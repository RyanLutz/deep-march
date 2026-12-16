"""Skeleton for a faction part kit. Copy it to <faction>_<class>_parts.py and fill in PARTS, NAMES and the builders.
Run:  Blender -b --python <faction>_<class>_parts.py [-- <part>]
Each run writes journal/<PREFIX>_<part>_angle.png and _top.png (a labelled 2 x 2 grey sheet of four variants).
Rules for the look come from factions/<faction>.md. Rules for the part contract are in partkit.py."""
import os, random, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from partkit import box, loft, mount, collar, sheet, SMALL

PREFIX = "template"
JOINT = (0.7, -0.4, 0.4, 0.15)     # the faction's joint face: half width, bottom, top, chamfer
COLLAR = 0.2                       # m the joint face stands out of a part
# 1. The agent proposes 4 to 7 part types for the ship concept. The user approves the split.
PARTS = ("hull", "prow")
# 2. Four named variants per part. The user picks by id (A01 A02 B01 B02, read left to right, top to bottom).
NAMES = dict(hull=("slab", "can", "wedge", "frame"), prow=("ram", "spike", "horn", "grate"))


def hull(i, rng):
    """Return (parts, length). Hull parts end in a joint face (collar) where a neighbour attaches."""
    L = 2.0 + 0.3 * i
    out = [(loft([(0, 0.7, -0.4, 0.4, 0.15), (L, 0.7, -0.4, 0.4, 0.15)]), False), collar(JOINT, L - 0.1, L + COLLAR)]
    out += mount(0, L * 0.5, 0.4, SMALL)             # an empty seat: no weapon, the game maps weapons to hardpoints
    return out, L


def prow(i, rng):
    L = 1.5
    out = [collar(JOINT, -COLLAR, 0.1), (box(0, 0, L, 0.6, -0.3, 0.3, 0.1), False)]
    return out, L


BUILD = dict(hull=hull, prow=prow)
state = dict(i=0, part=PARTS[0])


def params(family, rng):
    p = dict(idx=state["i"], length=0, name=NAMES[state["part"]][state["i"]])
    state["i"] += 1
    return p


def run(part):
    state["i"], state["part"] = 0, part

    def parts(p):
        out, p["length"] = BUILD[part](p["idx"], random.Random(sum(map(ord, part)) + p["idx"] * 13))
        return out

    sheet(f"{PREFIX}_{part}", (("A", "x"), ("B", "x")), params, parts, angle=(-0.55, 0.55, 0.62),
          cell_size=(6.0, 7.0), cols=2, label_size=0.5, label=lambda vid, p: f"{vid}  {p['name']}")


if __name__ == "__main__":
    for part in (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else PARTS):
        run(part)

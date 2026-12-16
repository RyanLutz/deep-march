"""Four pirate Skiffs assembled from the kit: core (fuselage and thruster in one part) + prow + a pod and an outrigger (or two pods).
Run:  Blender -b --python pirate_skiff_ships.py
Writes journal/pirate_skiff_ships_angle.png and _top.png. This is the join test the game will do at system load:
parts meet on the JOINT face (front and rear) and on the round flanges (sides). Grey shape render only."""
import json, os, random, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pirate_skiff_parts as K
import pirate_thrusters as T
from accord_prows import sheet

D = os.path.dirname(os.path.abspath(__file__)) + "/"
THRUSTERS = json.load(open(D + "pirate_thrusters.json"))
# name, fuselage, prow, thruster pick, left side, right side (index into the part's four variants)
SHIPS = (("Skiff 1", 0, 0, "A02", ("pod", 0), ("pod", 0)),
         ("Skiff 2", 1, 1, "B03", ("pod", 2), ("outrigger", 0)),
         ("Skiff 3", 2, 2, "C03", ("pod", 3), ("outrigger", 1)),
         ("Skiff 4", 3, 3, "D01", ("pod", 1), ("outrigger", 2)))


def mirror(part):
    (verts, faces), dark = part
    return ([(-x, y, z) for x, y, z in verts], [f[::-1] for f in faces]), dark


def build(idx):
    name, fi, pi, tid, left, right = SHIPS[idx]
    rng = lambda part, i: random.Random(sum(map(ord, part)) + i * 13)
    fus, L = K.core(fi, rng("core", fi))
    wd = K.state["wd"]
    out = list(fus)
    pr, _ = K.prow(pi, rng("prow", pi))
    out += [K.shift(o, dy=L + 2 * K.COLLAR) for o in pr]
    for s, (part, i) in ((-1, left), (1, right)):
        pieces, size = K.BUILD[part](i, rng(part, i))
        fy = L * 0.45 - (size * 0.3 if part == "pod" else 0.0)       # the pod flange sits at 0.3 of its length
        pieces = [K.shift(o, dx=wd + 0.1, dy=fy) for o in pieces]
        out += [mirror(o) for o in pieces] if s < 0 else pieces
    ys = [v[1] for (verts, _), _d in out for v in verts]
    low = min(ys)
    return [K.shift(o, dy=-low) for o in out], max(ys) - low, name


state = dict(i=0)


def params(family, rng):
    p = dict(family=family, idx=state["i"], length=0, name="")
    state["i"] += 1
    return p


def parts(p):
    out, p["length"], p["name"] = build(p["idx"])
    return out


if __name__ == "__main__":
    sheet("pirate_skiff_ships", (("A", "x"), ("B", "x")), params, parts, angle=(-0.55, 0.55, 0.62),
          cell_size=(9.0, 11.0), cols=2, label_size=0.7, label=lambda vid, p: f"{vid}  {SHIPS[p['idx']][0]}")

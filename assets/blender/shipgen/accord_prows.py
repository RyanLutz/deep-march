"""Variation sheet of Iron Accord prows: flat bevelled armour blocks (point math, no booleans).
Run:  Blender -b --python accord_prows.py
Writes journal/accord_prows_angle.png, accord_prows_top.png and accord_prows.json (the picks, with seeds).
Parts overlap and are not welded: this is a shape sheet, not a kit."""
import json, math, os, random
import bpy, mathutils
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from partkit import loft, box, mount, material, sheet, SMALL, MEDIUM, W, H, D, V  # shared helpers (re-exported)

JOINT = (1.6, -0.85, 0.85, 0.35)   # half width, bottom, top, chamfer: every Accord part joins with this face
COLLAR = 0.3               # m the joint face stands out of a part
FAMILIES = (("A", "block"), ("B", "hammer"), ("C", "wedge"), ("D", "jaws"))






def collar(y0, y1):
    half, lo, hi, c = JOINT
    return loft([(y0, half, lo, hi, c), (y1, half, lo, hi, c)]), False




def params(family, rng):
    p = dict(family=family, length=rng.uniform(5.0, 7.0), width=rng.uniform(2.0, 2.6),
             top=rng.uniform(0.8, 1.2), bottom=rng.uniform(0.9, 1.3), chamfer=rng.uniform(0.3, 0.7),
             nose_w=rng.uniform(0.5, 0.75), nose_h=rng.uniform(0.45, 0.8), shoulder=rng.uniform(0.45, 0.7),
             bridge=rng.choice(("block", "stepped", "tower")), cheeks=rng.random() < 0.6,
             chin=rng.random() < 0.6, plates=rng.randint(1, 3))
    rng.random()                                        # keeps the seeds of the first sheet
    if family == "hammer":
        p.update(width=rng.uniform(1.4, 1.8), head_w=rng.uniform(2.7, 3.5), head_l=rng.uniform(1.4, 2.4))
    if family == "wedge":
        p.update(nose_w=rng.uniform(0.12, 0.3), nose_h=rng.uniform(0.25, 0.45), shoulder=rng.uniform(0.2, 0.4))
    if family == "jaws":
        p.update(jaw_l=rng.uniform(1.8, 2.8), jaw_w=rng.uniform(0.4, 0.55))
    return p


def parts(p):
    """List of (mesh, dark) for one prow. +Y is the nose, the flat aft face sits at y = 0."""
    L, w, t, b, c = p["length"], p["width"], p["top"], p["bottom"], p["chamfer"]
    ys, nw, nh = L * p["shoulder"], w * p["nose_w"], p["nose_h"]
    end = L - p.get("jaw_l", 0.0)                       # jaws: the hull stops short, two jaws go on
    ys = min(ys, end - 0.5)
    out = [(loft([(0, w, -b, t, c), (0.5, w, -b, t, c), (ys, w, -b, t, c),
                  (end, nw, -b * nh, t * nh, c)]), False)]
    if p["family"] == "jaws":
        nw = MEDIUM / 2 + 0.05 + 2 * p["jaw_w"]         # the gap between the jaws holds a medium mount
        out = [(loft([(0, w, -b, t, c), (0.5, w, -b, t, c), (ys, w, -b, t, c),
                      (end, nw, -b * nh, t * nh, c)]), False)]
    out.append(collar(-COLLAR, 0.1))
    front_w = nw
    if p["family"] == "hammer":
        hw, hl = p["head_w"], p["head_l"]
        out.append((loft([(L - hl, hw * 0.8, -b * 0.7, t * 0.7, c), (L - hl * 0.6, hw, -b * 0.8, t * 0.8, c),
                          (L - 0.1, hw, -b * 0.6, t * 0.6, c), (L + 0.4, hw * 0.75, -b * 0.35, t * 0.35, c)]), False))
        front_w, end = hw * 0.75, L + 0.4
    if p["family"] == "jaws":
        jw = p["jaw_w"]
        for s in (-1, 1):
            x = s * (nw - jw)
            verts, faces = loft([(end - 0.4, jw, -b * nh, t * nh, 0.25), (L - 0.6, jw, -b * nh, t * nh, 0.25),
                                 (L, jw * 0.6, -b * nh * 0.6, t * nh * 0.6, 0.2)])
            out.append((([(vx + x, vy, vz) for vx, vy, vz in verts], faces), False))
    # bridge: one to three blocks on the deck, and a dark view slit under the front edge
    y0, y1, bw = 0.6, ys * 0.9, w * 0.55
    tiers = {"block": [(y0, y1, bw, 0.55)], "stepped": [(y0, y1, bw, 0.35), (y0, y1 * 0.7, bw * 0.7, 0.75)],
             "tower": [(y0, y1 * 0.8, bw * 0.8, 0.35), (y0 + 0.2, y0 + 1.3, bw * 0.45, 1.3)]}[p["bridge"]]
    for a0, a1, half, height in tiers:
        out.append((loft([(a0, half, t - 0.1, t + height, 0.15), (a1 - 0.3, half, t - 0.1, t + height, 0.15),
                          (a1 + 0.2, half * 0.8, t - 0.1, t + height * 0.45, 0.1)]), False))
    a0, a1, half, height = tiers[-1]
    out.append((box(0, a1 - 0.25, a1 + 0.08, half * 0.6, t + height * 0.52, t + height * 0.68, 0.02), "glow"))
    if p["cheeks"]:
        for s in (-1, 1):
            out.append((box(s * w, 0.8, ys - 0.2, 0.28, -b * 0.55, t * 0.45, 0.16), False))
    if p["chin"]:
        out.append((loft([(0.8, w * 0.6, -b - 0.5, -b + 0.2, 0.25), (ys, w * 0.6, -b - 0.5, -b + 0.2, 0.25),
                          (end - 0.3, nw * 0.7, -b * nh - 0.25, -b * nh + 0.2, 0.2)]), False))
    # add-on armour plates along the two deck edges
    step = (ys - 0.6) / p["plates"]
    for i in range(p["plates"]):
        for s in (-1, 1):
            out.append((box(s * w * 0.72, 0.6 + i * step, 0.6 + (i + 1) * step - 0.15,
                            w * 0.14, t - 0.05, t + 0.12, 0.05), "accent"))
    # attachment sockets on both sides of the aft end
    for s in (-1, 1):
        out.append((box(s * (w * 0.97), 0.15, 0.75, 0.12, -0.3, 0.3, 0.1), True))
    if p["family"] != "jaws":                           # a second slit across the blunt nose
        out.append((box(0, end - 0.05, end + 0.02, front_w * 0.7, -0.06, 0.06, 0.02), "glow"))
    # hardpoint mounts
    if p["family"] == "block":
        y = ys + (end - ys) * 0.4
        out += mount(0, y, t * (1 - 0.4 * (1 - nh)) + 0.3, MEDIUM)
    if p["family"] == "wedge":
        out += mount(0, ys + 0.9, t + 0.1, MEDIUM)
    if p["family"] == "hammer":
        for side in (-1, 1):
            out += mount(side * (p["head_w"] - 0.8), L - p["head_l"] * 0.45, t * 0.8 + 0.12, SMALL)
    if p["family"] == "jaws":
        out += mount(0, end + 0.55, 0.15, MEDIUM)
    return out






if __name__ == "__main__":
    sheet("accord_prows", FAMILIES, params, parts)

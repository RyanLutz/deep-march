"""Variation sheet of Iron Accord side pods. The starboard pod is shown; port is its mirror.
Run:  Blender -b --python accord_pods.py
Writes journal/accord_pods_angle.png (outer face, seen from behind), accord_pods_top.png and accord_pods.json.
Shape sheet only: overlapping parts, not welded. +Y is forward, x = 0 is the face on the hull, the aft end is y = 0."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from accord_engines import nozzle
from accord_prows import SMALL, MEDIUM, box, loft, mount, sheet

FAMILIES = (("A", "sponson"), ("B", "nacelle"), ("C", "mounts"), ("D", "radiator"))


def params(family, rng):
    p = dict(family=family, length=rng.uniform(3.2, 5.0), width=rng.uniform(1.2, 1.8),
             top=rng.uniform(0.5, 0.75), chamfer=rng.uniform(0.2, 0.45), taper=rng.uniform(0.55, 0.85),
             plates=rng.randint(1, 3), square=rng.random() < 0.5)
    if family == "nacelle":
        p.update(width=rng.uniform(1.1, 1.5), arm=rng.uniform(0.5, 0.9))
    if family == "mounts":
        p.update(heads=rng.choice((1, 2)), width=rng.uniform(1.5, 2.0))
    if family == "radiator":
        p.update(slats=rng.randint(5, 9))
    return p


def parts(p):
    L, w, t, c, k = p["length"], p["width"], p["top"], p["chamfer"], p["taper"]
    fam = p["family"]
    x0 = p.get("arm", 0.0)                              # nacelles stand off the hull on an armoured pylon
    mid, half = x0 + w / 2, w / 2

    def at(mesh, dx):
        verts, faces = mesh
        return [(x + dx, y, z) for x, y, z in verts], faces

    def body(y0, y1, hw, hi, nose):                     # one hull: flat aft, nose tapered by `nose`
        return at(loft([(y0, hw * 0.85, -hi * 0.85, hi * 0.85, c), (y0 + 0.3, hw, -hi, hi, c),
                        (y1 - (y1 - y0) * 0.3, hw, -hi, hi, c), (y1, hw * nose, -hi * nose, hi * nose, c)]), mid), False

    out = [(box(0.075, L / 2 - 0.6, L / 2 + 0.6, 0.075, -0.3, 0.3, 0.05), True)]      # the face on the hull
    if fam == "nacelle":
        out.append(body(0, L, half, t * 1.1, k))
        out.append((box(x0 / 2 + 0.1, L * 0.12, L * 0.78, x0 / 2 + 0.1, -t * 0.85, t * 0.85, 0.15), False))
        out += nozzle(mid, 0, half * 0.75, t * 0.8, 0.7, p["square"])
        for i in range(3):                              # dark intake slats at the nose
            out.append((box(mid, L * 0.55 + i * 0.25, L * 0.55 + 0.12 + i * 0.25, half * 0.6,
                            t * 1.1 - 0.03, t * 1.1 + 0.04, 0.02), True))
    elif fam == "mounts":
        out.append(body(0, L, half, t * 0.8, k * 0.7))
        ys = (L * 0.45,) if p["heads"] == 1 else (L * 0.3, L * 0.68)
        width = MEDIUM if p["heads"] == 1 else SMALL
        for y in ys:
            out += mount(mid + half * 0.15, y, t * 0.8 + 0.18, width)
    else:
        out.append(body(0, L, half, t, k))
    if fam == "sponson":
        out.append((box(mid + half * 0.95, L * 0.15, L * 0.65, 0.2, -t * 0.6, t * 0.5, 0.15), False))
        out += nozzle(mid, 0, half * 0.6, t * 0.6, 0.35, p["square"])
    if fam == "radiator":
        pitch = L * 0.55 / p["slats"]
        for i in range(p["slats"]):
            y = L * 0.12 + i * pitch
            out.append((box(mid + 0.1, y, y + pitch * 0.55, half * 0.75, t - 0.03, t + 0.14, 0.03), i % 2 == 0))
    if fam != "radiator":                               # armour plates on the outer deck edge
        step = L * 0.6 / p["plates"]
        deck = t * (1.1 if fam == "nacelle" else 0.8 if fam == "mounts" else 1.0)
        for i in range(p["plates"]):
            out.append((box(mid + half * 0.68, 0.35 + i * step, 0.35 + (i + 1) * step - 0.15, half * 0.2,
                            deck - 0.05, deck + 0.12, 0.05), "accent"))
    return out


if __name__ == "__main__":
    sheet("accord_pods", FAMILIES, params, parts, angle=(0.55, -0.5, 0.65), cell_size=(5.5, 7.0))

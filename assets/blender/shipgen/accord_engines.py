"""Variation sheet of Iron Accord aft engine blocks. The joint face points forward, the nozzles aft.
Run:  Blender -b --python accord_engines.py
Writes journal/accord_engines_angle.png (seen from behind), accord_engines_top.png and accord_engines.json.
Shape sheet only: overlapping parts, not welded. +Y is forward, the hull starts at y = 0."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from accord_prows import COLLAR, SMALL, box, collar, loft, mount, sheet

FLAT_CUT = 0.25            # part of the block length cut from the plain flat section at the front
FAMILIES = (("A", "quad"), ("B", "twin"), ("C", "heavy"), ("D", "bank"))


def params(family, rng):
    p = dict(family=family, body=rng.uniform(2.6, 3.8), width=rng.uniform(1.8, 2.4),
             top=rng.uniform(0.9, 1.2), chamfer=rng.uniform(0.3, 0.6), nozzle=rng.uniform(0.6, 1.0),
             square=rng.random() < 0.4, deck=rng.choice(("mount", "vents", "vents", "drum")),
             guards=rng.random() < 0.5)
    p["length"] = p["body"] * (1 - FLAT_CUT)              # hull length; details are placed by "body"
    if family == "bank":
        p.update(count=rng.randint(3, 4))
    return p


def nozzle(x, z, rx, rz, depth, square):
    """A flared bell from y = 0 to y = -depth with a dark throat. Octagon, or a squared one."""
    k = 0.3 if square else 0.586                       # chamfer of a regular octagon

    def ring(y0, y1, scale0, scale1, dark):
        verts, faces = loft([(y0, rx * scale0, -rz * scale0, rz * scale0, min(rx, rz) * scale0 * k),
                             (y1, rx * scale1, -rz * scale1, rz * scale1, min(rx, rz) * scale1 * k)])
        return ([(vx + x, vy, vz + z) for vx, vy, vz in verts], faces), dark

    return [ring(-depth * 0.45, 0.1, 0.8, 0.8, False), ring(-depth, -depth * 0.35, 1.0, 0.82, False),
            ring(-depth - 0.03, -depth + 0.05, 0.72, 0.72, "engine")]


def parts(p):
    L, w, t, c, n, sq = p["body"], p["width"], p["top"], p["chamfer"], p["nozzle"], p["square"]
    end = p["length"]
    out = [collar(end - 0.1, end + COLLAR),
           (loft([(0, w * 0.92, -t * 0.92, t * 0.92, c), (0.4, w, -t, t, c), (L * 0.6, w, -t, t, c),
                  (end, w, -t, t, c)]), False)]
    fam = p["family"]
    if fam == "quad":
        r = min(w * 0.45, t * 0.48)
        for x in (-w * 0.5, w * 0.5):
            for z in (-t * 0.5, t * 0.5):
                out += nozzle(x, z, r, r, n, sq)
    elif fam == "twin":
        r = min(w * 0.46, t)
        for x in (-w * 0.5, w * 0.5):
            out += nozzle(x, 0, r, r if not sq else t * 0.75, n * 1.2, sq)
    elif fam == "heavy":
        r = min(w * 0.55, t * 1.1)
        out += nozzle(0, 0, r, r, n * 1.4, sq)
        for s in (-1, 1):
            out += nozzle(s * (w - 0.25), 0, (w - r) * 0.5 + 0.1, t * 0.4, n * 0.8, sq)
    else:
        rx = w * 0.9 / p["count"]
        for i in range(p["count"]):
            out += nozzle(-w * 0.9 + rx * (2 * i + 1), 0, rx * 0.9, t * 0.7, n, True)
    if p["guards"]:                                    # armour fins beside the nozzles
        for s in (-1, 1):
            out.append((box(s * w, -n * 0.9, L * 0.5, 0.18, -t * 0.5, t * 0.5, 0.12), False))
    else:
        for s in (-1, 1):                              # side socket plates
            out.append((box(s * w, L * 0.25, L * 0.65, 0.1, -0.3, 0.3, 0.08), True))
    if p["deck"] == "mount":
        out += mount(0, L * 0.45, t + 0.15, SMALL)
    elif p["deck"] == "vents":
        for i in range(4):
            out.append((box(0, 0.5 + i * 0.35, 0.68 + i * 0.35, w * 0.5, t - 0.02, t + 0.05, 0.02), True))
    else:
        for x in (-w * 0.4, w * 0.4):
            out.append((box(x, 0.35, L * 0.75, 0.38, t - 0.2, t + 0.45, 0.22), False))
    for s in (-1, 1):
        out.append((box(s * w * 0.76, 0.4, L * 0.55, w * 0.13, t - 0.05, t + 0.12, 0.05), "accent"))
    return out


if __name__ == "__main__":
    sheet("accord_engines", FAMILIES, params, parts, angle=(-0.55, -0.55, 0.62))

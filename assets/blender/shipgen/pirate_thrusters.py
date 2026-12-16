"""Variation sheet of pirate Skiff thrusters: blunt, lopsided, mismatched aft blocks (point math, no booleans).
Run:  Blender -b --python pirate_thrusters.py
Writes journal/pirate_thrusters_angle.png (seen from behind), pirate_thrusters_top.png and pirate_thrusters.json.
Nozzles are dark openings only: the game draws the engine glow at the engine points.
Scrap plates are bent strips that wrap an edge of the frame (uneven, as if hammered on).
Pipes are round tubes with cut elbows and clamps that run along the frame.
Shape sheet only: overlapping parts, not welded. +Y is forward, the hull starts at y = 0."""
import os, random, sys
import mathutils
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from partkit import box, loft, sheet, shift, tube, wrap, V, PLATE
import partkit
from accord_engines import nozzle

FAMILIES = (("A", "bell"), ("B", "cluster"), ("C", "boiler"), ("D", "fork"))
JOINT = (0.7, -0.4, 0.4, 0.15)          # Skiff joint face: half width, bottom, top, chamfer
COLLAR = 0.2


def collar(y0, y1):
    return partkit.collar(JOINT, y0, y1)








def params(family, rng):
    p = dict(family=family, body=rng.uniform(1.8, 2.8), width=rng.uniform(0.8, 1.2),
             top=rng.uniform(0.45, 0.7), chamfer=rng.uniform(0.12, 0.3), nozzle=rng.uniform(0.6, 1.1),
             skew=rng.uniform(0.25, 0.5) * rng.choice((-1, 1)), pipes=rng.randint(1, 3),
             plate=rng.random() < 0.6)
    p["length"] = p["body"]
    return p


def pipes(p, rng, wb, tb, s):
    """Pipes along the top that turn down the side of the frame and end at a flange near the nozzles."""
    L, out = p["body"], []
    for i in range(p["pipes"]):
        r = rng.uniform(0.055, 0.1)
        xa = -s * wb * rng.uniform(0.1, 0.55)
        ym = L * rng.uniform(0.25, 0.6)
        xs = -s * (wb + r + 0.03)
        za, zs = tb + r, rng.uniform(-0.1, 0.2) * tb
        route = [(xa, L - 0.05, za), (xa, ym, za), (xs, ym, za), (xs, ym, zs), (xs, 0.15, zs)]
        if p["family"] == "fork":                       # along the crossbar, then back along the long arm
            xa, xs = s * wb * 0.3, -s * wb * 0.85
            za = tb + r
            route = [(xa, L - 0.2, za), (xs, L - 0.2, za), (xs, 0.5, za)]
        out.append(tube(route, r))
        for q in (route[0], route[1]):                  # clamps on the first leg
            at = V(route[0]).lerp(V(route[1]), 0.5 if q is route[1] else 0.15)
            out.append(tube([at - V((0, 0.06, 0)), at + V((0, 0.06, 0))], r * 1.7, sides=8))
        end = V(route[-1])
        out.append(tube([end, end + (end - V(route[-2])).normalized() * 0.08], r * 1.8, sides=8))
    return out


def parts(p):
    L, w, t, c, n, k = p["body"], p["width"], p["top"], p["chamfer"], p["nozzle"], p["skew"]
    s = 1 if k > 0 else -1                              # the heavy side
    q = p.get("nr", 1.0)                                # nozzle radius scale
    rng = random.Random(round(L * 1000 + w * 100))
    end, fam, out = L, p["family"], [collar(L - 0.1, L + COLLAR)]
    if fam == "bell":                                   # one oversized bell, off centre, on a short stub
        out.append((loft([(0, w * 0.8, -t, t, c), (L * 0.5, w, -t, t, c), (end, w * 0.8, -t * 0.8, t * 0.8, c)]), False))
        r = min(w * 0.95, t * 1.5) * q
        out += [shift(o, dx=k * w * 0.4) for o in nozzle(0, 0, r, r, n * 1.4, False)]
        wb, tb = w * 0.9, t
        if p["plate"]:
            out.append(wrap(0, w * 0.95, -t, t, c, L * 0.1, L * 0.8, s, rng))
        out.append(wrap(0, w * 0.95, -t, t, c, L * 0.3, L * 0.9, -s, rng, flip=True, down=0.6))
    elif fam == "cluster":                              # three mismatched nozzles on a bent plate
        wb, tb = w * 1.3, t * 0.7
        out.append((loft([(0, w * 1.25, -t * 0.7, t * 0.7, c), (L * 0.5, w * 1.35, -t * 0.7, t * 0.7, c),
                          (end, w, -t * 0.7, t * 0.7, c)]), False))
        for x, z, r, dy in ((-w * 0.75, -t * 0.2, w * 0.38 * q, 0.0), (w * 0.05, t * 0.25, w * 0.5 * q, -0.3),
                            (w * 0.8, -t * 0.1, w * 0.3 * q, 0.2)):
            out += [shift(o, dy=dy) for o in nozzle(x * s, z, r, r, n, False)]
        out.append(wrap(0, wb, -tb, tb, c, L * 0.05, L * 0.6, s, rng))
        if p["plate"]:
            out.append(wrap(0, wb, -tb, tb, c, L * 0.4, L * 0.95, -s, rng, flip=True))
    elif fam == "boiler":                               # wide flat box with two unequal square vents
        wb, tb = w * 1.3, t * 0.85
        out.append((loft([(0, wb, -tb, tb, c), (end, wb, -tb, tb, c)]), False))
        out += nozzle(-s * w * 0.65, 0, w * 0.42 * q, t * 0.6 * q, n * 1.5, True)
        out += nozzle(s * w * 0.65, 0, w * 0.3 * q, t * 0.5 * q, n * 0.7, True)
        out.append(wrap(0, wb, -tb, tb, c, L * 0.05, L * 0.7, s, rng))
        if p["plate"]:
            out.append(wrap(0, wb, -tb, tb, c, L * 0.3, L * 0.9, -s, rng, flip=True))
    else:                                               # open fork: two arms of different length, nozzle on each
        short = L * 0.55
        wb, tb = w * 1.1, t * 0.7
        out.append((box(0, end - 0.4, end, wb, -tb, tb, c), False))
        for x, y0, r in ((-s * w * 0.85, 0.0, w * 0.4 * q), (s * w * 0.85, short, w * 0.3 * q)):
            out.append((box(x, y0, end - 0.3, 0.24, -t * 0.6, t * 0.6, 0.1), False))
            out += [shift(o, dy=y0) for o in nozzle(x, 0, r, r, n, False)]
        out.append(wrap(0, wb, -tb, tb, c, end - 0.4, end, s, rng, down=0.9))
        out.append(wrap(-s * w * 0.85, 0.24, -t * 0.6, t * 0.6, 0.1, L * 0.25, L * 0.7, -s, rng, down=0.8))
        if p["plate"]:
            out.append(wrap(s * w * 0.85, 0.24, -t * 0.6, t * 0.6, 0.1, short + 0.2, L * 0.75, s, rng, flip=True, down=0.8))
    out += pipes(p, rng, wb, tb, s)
    return out


if __name__ == "__main__":
    sheet("pirate_thrusters", FAMILIES, params, parts, angle=(-0.55, -0.55, 0.62),
          cell_size=(6.0, 7.0), label_size=0.6)

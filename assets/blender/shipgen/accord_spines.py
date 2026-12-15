"""Variation sheet of Iron Accord spine modules (the middle of the hull), with the prows' joint face at both ends.
Run:  Blender -b --python accord_spines.py
Writes journal/accord_spines_angle.png, accord_spines_top.png and accord_spines.json.
Shape sheet only: overlapping parts, not welded. +Y is forward, the aft end sits at y = 0."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from accord_prows import COLLAR, MEDIUM, SMALL, box, collar, loft, mount, sheet

FAMILIES = (("A", "trunk"), ("B", "ribbed"), ("C", "sponson"), ("D", "citadel"))


def params(family, rng):
    p = dict(family=family, length=rng.uniform(4.5, 6.5), width=rng.uniform(2.2, 2.9),
             top=rng.uniform(1.0, 1.4), bottom=rng.uniform(1.15, 1.45), chamfer=rng.uniform(0.3, 0.6),
             deck=rng.choice(("mounts2", "mount1", "pipes")), vents=rng.randint(2, 4), plates=rng.randint(2, 3))
    if family == "ribbed":
        p.update(ribs=rng.randint(3, 4), waist=rng.uniform(0.78, 0.86))
    if family == "sponson":
        p.update(wing=rng.uniform(0.7, 1.3), wing_l=rng.uniform(0.4, 0.65))
    if family == "citadel":
        p.update(tower=rng.uniform(0.6, 1.0), tower_w=rng.uniform(0.5, 0.7))
    return p


def parts(p, fore=None, aft=None):
    """fore / aft: the joint section (half width, z bottom, z top, chamfer) of the neighbour part, or None
    (the sheet). Each end of the spine slopes to it at 45 degrees, so there is no shelf."""
    L, w, t, b, c = p["length"], p["width"], p["top"], p["bottom"], p["chamfer"]
    fam = p["family"]
    out = [(([(x * 0.98, y, z * 0.98) for x, y, z in v], f), d)
           for (v, f), d in (collar(-COLLAR, 0.1), collar(L - 0.1, L + COLLAR))]

    def hull(y0, y1, half, lo, hi, end=0.85):          # one block with short slopes at both ends
        return loft([(y0, half * end, lo * end, hi * end, c), (y0 + 0.35, half, lo, hi, c),
                     (y1 - 0.35, half, lo, hi, c), (y1, half * end, lo * end, hi * end, c)]), False

    full = (w, -b, t, c)
    core = full
    if fam == "ribbed":
        waist = p["waist"]
        core = (w * waist, -b * waist, t * waist, c)
    def slope(end):                                    # length of a taper at 45 degrees on its largest step
        step = max(abs(a - b_) for a, b_ in zip(end[:3], core[:3])) if end else 0.0
        return max(0.15, min(step, L * 0.3))

    Ta, Tf = slope(aft), slope(fore)
    flat = L - Ta - Tf
    stations = ((0.0, aft or full), (Ta, core), (L - Tf, core), (L, fore or full))
    out.append((loft([(y, sw, lo, hi, sc) for y, (sw, lo, hi, sc) in stations]), False))
    if fam == "ribbed":
        pitch = flat / p["ribs"]
        out += [hull(Ta + i * pitch + 0.11, Ta + (i + 1) * pitch - 0.11, w, -b, t, 0.9) for i in range(p["ribs"])]
    if fam == "sponson":                               # wide shoulders with a flat side socket
        half, mid, ext = L * p["wing_l"] / 2, L * 0.5, w + p["wing"]
        out.append(hull(mid - half, mid + half, ext, -b * 0.55, t * 0.55))
        for s in (-1, 1):
            out.append((box(s * ext, mid - half * 0.5, mid + half * 0.5, 0.1, -0.3, 0.3, 0.08), True))
            out += mount(s * (ext - 0.6), mid, t * 0.55 + 0.15, SMALL)
    else:
        for s in (-1, 1):                              # side socket plates
            out.append((box(s * w, L * 0.38, L * 0.62, 0.1, -0.3, 0.3, 0.08), True))
    deck = t
    if fam == "citadel":
        tw, deck = w * p["tower_w"], t + p["tower"]
        out.append((loft([(L * 0.12, tw, t - 0.5, deck, 0.25), (L * 0.7, tw, t - 0.5, deck, 0.25),
                          (L * 0.88, tw * 0.7, t - 0.5, t + 0.15, 0.15)]), False))
        out.append((box(0, L * 0.12, L * 0.2, tw * 0.6, deck - 0.05, deck + 0.25, 0.1), False))
    # deck: empty hardpoint mounts, or pipe runs
    if p["deck"] == "mounts2":
        for y in (L * 0.28, L * 0.64):
            out += mount(0, y, deck + 0.15, SMALL)
    elif p["deck"] == "mount1":
        out += mount(0, L * 0.45, deck + 0.18, MEDIUM)
    else:
        for x in (-0.45, 0.0, 0.45):
            out.append((box(x, max(L * 0.18, Ta), L * 0.68, 0.14, deck - 0.05, deck + 0.24, 0.1), False))
        out.append((box(0, L * 0.68, L * 0.76, 0.75, deck - 0.05, deck + 0.32, 0.1), False))
    # armour plates along both deck edges, vent slats at the aft
    step = flat / p["plates"]
    for i in range(p["plates"]):
        for s in (-1, 1):
            out.append((box(s * w * 0.74, Ta + i * step, Ta + (i + 1) * step - 0.15,
                            w * 0.13, t - 0.05, t + 0.12, 0.05), "accent"))
    for i in range(p["vents"]):
        for s in (-1, 1):
            out.append((box(s * w * 0.38, Ta + 0.1 + i * 0.22, Ta + 0.22 + i * 0.22, w * 0.14, t - 0.02, t + 0.04, 0.02), True))
    return out


if __name__ == "__main__":
    sheet("accord_spines", FAMILIES, params, parts)

"""Variation sheet of Iron Accord turret bodies, with the autocannon's shape so the fit can be judged.
Run:  Blender -b --python accord_turrets.py
Writes journal/accord_turrets_angle.png, accord_turrets_top.png and accord_turrets.json (the picks, with seeds).
One row per hardpoint layout (A 2 small, B 1 medium, C 2 medium, D 3 small), one column per body style.
+Y is the gun direction, z = 0 is the seat top, the turret turns about the origin. The guns are stand-ins for the
weapon models, not turret geometry; no medium weapon model exists yet, so it is the small one scaled by 1.35."""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from accord_prows import box, loft, sheet

STYLES = ("slab", "wedge", "drum", "shield")      # by column
# row: gun size, gun x positions, seat size that carries it
LAYOUTS = {"2S": ("small", (-0.45, 0.45), "medium"), "1M": ("medium", (0.0,), "medium"),
           "2M": ("medium", (-0.62, 0.62), "large"), "3S": ("small", (-0.9, 0.0, 0.9), "large"),
           "1S": ("small", (0.0,), "small")}
FAMILIES = (("A", "2S"), ("B", "1M"), ("C", "2M"), ("D", "3S"), ("E", "1S"))
SEAT_RADIUS = {"small": 0.5, "medium": 0.75, "large": 1.15}
GUN_SCALE = {"small": 1.0, "medium": 1.35}
GUN_Z = 0.55                                 # barrel axis above the seat top (small gun)


def params(family, rng):
    gun, xs, seat = LAYOUTS[family]
    style = STYLES[params.n % 4]
    params.n += 1                             # the sheet asks in order: 01..04 in each row
    g = GUN_SCALE[gun]
    reach = max(xs) + 0.4 * g                 # the housing covers each weapon's back box
    p = dict(family=style, layout=family, gun=gun, xs=xs, seat=seat, half=reach + rng.uniform(0.08, 0.25),
             top=(GUN_Z + 0.4) * g + rng.uniform(0.08, 0.3), back=g * rng.uniform(1.15, 1.45),
             front=g * rng.uniform(0.4, 0.7), chamfer=rng.uniform(0.15, 0.4), base=SEAT_RADIUS[seat],
             cupola=rng.random() < 0.5, rangefinder=rng.random() < 0.4, bustle=rng.random() < 0.45,
             skirts=rng.random() < 0.4, plate=rng.random() < 0.5)
    p["length"] = 3.0 * g - p["back"]         # the sheet centres a part by half its length
    return p


params.n = 0


def label(vid, p):
    n = len(p["xs"])
    return f"{vid}\n{n} x {p['gun']} hardpoint{'s' if n > 1 else ''}\n{p['seat']} seat"


def disc(radius, lo, hi, y=0.0, x=0.0, sides=8):
    ring = [(x + radius * math.cos(a), y + radius * math.sin(a))
            for a in (math.pi / sides + i * 2 * math.pi / sides for i in range(sides))]
    verts = [(vx, vy, z) for z in (lo, hi) for vx, vy in ring]
    faces = [(i, (i + 1) % sides, (i + 1) % sides + sides, i + sides) for i in range(sides)]
    return verts, faces + [tuple(range(sides - 1, -1, -1)), tuple(range(sides, 2 * sides))]


def tube(x, y0, y1, r, z):
    """An octagonal barrel along y."""
    verts, faces = loft([(y0, r, z - r, z + r, r * 0.586), (y1, r, z - r, z + r, r * 0.586)])
    return [(vx + x, vy, vz) for vx, vy, vz in verts], faces


def parts(p, guns=True):
    h, top, back, front, c = p["half"], p["top"], p["back"], p["front"], p["chamfer"]
    fam, lo = p["family"], 0.12
    xs, g = p["xs"], GUN_SCALE[p["gun"]]
    gz = GUN_Z * g
    out = [(disc(p["base"], -0.05, lo + 0.05), False)]            # turret ring
    roof_back, roof_front = -back, front                          # the flat part of the roof, for extras
    if fam == "slab":
        out.append((loft([(-back, h * 0.9, lo, top, c), (-back + 0.25, h, lo, top, c),
                          (front - 0.2, h, lo, top, c), (front, h * 0.88, lo, top * 0.9, c)]), False))
        roof_front = front - 0.2
    elif fam == "wedge":
        out.append((loft([(-back, h, lo, top * 0.82, c), (-back * 0.55, h, lo, top, c), (-0.2, h, lo, top, c),
                          (front + 0.45, h * 0.62, lo, gz + 0.05, c * 0.6)]), False))
        roof_front = -0.2
    elif fam == "drum":
        r = max(h * 1.04, back * 0.85)
        out.append((disc(r, lo, top, -r * 0.25, sides=10), False))
        out.append((disc(r * 0.78, top - 0.02, top + 0.16, -r * 0.3, sides=10), False))
        out.append((loft([(-0.1, h * 0.8, lo, top * 0.92, c), (front + 0.2, h * 0.72, lo, top * 0.82, c)]), False))
        roof_back, roof_front, top = -r, 0.1, top + 0.16
    else:                                                          # gun shield: wide sloped front plate, narrow rear
        inner = max(h - 0.22, max(xs) + 0.4 * g + 0.02)
        out.append((loft([(-back, inner * 0.85, lo, top * 0.9, c), (-back + 0.3, inner, lo, top, c),
                          (0.1, inner, lo, top, c)]), False))
        out.append((loft([(0.0, h + 0.2, lo, top + 0.08, c * 1.4), (front, h + 0.3, lo, top + 0.08, c * 1.4),
                          (front + 0.25, h, lo, top * 0.75, c)]), False))
        h, roof_front = inner, -0.05
    for x in xs:                                                   # mantlet per gun
        half = 0.27 * g
        out.append((box(x, front - 0.1, front + (0.55 if fam == "wedge" else 0.4), half, gz - half, gz + half, 0.1),
                    "accent"))
    out.append((box(0, roof_front - 0.14, roof_front - 0.08, 0.12, top - 0.02, top + 0.03, 0.01), "glow"))
    if p["cupola"]:
        x = h * 0.45
        out.append((disc(0.32, top - 0.02, top + 0.2, roof_back * 0.45, x), False))
        out.append((disc(0.13, top + 0.18, top + 0.24, roof_back * 0.45, x), True))
    if p["rangefinder"]:                                           # optics bar across the rear, ears outside
        y = roof_back * 0.75
        out.append((box(0, y - 0.11, y + 0.11, h + 0.3, top - 0.05, top + 0.14, 0.06), False))
        for s in (-1, 1):
            out.append((box(s * (h + 0.34), y - 0.17, y + 0.17, 0.12, top - 0.12, top + 0.22, 0.08), "accent"))
    if p["bustle"]:                                                # ammunition box on the back
        out.append((box(0, -back - 0.4, -back + 0.15, h * 0.75, 0.3, top * 0.85, 0.12), False))
    if p["skirts"] and fam != "drum":
        for s in (-1, 1):
            out.append((box(s * (h + 0.07), -back * 0.75, front - 0.35, 0.09, lo + 0.05, top * 0.75, 0.05), "accent"))
    if p["plate"]:                                                 # bolted roof plate
        out.append((box(-h * 0.35, roof_back * 0.55, roof_front - 0.2, h * 0.3, top - 0.02, top + 0.07, 0.03), "accent"))
    for x in xs if guns else ():                                  # stand-in for the weapon barrel
        out += [(tube(x, front, 1.55 * g, 0.2 * g, gz), True), (tube(x, 1.5 * g, 3.0 * g, 0.12 * g, gz), True)]
    return out


if __name__ == "__main__":
    sheet("accord_turrets", FAMILIES, params, parts, angle=(-0.6, -0.2, 0.77), cell_size=(6.4, 9.6),
          label=label, label_size=0.55, label_drop=0.37)

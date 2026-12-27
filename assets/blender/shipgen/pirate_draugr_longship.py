"""Draugr Raiders Longship (pirate scout raider, fighter). Builds content/ships/draugr_longship/kit.blend from nothing
and writes ship.tres. Safe to run again.
    Blender -b --python pirate_draugr_longship.py
Slots: hull (boat with its shield rows), engine, prow (upswept dragon stem), stern (curled stern post),
oars_l/r (radiator blades on a coolant header). One shape and tier (A01).
Frame: +Y forward, +Z up, metres. Colours: RED = cold steel (darker blue), GREEN = frost grey-blue.
Extra closed shells set into a body (audit exceptions): round shields, gun ports, radiator blades, nozzle drums.
The ship.tres writer is pirate_steppe_vanguard.build with the Draugr gun house put in. The Draugr helpers
(turret, shield, knot) are shared with pirate_draugr_berserker.py, which imports this file.
"""
import math, os, sys
import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pirate_steppe_vanguard as kit
from pirate_draugr_ports import oar_bank
from pirate_steppe_vanguard import RED, GREEN, drum, gunport, loft, mesh_of, new_bm, slot, tube

# gun houses: half width, barrel axis height (units of half width), mantlet half width, gun model scale
HOUSE = {"small": (.85, .65, .68, 1.0), "medium": (1.7, .62, .65, 1.6)}
FACE = 1.08
# the tuple build() reads: ring radius, barrel height, face y (puts the empty just outside the mantlet), roof, gun scale
kit.GUNS = {s: (h * 1.12, h * z, h * (FACE + .03) + .4 * k + .04, h * 1.3, k) for s, (h, z, _, k) in HOUSE.items()}


# ── Draugr shapes ────────────────────────────────────────────────────────────
def disc(bm, color, centre, normal, r, steps, col=GREEN, mid=RED, n=8, sink=.3):
    """A round boss or shield. steps = (radius factor, height); it starts `sink` inside the surface."""
    nz = Vector(normal).normalized()
    u = nz.orthogonal().normalized()
    w = nz.cross(u)
    rings = [[Vector(centre) + nz * h + (u * math.cos(a) + w * math.sin(a)) * r * k
              for a in (i * math.tau / n for i in range(n))] for k, h in [(1.0, -sink)] + list(steps)]
    loft(bm, color, rings, col, lambda s, i: mid if s >= len(rings) - 3 else None, cap1=col)


def shield(bm, color, at, normal, r, col):
    """Viking round shield: dark or frost face, contrasting field and boss."""
    disc(bm, color, at, normal, r, [(1.0, .16 * r), (.72, .3 * r), (.3, .3 * r), (.16, .62 * r)], col,
         RED if col == GREEN else GREEN)


def band(bm, color, pts, half_w, col=GREEN):
    """A bar along a (y, z, half width, half height) path in a mid plane: stems, crests, posts."""
    rings = []
    for i, (y, z, w, t) in enumerate(pts):
        a, b = Vector(pts[max(i - 1, 0)][:2]), Vector(pts[min(i + 1, len(pts) - 1)][:2])
        d = (b - a).normalized()
        n = Vector((-d.y, d.x)) * t
        rings.append([(sx * w * half_w, (y + k * n.x) * half_w, (z + k * n.y) * half_w)
                      for sx, k in ((1, -1), (1, 1), (-1, 1), (-1, -1))])
    return loft(bm, color, rings, col)


def strand(bm, color, pts, heights, place, width, col):
    """A closed raised band along a closed 2D path. place(u, v, w) -> 3D; w = height over the panel."""
    n, rings = len(pts), []
    for i in range(n):
        t = (Vector(pts[(i + 1) % n]) - Vector(pts[i - 1])).normalized()
        side = Vector((-t.y, t.x)) * width / 2
        p, h = Vector(pts[i]), heights[i]
        rings.append([Vector(place(*(p + side), -.15)), Vector(place(*(p + side * .75), h)),
                      Vector(place(*(p - side * .75), h)), Vector(place(*(p - side), -.15))])
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    faces = [bm.faces.new((a[i], a[(i + 1) % 4], b[(i + 1) % 4], b[i]))
             for a, b in zip(vs, vs[1:] + vs[:1]) for i in range(4)]
    for f in faces:
        for loop in f.loops:
            loop[color] = col
    bmesh.ops.recalc_face_normals(bm, faces=faces)


def knot(bm, color, x, y, z, k, col):
    """Norse knot: a three-lobed strand (over and under) through a ring, flat on a deck at height z. k = scale."""
    n, m = 36, 16
    place = lambda u, v, w: (x + u, y + v, z + w)
    tre = [(k * .62 * (math.sin(t) + 2 * math.sin(2 * t)), k * .62 * (math.cos(t) - 2 * math.cos(2 * t)))
           for t in (i * math.tau / n for i in range(n))]
    strand(bm, color, tre, [k * (.14 + .07 * math.sin(3 * i * math.tau / n)) for i in range(n)], place, .46 * k, col)
    strand(bm, color, [(1.3 * k * math.cos(t), 1.3 * k * math.sin(t)) for t in (i * math.tau / m for i in range(m))],
           [.13 * k] * m, place, .34 * k, col)


def turret_mesh(size, material):
    """Shield-boss gun house: barbette ring, dished round shield dome, mantlet and collar, dragon prow over the gun,
    curled stern post. Front is +Y."""
    h, zc, mw, k = HOUSE[size]
    cr = .55 if size == "small" else .5
    bm, color = new_bm()
    disc(bm, color, (0, 0, 0), (0, 0, 1), h * 1.12, [(1.0, h * .2), (.9, h * .25)], RED, RED)
    st = [(.95, .12), (.97, .52), (.9, .66), (.93, .8), (.72, .84), (.42, 1.02), (.23, 1.02), (.08, 1.28)]
    loft(bm, color, [[(r * h * math.cos(a), r * h * math.sin(a), z * h)
                      for a in (math.pi / 10 + i * math.pi / 5 for i in range(10))] for r, z in st], RED,
         lambda s, i: GREEN if s in (2, 3, 4) else None)
    half = [(.35, mw * .9, .2, 1.0), (.8, mw, .14, 1.04), (FACE, mw, .2, .98)]
    loft(bm, color, [[(x * h, y * h, z * h) for x, z in ((w, z0 + .1), (w, z1 - .16), (w - .16, z1), (-w + .16, z1),
                                                        (-w, z1 - .16), (-w, z0 + .1), (-w + .1, z0), (w - .1, z0))]
                     for y, w, z0, z1 in half], RED)
    st = [(FACE - .2, 1.0), (FACE + .1, 1.0), (FACE + .1, .76), (FACE - .04, .74)]
    loft(bm, color, [[(cr * h * q * math.cos(a), y * h, zc * h + cr * h * q * math.sin(a))
                      for a in (math.pi / 8 + i * math.tau / 8 for i in range(8))] for y, q in st], GREEN)
    band(bm, color, [(.1, 1.1, .1, .1), (.75, 1.14, .09, .11), (1.22, 1.32, .14, .14), (1.55, 1.12, .02, .03)], h)
    band(bm, color, [(-.4, .9, .11, .1), (-.95, .88, .1, .11), (-1.22, 1.3, .07, .09), (-.95, 1.48, .02, .03)], h)
    return mesh_of("turret_" + size, bm, material)


kit.turret_mesh = turret_mesh


# ── hull: a double-ended boat with a light deck and shield rows ──────────────
DECK = .5
# (y, half beam)
HS = [(-4.8, 1.05), (-3.2, 1.55), (-1.0, 1.8), (1.2, 1.75), (3.2, 1.4), (5.0, .8)]


def wide(y):
    for (ya, wa), (yb, wb) in zip(HS, HS[1:]):
        if y <= yb:
            return wa + (wb - wa) * max(0, y - ya) / (yb - ya)
    return HS[-1][1]


def section(y, w):
    """Deck, raised gunwale, flank, round bilge, flat keel."""
    right = [(w - .32, DECK), (w - .24, DECK + .28), (w + .06, DECK + .28), (w + .06, DECK - .2), (.78 * w, -.55),
             (.3 * w, -.95)]
    return [(x, y, z) for x, z in right] + [(-x, y, z) for x, z in right[::-1]]


def hull(bm, color):
    deck = {11}
    loft(bm, color, [section(y, w) for y, w in HS], RED,
         lambda s, i: GREEN if i in deck or i in (3, 7) else None)   # light deck, light lower strake
    # shields: six a side, evenly spaced, leaning out so they read from above
    for n, y in enumerate((-3.3, -2.1, -.9, .3, 1.5, 2.7)):
        for s in (1, -1):
            shield(bm, color, (s * (wide(y) + .06), y, DECK + .02), (s, 0, .75), .56, GREEN if n % 2 == 0 else RED)
    for s in (1, -1):      # flush gun ports on the bow cheeks
        gunport(bm, color, s * .85, 2.8, 5.0, -.1, "small")
    knot(bm, color, 0, 2.55, DECK, .5, RED)


# ── prow: the upswept stem and dragon head (origin on the hull bow face) ─────
def prow(bm, color):
    front = section(-.1, .8)
    # the boat's lines run on into the stem: same section, pinched and lifted
    mid = [(x * .55, 1.3, z * .7 + .25) for x, _, z in front]
    end = [(x * .28, 2.1, z * .5 + .7) for x, _, z in front]
    loft(bm, color, [front, mid, end], RED, lambda s, i: GREEN if i in (3, 7, 11) else None)
    band(bm, color, [(1.6, .5, .26, .4), (2.4, 1.1, .22, .36), (2.7, 2.0, .2, .3), (2.7, 2.6, .26, .34),
                     (3.1, 3.0, .4, .46), (3.75, 3.1, .3, .34), (4.55, 3.0, .16, .14), (4.85, 3.25, .06, .06)],
         1.0, GREEN)                                                    # neck, skull, upper jaw with curled nose
    band(bm, color, [(2.85, 2.6, .24, .2), (3.6, 2.3, .18, .13), (4.3, 2.25, .06, .06)], 1.0, RED)   # open lower jaw
    for s in (1, -1):      # horns swept back from the skull
        tube(bm, color, [(s * .25, 3.2, 3.2), (s * .55, 2.4, 3.55), (s * .6, 1.6, 3.6)], [.17, .11, .02], 5, RED)


# ── stern post (origin on the hull deck, aft) ────────────────────────────────
STERN_SEAT = (0.0, -3.4, DECK)


def stern(bm, color):
    band(bm, color, [(.6, -.1, .6, .25), (-.7, .35, .42, .4), (-1.8, 1.0, .28, .36), (-2.45, 1.9, .22, .3),
                     (-2.4, 2.65, .18, .26), (-1.75, 2.95, .14, .2), (-1.25, 2.55, .03, .05)], 1.0, GREEN)


# ── radiator oars (right side; origin on the hull flank) ─────────────────────
OAR_SEAT = (1.55, 0.0, -.25)


def oars(bm, color):
    ox, oy, oz = OAR_SEAT
    ys = [-3.0, -1.6, -.2, 1.2, 2.6]
    tube(bm, color, [(wide(y) * .93 - ox, y - oy, 0) for y in [-3.4] + ys[1:-1] + [3.0]], .2, 6, RED)
    for y in ys:
        x0 = wide(y) * .93
        rings = [[(x0 + x - ox, y + dy - c - oy, z) for c, z in ((-h, -t), (h, -t), (h, t), (-h, t))]
                 for x, dy, h, t in ((0, 0, .15, .12), (1.0, -.35, .12, .09), (1.3, -.5, .42, .06), (2.7, -1.2, .34, .03))]
        loft(bm, color, rings, RED, lambda s, i: GREEN if s == 2 else None, cap1=GREEN)


# ── engine (origin on the hull stern, runs aft) ──────────────────────────────
def engine(bm, color):
    """Oar ports: a row of three along each flank of the stern, stepped like a bank of oars."""
    front = section(.15, 1.05)
    loft(bm, color, [front, [(x, -.7, z) for x, _, z in front], [(x * .55, -1.6, z * .75) for x, _, z in front]], RED)
    oar_bank(bm, color, .15, (.55, 1.35, 2.15), (-2.7, -2.0, -1.3), -.2, .34, -.1)


LONGSHIP = {
    "display": "Longship", "class_type": "fighter", "role": "screen", "core": "core_civic_small", "scale": 0.9, "size": 0.83,
    "description": "Draugr Raiders scout raider: a shielded longship with radiator oars. Numbers from assets/blender/shipgen/pirate_draugr_longship.py.",
    "order": ("hull", "engine", "prow", "stern", "oars"), "pairs": ("oars",),
    "make": {"hull": hull, "engine": engine, "prow": prow, "stern": stern, "oars": oars},
    "seat": {"engine": (0, -4.75, 0), "prow": (0, 4.95, 0), "stern": STERN_SEAT, "oars": OAR_SEAT},
    "mounts": {"hull": [("hull_fixed_1", "socket", "small", -.85, 5.0, -.1, 0),
                        ("hull_fixed_2", "socket", "small", .85, 5.0, -.1, 0),
                        ("hull_partial", "turret", "small", 0, .3, DECK, 0)]},
    "arcs": {"hull_partial": 300},
    "parts": {
        "hull": (80, 500, 6, 4200, {"cargo_volume": 12}, [slot("hull_shield", "shield"), slot("hull_cargo", "cargo", "small")]),
        "engine": (40, 250, 10, 3200, {"thruster_force": 45000, "max_torque": 5000}, [slot("engine_boost", "boost")]),
        "prow": (30, 90, 0, 900, {}, [slot("prow_sensor", "sensor", "small")]),
        "stern": (20, 70, 0, 700, {"power_capacity": 20}, []),
        "oars": (20, 90, 0, 1400, {"power_regen": 3}, []),
    },
    "base_stats": {"cargo_volume": 12, "hp": 55, "mass": 320, "max_speed": 385, "linear_drag": 0.25,
                   "angular_drag": 0.7, "steering_brake": 0.9, "alignment_drag_base": 0.35, "thruster_force": 125000,
                   "torque_thrust_ratio": 0.32, "gyration_radius": 1.8, "max_torque": 16000, "power_capacity": 150,
                   "power_regen": 36},
}

if __name__ == "__main__":
    kit.build("draugr_longship", LONGSHIP)

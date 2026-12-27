"""Draugr Raiders Jarl (pirate heavy boarding raider, corvette). Builds content/ships/draugr_jarl/kit.blend from
nothing and writes ship.tres. Safe to run again. pirate_draugr_drakkar.py imports the Draugr helpers from this file;
the loft / writer helpers come from pirate_steppe_warlord.py.
    Blender -b --python pirate_draugr_jarl.py
Slots: hull, prow (kite shield bow), bridge, engine. One shape and tier (A01).
Silhouette: one broad deep body, a huge pointed kite shield as the bow, shield rows on the flanks, short wide stern.
Frame: +Y forward, +Z up, metres. RED = cold steel, GREEN = frost blue, YELLOW = lit, BLUE = engine throat.
Extra closed shells set into a body (audit exceptions): shields, knot strands, ribs, radiator blades, barbettes,
nozzle drums, gun ports.
"""
import math, os, sys
import bmesh
from mathutils import Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pirate_steppe_warlord as kit
from pirate_draugr_ports import port, oar_bank
from pirate_steppe_warlord import RED, GREEN, YELLOW, BLUE, loft, recess, tube, octo, deck_octo, drum, gunport


# ── Draugr helpers ───────────────────────────────────────────────────────────
def disc(bm, color, centre, normal, r, col=GREEN, mid=RED, n=8):
    """A round shield with a boss. It starts 0.3 m inside the surface."""
    nz = Vector(normal).normalized()
    u = nz.orthogonal().normalized()
    w = nz.cross(u)
    rings = [[Vector(centre) + nz * h * r + (u * math.cos(a) + w * math.sin(a)) * r * k
              for a in (i * math.tau / n for i in range(n))]
             for k, h in ((1.0, -.25), (1.0, .16), (.76, .26), (.52, .14), (.28, .36))]
    loft(bm, color, rings, col, lambda s, i: mid if s == 2 else None, cap1=col)


def strand(bm, color, pts, heights, place, width, col):
    """A closed raised band along a closed 2D path. place(u, v, w) -> 3D; w = height over the panel."""
    n, rings = len(pts), []
    for i in range(n):
        t = (Vector(pts[(i + 1) % n]) - Vector(pts[i - 1])).normalized()
        side = Vector((-t.y, t.x)) * width / 2
        p, h = Vector(pts[i]), heights[i]
        rings.append([Vector(place(*(p + side), -.2)), Vector(place(*(p + side * .7), h)),
                      Vector(place(*(p - side * .7), h)), Vector(place(*(p - side), -.2))])
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    faces = [bm.faces.new((vs[s][i], vs[s][(i + 1) % 4], vs[(s + 1) % n][(i + 1) % 4], vs[(s + 1) % n][i]))
             for s in range(n) for i in range(4)]
    bmesh.ops.recalc_face_normals(bm, faces=faces)
    kit.paint(color, faces, col)


def knot(bm, color, place, ru, rv, width=.6, high=.3, col=RED):
    """Norse knot: a four-loop strand laced with a ring, over and under by turns."""
    n = 32
    loops = [(math.cos(t) + .72 * math.cos(3 * t), math.sin(t) - .72 * math.sin(3 * t))
             for t in ((i + .5) * math.tau / n for i in range(n))]
    c = math.cos(math.pi / 4)
    loops = [((x * c - y * c) / 1.45 * ru, (x * c + y * c) / 1.45 * rv) for x, y in loops]
    ring = [(.62 * math.cos(t) * ru, .62 * math.sin(t) * rv) for t in ((i + .25) * math.tau / 16 for i in range(16))]
    for curve, wave in ((loops, 4), (ring, 8)):
        heights = [high + .14 * math.sin(i * math.tau * wave / len(curve)) for i in range(len(curve))]
        strand(bm, color, curve, heights, place, width, col)


def barbette(bm, color, x, y, z, size, depth):
    """The drum under a turret: dark, with a frost rim; its flat top at z is the turret base."""
    r = kit.GUNS[size][0]

    def ring(k, h):
        return [(x + r * k * math.cos(a), y + r * k * math.sin(a), z + h) for a in (i * math.tau / 10 for i in range(10))]
    loft(bm, color, [ring(1.2, -depth), ring(1.2, -.3), ring(1.28, -.22), ring(1.18, 0)], RED,
         lambda s, i: GREEN if s == 2 else None, cap1=RED)


def blade(bm, color, root0, root1, tip, thick=.22, col=GREEN):
    """A flat radiator blade: a triangle-ish plate from the root edge (inside the body) to a clipped tip."""
    a, b, t = Vector(root0), Vector(root1), Vector(tip)
    back = (b - a) * .22
    pts = [a, b, t + back, t]
    n = (b - a).cross(t - a).normalized() * thick
    loft(bm, color, [[p - n for p in pts], [p + n for p in pts]], col)


def turret_mesh(size):
    """Draugr gun house: a dark base ring, a round frost shield dome with a boss, a mantlet and a dragon neck over
    the roof. Front is +Y; the guns are the weapon models on the empties."""
    R, gz, xs, f, H, k = kit.GUNS[size]
    br = .4 * k
    wf = max(xs) + br + .12
    bm, color = kit.new_bm()

    def ring(r, z):
        return [(R * r * math.cos(a), R * r * math.sin(a), z) for a in (math.pi / 10 + i * math.tau / 10 for i in range(10))]
    loft(bm, color, [ring(1.05, 0), ring(1.05, .28), ring(.9, .36)], RED)
    loft(bm, color, [ring(.94, .3), ring(1.0, H * .5), ring(1.08, H * .58), ring(1.0, H * .72), ring(.5, H),
                     ring(.3, H), ring(.14, H + .28 * k)], GREEN,
         lambda s, i: RED if s in (0, 4) else None)
    z0, z1 = max(.25, gz - br - .12), gz + br + .12

    def slab(y, i):
        return [(-wf + i, y, z0 + i), (wf - i, y, z0 + i), (wf - i, y, z1 - i), (-wf + i, y, z1 - i)]
    loft(bm, color, [slab(f * .35, 0), slab(f - .14, 0), slab(f, .13)], RED)
    # dragon neck and head along the roof, clear of the guns
    pts = [(-R * .95, H * .55, .2), (-R * .55, H + .25 * k, .17), (R * .2, H + .2 * k, .15), (f - .5, z1 + .3 * k, .24),
           (f + .5 * k, z1 + .12 * k, .03)]
    loft(bm, color, [[(x * w * k, y, z + h * k) for x, h in ((-1, -.14), (1, -.14), (1, .14), (-1, .14))]
                     for y, z, w in pts], RED)
    return kit.mesh_of("turret_" + size, bm)


kit.turret_mesh = turret_mesh   # build() looks the name up in its own module


# ── Jarl parts ───────────────────────────────────────────────────────────────
# (y, deck half width, half beam, deck z, side bottom z, keel z): one broad deep body, no waist
HULL = [(-10, 6.4, 8.8, 3.0, -2.4, -3.8), (-8.6, 6.8, 9.2, 3.2, -2.6, -4.2), (-3, 6.4, 8.6, 3.2, -2.6, -4.2),
        (6, 6.2, 8.4, 3.2, -2.4, -3.8)]


def section(y, d, w, T, lo, B):
    """8 points; segment 7 = deck, 0 / 6 = shoulders, 1 / 5 = sides."""
    right = [(d, y, T), (w, y, T - 1.3), (w, y, lo), (.6 * w, y, B)]
    return right + [(-x, yy, z) for x, yy, z in right[::-1]]


def hull(bm, color):
    seg, _ = loft(bm, color, [section(*r) for r in HULL], RED, lambda s, i: GREEN if i == 7 else None)
    bm.normal_update()
    recess(bm, color, [seg[r, i] for r in (1, 2) for i in (1, 5)], .5, .35, RED, GREEN)
    for s in (1, -1):
        for j, y in enumerate((-7.6, -4.4, -1.2, 2.0, 5.2)):   # overlapping round shields, each a step over the last
            disc(bm, color, (s * (7.6 + j * .03), y, 2.5 + j * .1), (s * .6, 0, .8), 2.15)
    barbette(bm, color, 0, 2.6, 3.9, "medium", 1.0)
    for s in (1, -1):
        barbette(bm, color, s * 4.9, -.8, 3.6, "small", .6)


# plan outline of the kite shield (x, y), back edge on the hull
KITE = [(-11.6, -.4), (11.6, -.4), (12.0, 2.5), (10.8, 6.5), (8.0, 10.5), (4.2, 14.2), (0, 16.8), (-4.2, 14.2),
        (-8.0, 10.5), (-10.8, 6.5), (-12.0, 2.5)]


def prow(bm, color):
    """Origin on the hull bow. A huge heater shield seen from above: raised rim, sunk field, round boss."""
    loft(bm, color, [[(x * k, 6 + (y - 6) * k, z) for x, y in KITE]
                     for k, z in ((.8, -3.6), (1.0, -1.6), (1.0, 2.6), (.96, 3.4), (.84, 3.4), (.81, 2.8))], RED,
         lambda s, i: GREEN if s in (2, 3) else None, cap1=GREEN)

    def ring(r, z):
        return [(r * math.cos(a), 5.6 + r * math.sin(a), z) for a in (i * math.tau / 12 for i in range(12))]
    loft(bm, color, [ring(*p) for p in ((3.7, 2.5), (3.7, 3.3), (2.9, 3.4), (2.6, 4.1), (1.5, 4.6), (.45, 4.8))],
         GREEN, lambda s, i: RED if s in (0, 1) else None)
    knot(bm, color, lambda u, v, w: (u, 11.1 + v, 2.8 + w), 2.2, 1.7, .5, .3)
    for s in (1, -1):
        for x, y in ((10.6, 2.6), (7.9, 9.2)):   # rim rivets
            disc(bm, color, (s * x, y, 3.4), (0, 0, 1), .65, RED, GREEN)
        gunport(bm, color, s * 5.2, 12.6, -.2, 1.0, 8.0)


def bridge(bm, color):
    """Origin on the stern deck. A low faceted tower with a lit slit; its roof carries the large turret."""
    seg, _ = loft(bm, color, [deck_octo(-.5, 3.7, -3.6, 3.4, 1.4), deck_octo(.9, 3.4, -3.3, 3.0, 1.3),
                              deck_octo(1.4, 2.7, -2.7, 2.3, 1.0), deck_octo(2.5, 2.7, -2.7, 2.3, 1.0),
                              deck_octo(2.9, 3.2, -3.1, 2.9, 1.2), deck_octo(3.5, 2.9, -2.9, 2.6, 1.1)], RED,
                  lambda s, i: GREEN if s in (0, 4) else None)
    recess(bm, color, [seg[2, k] for k in (1, 2, 3)], .18, .25, YELLOW, RED)
    for s in (1, -1):
        for y in (-1.6, .8):
            disc(bm, color, (s * 3.4, y, .4), (s, 0, .5), .95)


def engine(bm, color):
    """Origin on the hull stern. A short wide block: three hexagon ports in a row, a row of oar ports on each flank
    and three radiator blades a side."""
    front = [(x, 0, z) for x, _, z in section(*HULL[0])]
    loft(bm, color, [front, [(x * 1.08, -1.0, z * 1.05) for x, _, z in front],
                     [(x * 1.08, -3.2, z * 1.05) for x, _, z in front],
                     [(x * .9, -4.2, z * .85) for x, _, z in front]], RED,
         lambda s, i: GREEN if i == 7 and s == 1 else None)
    for x, end in ((-4.15, 7.4), (0.0, 8.4), (4.15, 7.4)):
        port(bm, color, "hex", x, -.4, -3.6, -end, 1.75, 1.6)
    oar_bank(bm, color, 6.3, (7.0, 8.45), (-5.5, -4.7), -.4, .56, -3.4, .9)
    for s in (1, -1):
        for y, out in ((-.8, 3.2), (-3.0, 2.6)):
            blade(bm, color, (s * 8.8, y, .4), (s * 8.8, y - 1.7, .4), (s * (9.6 + out), y - 2.6, 1.6))


JARL = {
    "class_id": "draugr_jarl", "name": "Jarl", "class_type": "corvette", "core_size": "medium",
    "core": "core_civic_medium", "fit_power": 120, "boom": 1.8,
    "description": "Draugr Raiders heavy boarding raider: a broad deep body behind a huge kite shield bow, hung with round shields. Numbers from assets/blender/shipgen/pirate_draugr_jarl.py.",
    "builders": {"hull": hull, "prow": prow, "bridge": bridge, "engine": engine},
    "pairs": (),
    "seat": {"prow": (0, 6.0, 0), "bridge": (0, -5.6, 3.2), "engine": (0, -10.0, 0)},
    "mounts": {   # id, kind, size, x, y, z, yaw, arc
        "hull": [("hull_full", "turret", "medium", 0, 2.6, 3.9, 0, 240),
                 ("hull_partial_1", "turret", "small", 4.9, -.8, 3.6, -60, 150),
                 ("hull_partial_2", "turret", "small", -4.9, -.8, 3.6, 60, 150)],
        "bridge": [("bridge_full", "turret", "large", 0, -.1, 3.5, 0, 360)],
        "prow": [("prow_fixed_1", "socket", "medium", 5.2, 12.5, -.2, 0, 0),
                  ("prow_fixed_2", "socket", "medium", -5.2, 12.5, -.2, 0, 0)],
    },
    "parts": {   # hp, mass, power, price, stats, module slots
        "hull": (360, 1900, 10, 17000, {"cargo_volume": 50, "power_capacity": 30},
                 [("hull_shield", "shield", "medium"), ("hull_cargo", "cargo", "medium"), ("hull_utility", "utility", "small")]),
        "prow": (260, 1100, 4, 9000, {}, []),
        "bridge": (110, 450, 8, 8000, {"power_regen": 6}, [("bridge_sensor", "sensor", "small")]),
        "engine": (140, 700, 22, 12000, {"thruster_force": 150000, "max_torque": 16000}, [("engine_boost", "boost", "medium")]),
    },
    "base_stats": {"cargo_volume": 40, "hp": 180, "mass": 1100, "max_speed": 250, "linear_drag": 0.45, "angular_drag": 2.2,
                   "steering_brake": 0.55, "alignment_drag_base": 0.3, "thruster_force": 200000,
                   "torque_thrust_ratio": 0.28, "gyration_radius": 2.2, "max_torque": 34000, "power_capacity": 220,
                   "power_regen": 45},
}

if __name__ == "__main__":
    kit.build(JARL)

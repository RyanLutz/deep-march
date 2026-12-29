"""Civic shuttle part variants. Shapes B, C, D of every part, and tiers 1-3 of every shape (A = the hand-built A01).
A part id is <shape letter><tier number, 2 digits>. Tiers keep the shape and add decoration.
Adds the parts to content/ships/civic_shuttle/kit.blend and writes their entries to ship.tres. Safe to run again:
it first removes everything it made before. Run after civic_kit_from_parts.py, which drops these parts.
    Blender -b --python civic_variants.py
"""
import json, math, os, re, runpy
import numpy as np
import bpy, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from civic_engines import mouth, one_face, point

DIR = os.path.abspath(os.path.dirname(__file__) + "/../../../content/ships/civic_shuttle") + "/"
RED, GREEN, YELLOW, BLUE = (1, 0, 0, 1), (0, 1, 0, 1), (1, 1, 0, 1), (0, 0, 1, 1)

bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.open_mainfile(filepath=DIR + "kit.blend")

BASE = ["hull_A01", "cab_A01", "engine_A01", "wing_L_A01", "wing_R_A01", "nacelle_L_A01", "nacelle_R_A01",
        "turret_hull_A01_1"]
keep = set(BASE) | {o.name for n in BASE for o in bpy.data.objects[n].children_recursive
                    if not o.name.startswith("turret_hull_") or o.name.startswith("turret_hull_A01")}
for o in [o for o in bpy.data.objects if o.name not in keep]:
    bpy.data.objects.remove(o)
for me in [m for m in bpy.data.meshes if not m.users]:
    bpy.data.meshes.remove(me)
MATERIAL = bpy.data.objects["hull_A01"].data.materials[0]
for name in ("nacelle_L_A01", "nacelle_R_A01"):
    me = bpy.data.objects[name].data
    bm = bmesh.new()
    bm.from_mesh(me)
    color = bm.loops.layers.color.get("Color")
    floors = [f for f in bm.faces if len(f.verts) == 8 and tuple(round(c) for c in f.loops[0][color]) == BLUE]
    for floor in floors:
        lip = {v for e in floor.edges for f in e.link_faces if f != floor for v in f.verts} - set(floor.verts)
        bmesh.ops.delete(bm, geom=list(floor.verts), context="VERTS")     # the floor and the throat walls
        rim = bmesh.ops.contextual_create(bm, geom=[e for e in bm.edges if e.is_boundary and set(e.verts) <= lip])["faces"][0]
        rim.smooth = True
        for loop in rim.loops:
            loop[color] = RED
        bm.normal_update()
        if rim.normal.y > 0:
            rim.normal_flip()
        mouth(bm, color, rim, "oval", 0.82, 0.5, depth=0.3, lip=0.12)
    if floors:
        for f in bm.faces:
            f.smooth = True
        for e in bm.edges:
            e.smooth = len(e.link_faces) == 2 and e.calc_face_angle() < math.radians(32)
        bm.to_mesh(me)
    bm.free()


# ── shells: (verts, faces, colours per face, sharp angle) ────────────────────
def shell(verts, faces, cols, sharp=22):
    return verts, faces, cols, sharp


def loft(rings, col=RED, paint=None, sharp=22, cap0=None, cap1=None):
    """Closed tube through rings of equal size. paint(segment, side) may return a colour."""
    n = len(rings[0])
    verts = [p for r in rings for p in r]
    faces, cols = [], []
    for s in range(len(rings) - 1):
        for i in range(n):
            faces.append((s * n + i, s * n + (i + 1) % n, (s + 1) * n + (i + 1) % n, (s + 1) * n + i))
            cols.append((paint and paint(s, i)) or col)
    faces += [tuple(range(n - 1, -1, -1)), tuple(range(len(verts) - n, len(verts)))]
    cols += [cap0 or col, cap1 or col]
    return shell(verts, faces, cols, sharp)


# Cross-section of the A01 joint faces, clockwise from top left. Sides: 0 top, 1/9 shoulder slopes, 3 right, 7 left.
def section(y, w=1.0, lo=-1.2, hi=1.1, ridge=1.0, chine=0.0, belly=1.0):
    """w scales the width; ridge the flat top and belly the flat bottom; chine pushes the side walls out."""
    k = (hi - lo) / 2.3
    z = lambda v: lo + (v + 1.2) * k
    pts = [(-ridge, 1.1), (ridge, 1.1), (1.4, 0.9), (2 + chine, 0.7), (2 + chine, -1.0), (belly, -1.2),
           (-belly, -1.2), (-2 - chine, -1.0), (-2 - chine, 0.7), (-1.4, 0.9)]
    return [(x * w, y, z(v)) for x, v in pts]


def rnd(x, z, y, rx, rz=None, n=12, p=1.0):
    """Ring of n points across y. p < 1 squares the ellipse toward a bar."""
    rz = rx if rz is None else rz
    return [(x + u, y, z + v) for u, v in (point(math.pi / n + i * 2 * math.pi / n, rx, rz, p) for i in range(n))]


def pod(x, z, stations, col=RED, bands=(), band_col=GREEN, n=12):
    """Round body along y. stations = [(y, radius x, radius z)], front to back."""
    return loft([rnd(x, z, y, rx, rz, n) for y, rx, rz in stations], col,
                lambda s, i: band_col if s in bands else None, sharp=38)


def engine(x, z, stations, rx, rz, depth=0.35, col=RED, bands=(), n=16, shape="oval"):
    """Body along y that ends in a mouth: lip, green inner wall, blue bottom (the engine point). Aft = last station.
    "slot" = flush bar; "ring" = blue annulus round a centre plug."""
    y, p = stations[-1][0], 0.35 if shape == "slot" else 1.0
    depth /= 3      # shallow bells, as civic_engines.mouth
    rings = [rnd(x, z, sy, a, b, n, p) for sy, a, b in stations]
    rings += [rnd(x, z, y, rx * 0.84, rz * (0.74 if shape == "slot" else 0.8), n, p), rnd(x, z, y + depth, rx * 0.72, rz * 0.66, n, p)]
    wall = len(rings) - 2
    paint_at, cap = {wall - 1: GREEN, wall: GREEN}, BLUE
    if shape == "ring":
        rings += [rnd(x, z, y + depth, rx * 0.4, rz * 0.38, n), rnd(x, z, y + depth * 0.15, rx * 0.3, rz * 0.28, n)]
        paint_at.update({wall + 1: BLUE, wall + 2: GREEN})
        cap = RED
    return loft(rings, col, lambda s, i: paint_at.get(s) or (GREEN if s in bands else None), sharp=32, cap1=cap)


def plate(outline, thick, col=RED, mid=None):
    """Flat slab from a top view outline [(x, y, z)], `thick` downward."""
    return loft([[(x, y, z - thick) for x, y, z in outline], [(x, y, z) for x, y, z in outline]],
                col, cap0=col, cap1=mid or col, sharp=20)


def block(x, y0, y1, half, lo, hi, col=RED, c=0.12):
    ring = lambda y: [(x + a, y, b) for a, b in ((-half + c, hi), (half - c, hi), (half, hi - c), (half, lo + c),
                                                  (half - c, lo), (-half + c, lo), (-half, lo + c), (-half, hi - c))]
    return loft([ring(y0), ring(y1)], col)


# ── shapes B, C, D ───────────────────────────────────────────────────────────
def recess(bm, color, faces, frame, depth, pane=YELLOW):
    """A green frame, then a steep step down to a pane (glass, or a door)."""
    for thickness, deep, col in ((frame, 0.0, GREEN), (0.012, -depth, pane)):
        for f in faces:
            for loop in f.loops:
                loop[color] = GREEN
        bm.normal_update()
        bmesh.ops.inset_region(bm, faces=faces, thickness=thickness, depth=deep, use_even_offset=True)
    for f in faces:
        for loop in f.loops:
            loop[color] = pane


def coach(stations):
    """The one-mesh hull body. stations = (y, half width, roof height, roof crown, top flat half width, shoulder x);
    the first and last are the A01 joints. The section is the cab D one, so the green top and the window height carry on."""
    bm = bmesh.new()
    color = bm.loops.layers.color.new("Color")
    rings = []
    for y, w, hi, crown, ridge, sh in stations:
        right = [(0, hi + crown), (ridge / 2, hi + crown * 0.75), (ridge, hi), (sh, hi - 0.2), (w, 0.7), (w, 0.2),
                 (w, -0.35), (w, -1.0), (w / 2, -1.2), (0, -1.2)]
        points = right + [(-x, z) for x, z in right[-2:0:-1]]
        rings.append([bm.verts.new((x, y, z)) for x, z in points])
    n = len(rings[0])
    seg = {}
    for s in range(len(rings) - 1):
        for i in range(n):
            a, b = rings[s], rings[s + 1]
            f = seg[s, i] = bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
            for loop in f.loops:
                loop[color] = GREEN if i in (0, 1, 2, 15, 16, 17) else RED
    for f in (bm.faces.new(rings[0][::-1]), bm.faces.new(rings[-1])):
        for loop in f.loops:
            loop[color] = RED
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm, color, seg


def finish(name, bm, color):
    bm.verts.index_update()
    open_edges = [e for e in bm.edges if len(e.link_faces) != 2]
    assert not open_edges, f"{name}: {len(open_edges)} open edges"
    out = ([tuple(v.co) for v in bm.verts], [tuple(v.index for v in f.verts) for f in bm.faces],
           [tuple(f.loops[0][color]) for f in bm.faces], 22)
    bm.free()
    return [out]


JOINT_F, JOINT_A = (4.0, 2.0, 1.1, 0.0, 1.0, 1.4), (-4.0, 2.0, 1.1, 0.0, 0.8, 1.1)


def side_windows(bm, color, seg, rows):
    for i in (4, 13):
        for s in rows:
            recess(bm, color, [seg[s, i]], 0.07, 0.06)


def hull_B(tier):
    """Limousine: a slight swell in plan and roof, one window line. Tier 1: two windows each side. Tier 2: the full
    line. Tier 3: a moon roof with two pillars."""
    bm, color, seg = coach([JOINT_F, (3.2, 2.1, 1.17, 0.05, 1.05, 1.47), (1.6, 2.22, 1.25, 0.09, 1.1, 1.55),
                            (0.0, 2.26, 1.27, 0.1, 1.1, 1.57), (-1.6, 2.22, 1.25, 0.09, 1.05, 1.52),
                            (-3.2, 2.1, 1.17, 0.04, 0.9, 1.25), JOINT_A])
    side_windows(bm, color, seg, (2, 3) if tier == 1 else (1, 2, 3, 4))
    if tier >= 3:       # behind the turret; the pillars are the frames between the three panes
        for cols in ((15, 16), (17, 0), (1, 2)):
            recess(bm, color, [seg[s, i] for s in (3, 4) for i in cols], 0.03, 0.05)
    return finish(f"hull_B tier {tier}", bm, color)


def hull_C(tier):
    """Yacht: a low glass lounge raised out of the roof behind the turret. Tier 1: lounge glass. Tier 2: hull windows.
    Tier 3: a lounge skylight with two pillars."""
    bm, color, seg = coach([JOINT_F, (3.2, 2.12, 1.15, 0.04, 1.05, 1.47), (1.6, 2.24, 1.2, 0.06, 1.1, 1.55),
                            (0.0, 2.28, 1.2, 0.06, 1.1, 1.57), (-1.1, 2.26, 1.2, 0.06, 1.08, 1.55),
                            (-2.2, 2.2, 1.18, 0.05, 1.0, 1.45),
                            (-3.2, 2.1, 1.14, 0.03, 0.9, 1.25), JOINT_A])
    if tier >= 2:
        side_windows(bm, color, seg, (1, 2, 3, 4, 5))

    def raise_(c):      # steep walls, so that the lounge edges stay sharp
        y = c.y - 0.25 if c.y > -0.1 else c.y + 0.25 if c.y < -2.1 else c.y
        return Vector((c.x * 0.86, y, c.z + 0.5))
    caps = pull(bm, color, [seg[s, i] for s in (3, 4) for i in (16, 17, 0, 1)], GREEN, raise_)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.normal_update()
    walls = {f for c in caps for e in c.edges for f in e.link_faces if f not in caps}
    glass = [[f for f in walls if f.normal.y > 0.3]]
    glass += [[f] for f in walls if abs(f.normal.x) > 0.6]
    for group in glass:
        recess(bm, color, group, 0.06, 0.04)
    if tier >= 3:
        for lo, hi in ((-9, -0.5), (-0.5, 0.5), (0.5, 9)):
            recess(bm, color, [c for c in caps if lo < c.calc_center_median().x < hi], 0.04, 0.04)
    return finish(f"hull_C tier {tier}", bm, color)


def hull_D(tier):
    """Cargo hauler: a wide high hold, loading doors and no side windows. Tier 1: one door each side. Tier 2: four
    hatches. Tier 3: roof doors over the hold."""
    mid = (2.6, 1.38, 0.08, 1.35, 1.9)
    bm, color, seg = coach([JOINT_F, (3.0, *mid), (1.5, *mid), (0.0, *mid), (-1.5, *mid), (-3.0, *mid), JOINT_A])
    for cols in ((4, 5, 6), (13, 12, 11)):
        for rows in ([(2, 3)] if tier == 1 else [(1,), (2,), (3,), (4,)]):
            recess(bm, color, [seg[s, i] for s in rows for i in cols], 0.1, 0.09, RED)
    if tier >= 3:
        for cols in ((16, 17), (0, 1)):
            recess(bm, color, [seg[s, i] for s in (3, 4) for i in cols], 0.09, 0.07, RED)
    return finish(f"hull_D tier {tier}", bm, color)


def pull(bm, color, faces, col, move):
    """Extrude faces as one region. move(co) places the new vertices. Returns the cap faces."""
    geom = bmesh.ops.extrude_face_region(bm, geom=faces)["geom"]
    verts = [g for g in geom if isinstance(g, bmesh.types.BMVert)]
    caps = [g for g in geom if isinstance(g, bmesh.types.BMFace)]
    bmesh.ops.delete(bm, geom=[f for f in faces if f.is_valid], context="FACES")
    for v in verts:
        v.co = move(v.co.copy())
    for f in {f for v in verts for f in v.link_faces}:
        for loop in f.loops:
            loop[color] = col
    return caps


def nose(name, tier, ys, tops, crowns, widths, lows, ridges, across, glass_at, sides):
    """A cab as one mesh: curved top, recessed windows that follow the curve, side detail extruded from the side walls.
    The top and shoulders are green, the same as the A01 joint. glass_at = (rows, top segments).
    sides(bm, color, seg, rings, tier) adds what differs between tiers 2 and 3; tier 1 is the plain body."""
    bm = bmesh.new()
    color = bm.loops.layers.color.new("Color")
    rings = []
    for y, hi, crown, w, lo, ridge in zip(ys, tops, crowns, widths, lows, ridges):
        z = lambda v: lo + (v + 1.2) * (hi - lo) / 2.3
        side = [(1.4, 0.9), (2, 0.7), (2, -0.05), (2, -0.25), (2, -1.0), (1.0, -1.2)]
        pts = ([(u * ridge, hi + crown * (1 - u * u)) for u in across] + [(x * w, z(v)) for x, v in side]
               + [(-x * w, z(v)) for x, v in side[::-1]])
        rings.append([bm.verts.new((x, y, h)) for x, h in pts])
    count = len(rings[0])
    seg = {}
    # Green on the top and both shoulders, the same as the A01 joint, so it runs on from the hull to the tip.
    for s in range(len(rings) - 1):
        for i in range(count):
            a, b = rings[s], rings[s + 1]
            f = bm.faces.new((a[i], a[(i + 1) % count], b[(i + 1) % count], b[i]))
            seg[s, i] = f
            for loop in f.loops:
                loop[color] = GREEN if i in (count - 1, 0, 1, 2, 3, 4, 5) else RED
    for f in (bm.faces.new(rings[0][::-1]), bm.faces.new(rings[-1])):
        for loop in f.loops:
            loop[color] = RED

    # window: a frame, then steep walls down into a pane that keeps the curve of the nose
    glass = [seg[s, i] for s in glass_at[0] for i in glass_at[1]]
    bm.normal_update()
    bmesh.ops.inset_region(bm, faces=glass, thickness=0.05, use_even_offset=True)
    bm.normal_update()
    bmesh.ops.inset_region(bm, faces=glass, thickness=0.025, depth=-0.08, use_even_offset=True)
    for f in glass:
        for loop in f.loops:
            loop[color] = YELLOW

    if tier >= 2:
        sides(bm, color, seg, rings, tier)

    bm.verts.index_update()
    open_edges = [e for e in bm.edges if len(e.link_faces) != 2]
    assert not open_edges, f"{name} tier {tier}: {len(open_edges)} open edges"
    out = ([tuple(v.co) for v in bm.verts], [tuple(v.index for v in f.verts) for f in bm.faces],
           [tuple(f.loops[0][color]) for f in bm.faces], 22)
    bm.free()
    return [out]


def winglets(rows, at, sizes):
    """One pair out of the thin strip in each side wall. rows of that strip, their 3 ys, {tier: (tip xs, tip ys)}."""
    def add(bm, color, seg, rings, tier):
        tips, sweep = sizes[tier]
        for s, i in ((1, 8), (-1, 14)):   # the strip between z -0.05 and -0.25
            root = abs(rings[rows[-1] + 1][8].co.x) + 0.03
            def move(c, s=s, root=root):
                if c.y > at[-1] - 0.1:
                    return Vector((c.x + s * 0.03, at[-1] - 0.05, c.z))
                return Vector((s * np.interp(c.y, at, [*tips, root]), np.interp(c.y, at, [*sweep, at[-1] - 0.05]), c.z))
            pull(bm, color, [seg[r, i] for r in rows], GREEN, move)
    return add


def side_bays(bm, color, seg, rings, tier):
    """Equipment housing on each side wall with recessed vent panels."""
    rows, depth = (1, 2), 0.35
    for s, strips in ((1, (7, 8, 9)), (-1, (15, 14, 13))):
        wall = [seg[r, i] for r in rows for i in strips]
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.normal_update()
        bmesh.ops.inset_region(bm, faces=wall, thickness=0.14, use_even_offset=True)
        caps = pull(bm, color, wall, GREEN, lambda c: c + Vector((s * depth, 0, 0)))
        bm.normal_update()
        panels = [c for c in caps if c.calc_area() > 0.15]
        bmesh.ops.inset_individual(bm, faces=panels, thickness=0.06, use_even_offset=True)
        bm.normal_update()
        bmesh.ops.inset_individual(bm, faces=panels, thickness=0.025, depth=-0.08, use_even_offset=True)


def cab_B(tier):
    """Round nose with two wide windows that run over the front. No winglets. Tier 2: side equipment housings and a
    radar dome on the chin. Tier 3: round lobes on the sides."""
    shells = nose("cab_B", 1 if tier == 3 else tier, ys=[4.0, 4.6, 5.2, 5.8, 6.3, 6.7, 6.95, 7.1],
                tops=[1.1, 1.14, 1.12, 1.0, 0.77, 0.43, 0.1, -0.25],
                crowns=[0.0, 0.11, 0.17, 0.17, 0.15, 0.12, 0.09, 0.05],
                widths=[1.0, 1.0, 1.0, 0.98, 0.92, 0.82, 0.69, 0.52],
                lows=[-1.2, -1.2, -1.2, -1.18, -1.12, -1.0, -0.86, -0.65],
                ridges=[1.0, 1.15, 1.25, 1.21, 1.11, 0.95, 0.78, 0.57],
                across=[-1.0, -0.93, -0.05, 0.05, 0.93, 1.0], glass_at=((2, 3, 4, 5), (1, 3)), sides=side_bays)
    if tier == 2:      # radome: a collar on the nose face, then the dome
        shells.append(pod(0, -0.45, [(6.95, 0.44, 0.44), (7.18, 0.44, 0.44)], n=16))
        shells.append(pod(0, -0.45, [(7.14, 0.37, 0.37), (7.32, 0.34, 0.34), (7.46, 0.25, 0.25), (7.55, 0.12, 0.12)],
                          col=GREEN, n=16))
    if tier == 3:
        for side in (-1, 1):
            shells.append(pod(side * 2.0, -0.2, [(5.35 + 0.95 * math.cos(a), 0.6 * math.sin(a), 0.7 * math.sin(a))
                                                  for a in (0.15, 0.5, 1.0, 1.57, 2.14, 2.64, 2.99)], col=GREEN, n=16))
    return shells


def cab_C(tier):
    """Narrow long nose with one long window."""
    ys = [4.0, 4.5, 5.0, 5.5, 6.0, 6.5, 7.0, 7.5, 8.0, 8.6]
    plan = [4.0, 4.9, 5.5, 6.6, 7.2, 8.6]      # the plan outline is the first C cab
    return nose("cab_C", tier, ys=ys, tops=[1.1, 1.12, 1.09, 1.02, 0.92, 0.79, 0.63, 0.45, 0.23, -0.1],
                crowns=[0.0, 0.1, 0.16, 0.18, 0.18, 0.16, 0.14, 0.11, 0.08, 0.04],
                widths=np.interp(ys, plan, [1.0, 0.72, 0.642, 0.498, 0.42, 0.16]),
                lows=np.interp(ys, plan, [-1.2, -1.2, -1.135, -1.015, -0.95, -0.6]),
                ridges=np.interp(ys, plan, [1.0, 0.85, 0.75, 0.5, 0.36, 0.11]),
                across=[-1.0, -0.6, -0.15, 0.15, 0.6, 1.0], glass_at=(range(2, 7), range(5)),
                sides=winglets((2, 3, 4), [5.0, 5.5, 6.5], {2: ((2.45, 2.4), (4.6, 4.95)), 3: ((3.1, 3.05), (4.1, 4.55))}))


def cab_D(tier):
    """Luxury bullet nose (B-29 glasshouse, yacht lines). One mesh: the hull section turns into a round nose with a
    front of glass panes. All tiers: front glass. Tier 2: long side windows. Tier 3: a top window."""
    bm = bmesh.new()
    color = bm.loops.layers.color.new("Color")
    # right half of the joint section, top to bottom, and the angle from the top that each point has on the round nose
    half = [(0, 1.1), (0.5, 1.1), (1, 1.1), (1.4, 0.9), (2, 0.7), (2, 0.2), (2, -0.35), (2, -1.0), (1, -1.2), (0, -1.2)]
    angles = [0, 16, 32, 48, 68, 90, 112, 135, 158, 180]
    # y, share of the round section, half width, half height, centre height
    stations = [(4.0, 0.0, 2.0, 1.2, -0.05), (4.5, 0.55, 1.98, 1.22, -0.05), (5.1, 0.9, 1.9, 1.18, -0.08),
                (5.8, 1.0, 1.76, 1.08, -0.12), (6.5, 1.0, 1.58, 0.96, -0.17), (7.3, 1.0, 1.26, 0.76, -0.23),
                (7.9, 1.0, 0.86, 0.52, -0.28), (8.25, 1.0, 0.42, 0.26, -0.31)]
    rings = []
    for y, share, a, b, cz in stations:
        right = []
        for (x, z), deg in zip(half, angles):
            t = math.radians(deg)
            right.append((x + (a * math.sin(t) - x) * share, z + (cz + b * math.cos(t) - z) * share))
        points = right + [(-x, z) for x, z in right[-2:0:-1]]
        rings.append([bm.verts.new((x, y, z)) for x, z in points])
    n = len(rings[0])
    seg = {}
    for s in range(len(rings) - 1):
        for i in range(n):
            a, b = rings[s], rings[s + 1]
            f = seg[s, i] = bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
            for loop in f.loops:      # green: top and shoulders, the same as the A01 joint
                loop[color] = GREEN if i in (0, 1, 2, 15, 16, 17) else RED
    back, tip = bm.faces.new(rings[0][::-1]), bm.faces.new(rings[-1])
    for loop in (*back.loops, *tip.loops):
        loop[color] = RED
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])

    # the glasshouse: large and small panes. (rows, right-side columns); the left side is the mirror, column 17 - i
    panes = [((4,), (3,)), ((4,), (4,)), ((4,), (5,)), ((5,), (3,)), ((5,), (4,)), ((5,), (5,)),
             ((4, 5), (1, 2)), ((6,), (1, 2)), ((6,), (3,)), ((6,), (4, 5))]
    groups = [[seg[s, c] for s in rows for c in cols] for rows, cols in panes]
    groups += [[seg[s, 17 - c] for s in rows for c in cols] for rows, cols in panes]
    groups += [[seg[s, i] for s in (4, 5) for i in (17, 0)], [seg[6, 17], seg[6, 0]], [tip]]
    for group in groups:
        recess(bm, color, group, 0.03, 0.035)
    if tier >= 2:
        for i in (4, 13):
            recess(bm, color, [seg[s, i] for s in (1, 2, 3)], 0.07, 0.06)
    if tier >= 3:       # one top window: the full green width, from near the joint up to the front glass
        for cols in ((15, 16), (17, 0), (1, 2)):     # three panes: two green pillars run front to back
            recess(bm, color, [seg[s, i] for s in (1, 2, 3) for i in cols], 0.03, 0.05)
    bm.verts.index_update()
    open_edges = [e for e in bm.edges if len(e.link_faces) != 2]
    assert not open_edges, f"cab_D tier {tier}: {len(open_edges)} open edges"
    out = ([tuple(v.co) for v in bm.verts], [tuple(v.index for v in f.verts) for f in bm.faces],
           [tuple(f.loops[0][color]) for f in bm.faces], 22)
    bm.free()
    return [out]


def engine_B():
    """One flush slot bar, hidden in a wide flat tail."""
    return [loft([section(-4, ridge=0.8), section(-4.9, 1.05, -1.0, 0.8)]),
            engine(0, -0.1, [(-4.6, 1.9, 0.75), (-5.3, 2.05, 0.65), (-6.1, 1.95, 0.5)], 1.95, 0.5,
                   depth=0.45, shape="slot")]


def engine_C():
    """One centre ring."""
    return [loft([section(-4, ridge=0.8), section(-4.7, 0.85)]),
            engine(0, 0, [(-4.5, 1.0, 0.95), (-5.0, 1.15, 1.1), (-5.5, 1.1, 1.05), (-6.6, 1.45, 1.35)], 1.45, 1.35,
                   depth=0.8, bands=(1,), n=20, shape="ring")]


def engine_D():
    """Twin ovals, one each side of the centre post."""
    out = [loft([section(-4, ridge=0.8), section(-4.6, 1.0, -1.15, 1.05), section(-5.0, 0.9, -1.0, 0.9)])]
    for x in (-0.98, 0.98):
        out.append(engine(x, -0.05, [(-4.8, 0.8, 0.55), (-5.7, 0.92, 0.62)], 0.92, 0.62, depth=0.4))
    out.append(block(0, -5.5, -4.8, 0.16, -0.9, 0.85, GREEN, 0.05))
    return out


def wing_B():
    """Cargo pods, no wings."""
    out = [pod(3.75, -0.1, [(2.3, 0.35, 0.35), (1.7, 0.95, 0.9), (-2.3, 0.95, 0.9), (-2.9, 0.55, 0.5)],
               bands=(1,), n=8)]
    for y in (1.0, -1.6):
        out.append(block(2.5, y - 0.3, y + 0.3, 0.75, -0.35, 0.15, GREEN, 0.08))
    return out


def wing_C():
    """Forward swept wings with tip pods."""
    out = [plate([(1.7, -3.0, 0.22), (6.0, -0.4, 0.05), (6.0, 0.9, 0.05), (1.7, 0.4, 0.22)], 0.3)]
    out.append(pod(6.2, -0.05, [(2.6, 0.08, 0.08), (1.6, 0.42, 0.42), (-0.5, 0.42, 0.42), (-1.2, 0.2, 0.2)],
                   bands=(1,), band_col=RED, n=10))
    out.append(pod(6.2, -0.05, [(1.65, 0.45, 0.45), (1.4, 0.45, 0.45)], GREEN, n=10))
    return out


def wing_D():
    """Stacked twin fins with an end post (a box wing)."""
    out = []
    for z in (0.55, -0.55):
        out.append(plate([(1.7, -2.2, z), (4.6, -1.6, z), (4.6, 0.2, z), (1.7, 1.0, z)], 0.18))
    out.append(block(4.65, -1.75, 0.35, 0.22, -0.95, 0.75, GREEN, 0.1))
    out.append(pod(4.65, -0.1, [(1.3, 0.05, 0.05), (0.3, 0.22, 0.22), (-0.3, 0.22, 0.22)], YELLOW, n=8))
    return out


def nacelle_B():
    """Two thin oval engines per side, one above the other (4 in all)."""
    out = [block(1.55, -4.3, -2.9, 0.22, 0.5, 2.1, GREEN, 0.08)]
    for z in (1.15, 1.98):
        out.append(engine(1.72, z, [(-2.2, 0.14, 0.1), (-2.8, 0.55, 0.36), (-5.4, 0.6, 0.39), (-6.3, 0.54, 0.34)],
                          0.54, 0.34, depth=0.3, bands=(1,), n=12))
    return out


def nacelle_C():
    """One flush slot bar on each shoulder."""
    return [engine(1.85, 1.1, [(-1.4, 0.3, 0.14), (-2.6, 0.95, 0.36), (-4.8, 1.05, 0.4), (-5.6, 1.08, 0.36)],
                   1.08, 0.36, depth=0.35, bands=(1,), shape="slot")]


def nacelle_D():
    """Outriggers: a ring engine pod on a strut, out to the side and aft."""
    return [plate([(1.6, -3.9, 0.85), (3.5, -4.9, 0.85), (3.5, -4.1, 0.85), (1.6, -2.6, 0.85)], 0.28, GREEN),
            engine(3.8, 0.75, [(-2.9, 0.1, 0.1), (-3.6, 0.55, 0.55), (-5.2, 0.62, 0.62), (-6.0, 0.48, 0.48),
                               (-6.7, 0.66, 0.66)], 0.66, 0.66, depth=0.4, bands=(1,), shape="ring")]


# ── decoration. Each entry: ("stripe", [(x, y)…], width) ride on the top surface, ("light", x, y, r),
#    ("mast", x, y, height), ("fin", x, y, length, height). Tier 2 gets the first list, tier 3 both.
#    Right side only for wings and nacelles (mirrored); hull, cab and engine entries are mirrored if x != 0.
def S(*pts, w=0.16):
    return ("stripe", list(pts), w)


L, M, F = (lambda x, y, r=0.14: ("light", x, y, r)), (lambda x, y, h: ("mast", x, y, h)), \
    (lambda x, y, n, h: ("fin", x, y, n, h))

DECO = {
    "hull_A": ([S((1.7, 2.0), (1.7, -2.8)), L(1.7, 2.5), L(1.7, -3.3)],
               [S((0.5, -0.3), (0.5, -3.4), w=0.3), M(1.5, -2.2, 1.4), F(1.2, -3.6, 1.0, 0.7)]),
    "cab_A": ([S((1.3, 4.2), (1.3, 5.0), (0.9, 6.4)), L(1.6, 4.5)],
              [S((0.45, 4.2), (0.45, 5.3), w=0.22), M(1.7, 4.4, 1.3), L(0.7, 6.8, 0.11)]),
    "engine_A": ([S((1.5, -4.1), (1.5, -4.8), w=0.3), L(0.6, -4.5, 0.12)],
                 [F(1.5, -4.5, 0.9, 0.7), M(0, -4.4, 0.8)]),
    "engine_B": ([S((1.45, -4.7), (1.45, -5.9), w=0.3), L(0, -4.3)],
                 [F(0, -5.3, 1.1, 0.6), S((0, -4.5), (0, -5.6), w=0.24), L(1.45, -5.9, 0.11)]),
    "engine_C": ([L(0.55, -4.4), S((0, -4.6), (0, -5.3), w=0.2)],
                 [F(0.85, -6.0, 1.0, 0.55), M(0, -5.0, 0.9)]),
    "engine_D": ([S((0.9, -4.9), (0.9, -5.6), w=0.3), L(0, -4.5)],
                 [F(0.9, -5.3, 0.8, 0.45), F(0, -5.2, 0.9, 0.55)]),
    "wing_A": ([S((2.2, -0.9), (4.0, -0.9), (6.0, -0.3), w=0.3), L(6.9, -1.5, 0.11)],
               [S((2.2, -1.8), (5.8, -1.0)), F(4.5, -0.9, 1.6, 0.6), M(6.95, 0.6, 1.0)]),
    "wing_B": ([S((3.75, 1.6), (3.75, -2.2), w=0.3), L(4.15, 1.8, 0.12)],
               [F(3.75, -1.6, 1.3, 0.6), S((3.3, 1.0), (3.3, -1.8)), M(3.75, 0.8, 0.9)]),
    "wing_C": ([S((2.2, -1.5), (5.6, 0.25), w=0.3), L(6.2, 1.6, 0.12)],
               [S((2.2, -0.4), (5.6, 0.7)), F(6.2, -0.4, 1.3, 0.55), F(3.9, -0.6, 1.0, 0.4)]),
    "wing_D": ([S((2.3, -0.5), (4.2, -0.8), w=0.3), L(4.65, -1.5, 0.12)],
               [S((2.3, 0.3), (4.2, -0.15)), F(4.65, -0.9, 1.4, 0.55), M(4.65, -0.1, 0.9)]),
    "nacelle_A": ([S((1.7, -3.0), (1.7, -5.6), w=0.3), L(1.7, -2.7, 0.11)],
                  [F(1.7, -4.6, 1.3, 0.65), S((2.2, -3.3), (2.2, -4.5), w=0.14)]),
    "nacelle_B": ([S((1.65, -3.0), (1.65, -5.2), w=0.22), L(1.65, -2.8, 0.1)],
                  [F(1.65, -4.9, 1.2, 0.55), M(1.65, -3.7, 0.7)]),
    "nacelle_C": ([S((1.85, -2.4), (1.85, -5.0), w=0.35), L(2.4, -3.0, 0.11)],
                  [F(2.55, -4.6, 1.3, 0.6), S((1.3, -3.0), (1.3, -4.6), w=0.14)]),
    "nacelle_D": ([S((3.8, -3.8), (3.8, -5.0), w=0.3), L(2.6, -3.9, 0.12)],
                  [F(3.8, -4.6, 1.3, 0.6), M(3.8, -3.7, 0.8)]),
}


def decorate(base, spec, mirror_each):
    """Decoration shells that sit on the surface of the part's base shells."""
    verts, faces = [], []
    for v, f, _, _ in base:
        faces += [tuple(i + len(verts) for i in face) for face in f]
        verts += v
    tree = BVHTree.FromPolygons(verts, faces)

    def top(x, y):
        hit = tree.ray_cast(Vector((x, y, 20)), Vector((0, 0, -1)))[0]
        if hit is None:
            raise ValueError(f"decoration off the part at {x}, {y}")
        return hit.z

    out = []
    for item in spec:
        kind, x = item[0], item[1][0][0] if item[0] == "stripe" else item[1]
        for s in (1, -1) if mirror_each and x != 0 else (1,):
            if kind == "stripe":
                pts, w = [(s * px, py) for px, py in item[1]], item[2] / 2
                path = []   # many short steps, so the stripe follows the surface
                for (ax, ay), (bx, by) in zip(pts, pts[1:]):
                    n = max(1, int(math.hypot(bx - ax, by - ay) / 0.3))
                    path += [(ax + (bx - ax) * i / n, ay + (by - ay) * i / n) for i in range(n)]
                path.append(pts[-1])
                rings = []
                for i, (px, py) in enumerate(path):
                    a, b = Vector(path[max(i - 1, 0)]), Vector(path[min(i + 1, len(path) - 1)])
                    d = (b - a).normalized()
                    u = Vector((-d.y, d.x)) * w
                    zl, zr, zc = top(px - u.x, py - u.y), top(px + u.x, py + u.y), top(px, py)
                    zc = max(zc, (zl + zr) / 2)
                    rings.append([(px - u.x, py - u.y, zl + 0.04), (px, py, zc + 0.06), (px + u.x, py + u.y, zr + 0.04),
                                  (px + u.x, py + u.y, zr - 0.05), (px, py, zc - 0.05), (px - u.x, py - u.y, zl - 0.05)])
                out.append(loft(rings, GREEN, sharp=30))
                continue
            px, py = s * item[1], item[2]
            z = top(px, py)
            if kind == "light":
                r = item[3]
                ring = lambda k, h: [(px + k * r * math.cos(i * math.pi / 4), py + k * r * math.sin(i * math.pi / 4), z + h)
                                     for i in range(8)]
                out.append(loft([ring(1, -0.08), ring(1, 0.05), ring(0.55, 0.12)], YELLOW, sharp=40))
            elif kind == "mast":
                h = item[3]
                ring = lambda k, dz: [(px + k, py, z + dz), (px, py + k, z + dz), (px - k, py, z + dz), (px, py - k, z + dz)]
                out.append(loft([ring(0.09, -0.1), ring(0.035, h)], GREEN))
                out.append(loft([ring(0.02, h - 0.02), ring(0.1, h + 0.08), ring(0.02, h + 0.18)], YELLOW, sharp=40))
            else:
                n, h = item[3], item[4]
                side = lambda hx: [(px + hx, py + n / 2, z - 0.15), (px + hx, py - n / 2, z - 0.15),
                                   (px + hx * 0.6, py - n / 2 - 0.15, z + h), (px + hx * 0.6, py - n * 0.05, z + h)]
                out.append(loft([side(-0.07), side(0.07)], RED,
                                cap0=RED, cap1=RED, paint=lambda seg, i: GREEN if i == 2 else None))
    return out


def mirrored(shells):
    return [([(-x, y, z) for x, y, z in v], [f[::-1] for f in faces], cols, sharp) for v, faces, cols, sharp in shells]


def mesh_of(name, shells, start=None):
    """One smooth shaded mesh with sharp edges marked. `start` is a hand-built mesh the shells are added to."""
    bm = bmesh.new()
    if start:
        bm.from_mesh(start)
    color = bm.loops.layers.color.get("Color") or bm.loops.layers.color.new("Color")
    limits = {}
    for f in bm.faces:                      # hand-built faces
        limits[f] = 30
    for verts, faces, cols, sharp in shells:
        vs = [bm.verts.new(v) for v in verts]
        new = []
        for face, col in zip(faces, cols):
            f = bm.faces.new([vs[i] for i in face])
            for loop in f.loops:
                loop[color] = col
            new.append(f)
            limits[f] = sharp
        bmesh.ops.recalc_face_normals(bm, faces=new)
    bm.normal_update()
    for f in bm.faces:
        f.smooth, f.material_index = True, 0
    for e in bm.edges:
        e.smooth = len(e.link_faces) == 2 and e.calc_face_angle() < math.radians(min(limits[f] for f in e.link_faces))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(MATERIAL)
    me.color_attributes.active_color_index = me.color_attributes.render_color_index = 0
    return me


def link(name, data, parent=None, loc=(0, 0, 0)):
    ob = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent, ob.location = parent, loc
    return ob


def smooth_joint(me):
    """Smooth shading over the secondary surface, and the same normals as the A01 hull on the joint, so that the
    shading does not break where the cab meets the hull."""
    color = me.color_attributes["Color"].data
    tint = [tuple(round(c) for c in color[p.loop_start].color) for p in me.polygons]
    faces = {}
    for p in me.polygons:
        for key in p.edge_keys:
            faces.setdefault(key, []).append(p)
    for e in me.edges:
        a, b = faces[e.key]
        if tint[a.index] == tint[b.index] and tint[a.index] in (GREEN, YELLOW) and a.normal.angle(b.normal) < math.radians(60):
            e.use_edge_sharp = False
    me.update()
    hull = bpy.data.objects["hull_A01"].data
    joint = {}
    for p in hull.polygons:
        for i in p.loop_indices:
            co = hull.vertices[hull.loops[i].vertex_index].co
            if abs(co.y - 4) < 0.01 and abs(p.normal.y) < 0.9:
                joint.setdefault(tuple(round(c, 2) for c in co), []).append(Vector(hull.corner_normals[i].vector))
    normals = [Vector(n.vector) for n in me.corner_normals]
    for p in me.polygons:
        for i in p.loop_indices:
            found = joint.get(tuple(round(c, 2) for c in me.vertices[me.loops[i].vertex_index].co))
            if found and abs(p.normal.y) < 0.9:
                normals[i] = max(found, key=normals[i].dot)
                continue
            co = me.vertices[me.loops[i].vertex_index].co
            if abs(co.y - 4) < 0.01 and abs(co.z - 1.1) < 0.01 and abs(co.x) < 1 and abs(p.normal.y) < 0.9:
                left, right = joint[(-1.0, 4.0, 1.1)][0], joint[(1.0, 4.0, 1.1)][0]      # hull shades this flat span as a curve
                normals[i] = left.lerp(right, (co.x + 1) / 2).normalized()
    me.normals_split_custom_set(normals)


# ── build ────────────────────────────────────────────────────────────────────
ONE_MESH = (hull_B, hull_C, hull_D, cab_B, cab_C, cab_D)      # make(tier) returns the whole part; no DECO shapes on top
SHAPES = {"hull": (hull_B, hull_C, hull_D), "cab": (cab_B, cab_C, cab_D), "engine": (engine_B, engine_C, engine_D),
          "wing": (wing_B, wing_C, wing_D), "nacelle": (nacelle_B, nacelle_C, nacelle_D)}
CHILD_MARK = {"cab": ("aft", "fore"), "engine": ("hull", "engine")}
turret_src = bpy.data.objects["turret_hull_A01_1"]
turret_hp_z = turret_src.children[0].location.copy()
built = []
for part, shapes in SHAPES.items():
    paired = part in ("wing", "nacelle")
    for letter, make in zip("ABCD", (None,) + shapes):
        base = make() if make and make not in ONE_MESH else []
        for tier in (1, 2, 3):
            vid = f"{letter}{tier:02d}"
            if letter == "A" and tier == 1:
                continue
            built.append((part, vid))
            spec = [e for group in DECO.get(f"{part}_{letter}", ())[:tier - 1] for e in group]
            for side in ("R", "L") if paired else ("",):
                name = f"{part}_{side}_{vid}" if paired else f"{part}_{vid}"
                if letter == "A":     # the hand-built part of this side, plus decoration
                    src = bpy.data.objects[f"{part}_{side}_A01" if paired else f"{part}_A01"].data
                    probe = [([tuple(v.co) if side != "L" else (-v.co.x, v.co.y, v.co.z) for v in src.vertices],
                              [tuple(p.vertices) for p in src.polygons], None, 0)]
                    deco = decorate(probe, spec, not paired)
                    ob = link(name, mesh_of(name, mirrored(deco) if side == "L" else deco, src))
                else:
                    shells = make(tier) if make in ONE_MESH else base + decorate(base, spec, not paired)
                    ob = link(name, mesh_of(name, mirrored(shells) if side == "L" else shells))
                    if make in ONE_MESH:
                        smooth_joint(ob.data)
                if part == "hull":
                    for mark in ("fore", "engine", "wing_l", "wing_r", "nacelle_l", "nacelle_r"):
                        link(f"Mount_{mark}__{name}", None, ob)
                    tree = BVHTree.FromPolygons([v.co for v in ob.data.vertices], [p.vertices for p in ob.data.polygons])
                    z = tree.ray_cast(Vector((0, 1.0, 20)), Vector((0, 0, -1)))[0].z
                    turret = link(f"turret_{name}_1", turret_src.data, ob, (0, 1.0, z - 0.02))
                    link(f"HardpointEmpty_turret_{name}_1_hp_1_OMF120", None, turret, turret_hp_z)
                else:
                    own = CHILD_MARK.get(part, ("hull",))[0]
                    link(f"Mount_{own}__{name}", None, ob)
bpy.ops.wm.save_mainfile(filepath=DIR + "kit.blend")

# ── ship.tres ────────────────────────────────────────────────────────────────
text = open(DIR + "ship.tres").read()


def value(key):
    return json.loads(re.search(rf"^{key} = (.*)$", text, re.M).group(1))


def put(key, data):
    global text
    text = re.sub(rf"^{key} = .*$", lambda m: f"{key} = {json.dumps(data)}", text, flags=re.M)


ids = [a + f"{t:02d}" for a in "ABCD" for t in (1, 2, 3)]
kit = value("kit")
for slot in kit["slots"]:
    slot["ids"] = ids
put("kit", kit)

turrets = [f"turret_hull_{i}_1_hp_1" for i in ids]
put("hardpoint_types", {t: "full_turret" for t in turrets})
put("turret_arcs", {t: 360 for t in turrets})
open(DIR + "ship.tres", "w").write(text)
runpy.run_path(os.path.dirname(__file__) + "/civic_stats.py", run_name="__main__")
print("BUILT", len(built), "parts")

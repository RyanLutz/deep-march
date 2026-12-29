"""Corsair Fleet Man-o'-War (capital ghost galleon). Builds content/ships/corsair_manowar/kit.blend from nothing and
writes ship.tres. Safe to run again.
    Blender -b --python pirate_corsair_manowar.py
Plan: docs/spec/system-shipgen/system-shipgen.md, "Pirate capital ships". One shape, one tier (A01) per slot.
Slots (kit order): hull, sterncastle (command tower of salvaged cockpit modules), engine, sail_l/r (solar arrays on
spars), bay_l/r (hangar docks with parked skiffs). A spaceship first: stepped armour hull of captured chunks, no deck.
Frame: +Y forward, +Z up, metres. RED rust plate, GREEN dark bare steel (class color_scheme), YELLOW lit, BLUE throat.
Guns are the game's weapon models on the HardpointEmpties: turret houses (large = twin), gun ports (hull flanks,
bow collars, bay sponsons).
Separate shells set into a part (audit exceptions): gun ports, spikes, gun barbettes, spine blocks, tower modules, antenna and
dish, engine barrels, array spars and panels, dock skiffs, clamp arms and end blocks.
"""
import json, math, os
import bpy, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sizes import omf, omf_parts

DIR = os.path.abspath(os.path.dirname(__file__) + "/../../../content/ships/corsair_manowar") + "/"
RED, GREEN, YELLOW, BLUE = (1, 0, 0, 1), (0, 1, 0, 1), (1, 1, 0, 1), (0, 0, 1, 1)
GUN_K = {"small": 1.0, "medium": 1.6, "large": 2.4}     # autocannon scale by mount size; the turret scales with it
CASEMATE_Y = (-14.2, -9.6)                              # broadside stations on the mid chunk

CASTLE = (0, -16.0, 4.0)        # command tower seat on the hull
STERN_Y = -26.0                 # engine seat
ARRAY = (8.6, -20.0, 1.0)       # solar spar root on the hull side
BAY_X, BAY_Y, BAY_Z = 8.0, 5.0, -3.2   # dock seat: hull waist, platform top


# ── mesh helpers ─────────────────────────────────────────────────────────────
def paint(color, faces, col):
    for f in faces:
        for loop in f.loops:
            loop[color] = col


def new_bm():
    bm = bmesh.new()
    return bm, bm.loops.layers.color.new("Color")


def loft(bm, color, rings, col=RED, painter=None, cap0=None, cap1=None):
    """A closed tube through rings of equal size. Returns {(row, segment): face}, caps."""
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    n, seg = len(vs[0]), {}
    for s in range(len(vs) - 1):
        for i in range(n):
            a, b = vs[s], vs[s + 1]
            f = seg[s, i] = bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
            paint(color, [f], (painter and painter(s, i)) or col)
    caps = bm.faces.new(vs[0][::-1]), bm.faces.new(vs[-1])
    paint(color, [caps[0]], cap0 or col)
    paint(color, [caps[1]], cap1 or col)
    bmesh.ops.recalc_face_normals(bm, faces=list(seg.values()) + list(caps))
    return seg, caps


def pull(bm, color, faces, col, move):
    """Extrude faces as one region. move(co) places the new vertices. Returns the cap faces."""
    faces = [f for f in faces if f.is_valid]
    geom = bmesh.ops.extrude_face_region(bm, geom=faces)["geom"]
    verts = [g for g in geom if isinstance(g, bmesh.types.BMVert)]
    caps = [g for g in geom if isinstance(g, bmesh.types.BMFace)]
    bmesh.ops.delete(bm, geom=[f for f in faces if f.is_valid], context="FACES")
    for v in verts:
        v.co = move(v.co.copy())
    paint(color, {f for v in verts for f in v.link_faces}, col)
    bm.normal_update()
    return caps


def plate(bm, color, face, col, inset=0.2, out=0.25):
    """An overlapping patch plate: the face stands out from the skin."""
    bm.normal_update()
    bmesh.ops.inset_individual(bm, faces=[face], thickness=inset, depth=0.0, use_even_offset=True)
    paint(color, [face], col)
    n = face.normal.copy()
    pull(bm, color, [face], col, lambda c: c + n * out)


def window(bm, color, faces, frame=0.3, depth=0.25):
    faces = [f for f in faces if f.is_valid]
    bm.normal_update()
    bmesh.ops.inset_individual(bm, faces=faces, thickness=frame, depth=0.0, use_even_offset=True)
    bmesh.ops.inset_individual(bm, faces=faces, thickness=0.03, depth=-depth, use_even_offset=True)
    paint(color, faces, YELLOW)


def rod(bm, color, a, b, r0, r1=None, col=RED, n=6, cap1=None):
    """A closed prism from a to b."""
    a, b = Vector(a), Vector(b)
    r1 = r0 if r1 is None else r1
    d = (b - a).normalized()
    u = d.orthogonal().normalized()
    w = d.cross(u)
    ring = lambda p, r: [p + (u * math.cos(t) + w * math.sin(t)) * r for t in (2 * math.pi * (i + .5) / n for i in range(n))]
    return loft(bm, color, [ring(a, r0), ring(b, r1)], col, cap1=cap1)


def box(bm, color, x0, x1, y0, y1, z0, z1, col=RED, top=0.0):
    """A box; `top` pulls the upper face in (a chamfered block)."""
    r = lambda z, k: [(x0 + k, y0 + k, z), (x1 - k, y0 + k, z), (x1 - k, y1 - k, z), (x0 + k, y1 - k, z)]
    return loft(bm, color, [r(z0, 0), r(z1, top)], col)


def spike(bm, color, base, direction, length, radius, hook=(0, 0, 0), col=GREEN):
    """A hooked blade spike, its root sunk into the hull."""
    base, d = Vector(base), Vector(direction).normalized()
    u = d.orthogonal().normalized()
    w = d.cross(u)
    ring = lambda p, r: [p + u * r, p + w * r * .55, p - u * r, p - w * r * .55]
    mid = base + d * length * .5 + Vector(hook) * .35
    loft(bm, color, [ring(base - d * .5, radius), ring(mid, radius * .65), ring(base + d * length + Vector(hook), radius * .06)], col)


def port(bm, color, at, direction, r, back, col=RED, lip=GREEN, r_in=None, n=8):
    """A gun port in one closed shell: armoured casemate body, a raised lip, a dark bore. `at` is the gun mount."""
    at, d = Vector(at), Vector(direction).normalized()
    u = d.orthogonal().normalized()
    w = d.cross(u)
    r_in = r_in or r * .5
    st = [(-back, r), (-.45, r), (-.05, r * .78), (.45, r * .78), (.45, r_in), (-.4, r_in)]
    rings = [[at + d * t + (u * math.cos(a) + w * math.sin(a)) * k
              for a in (2 * math.pi * (i + .5) / n for i in range(n))] for t, k in st]
    loft(bm, color, rings, col, painter=lambda s, i: lip if s >= 2 else None, cap1=lip)


def drum(bm, color, x, y, z0, z1, r, n=10, col=RED, top=GREEN):
    ring = lambda z, k: [(x + k * math.cos(2 * math.pi * i / n), y + k * math.sin(2 * math.pi * i / n), z) for i in range(n)]
    rings, band = [ring(z0, r * 1.15), ring(z1, r)], None
    if r >= 2.7:                                            # a barbette: rust armour collar at its foot
        zb = z0 + (z1 - z0) * .45
        rings[1:1] = [ring(zb, r * 1.15), ring(zb, r)]
        band = lambda s, i: RED if s < 2 else None
    loft(bm, color, rings, col, painter=band, cap1=top)


# ── hull: captured hull chunks welded end to end ─────────────────────────────
# (y, half width port, half width starboard, roof height). Steps in width and height mark the chunks.
HULL = [(-26, 8.2, 8.2, 3.0), (-18, 9.0, 9.0, 3.0), (-17.4, 13.2, 10.6, 4.0), (-12, 13.2, 10.6, 4.0),
        (-6.6, 13.2, 10.6, 4.0), (-6, 8.0, 8.0, 2.6), (-.5, 8.0, 8.0, 2.6), (5, 8.0, 8.0, 2.6), (10.5, 8.0, 8.0, 2.6),
        (16, 8.0, 8.0, 2.6), (16.6, 11.0, 11.0, 4.6), (22, 10.8, 10.8, 4.6), (26, 9.8, 9.8, 4.4), (26.6, 7.8, 7.8, 3.4),
        (32, 6.3, 6.3, 3.2), (36, 4.0, 4.0, 2.8)]


def hull_ring(y, wl, wr, d):
    low = -7.5 + max(0.0, y - 22) * 0.28

    def half(w):
        k = w / 10.0
        return [(1.8 * k, d + 1.0), (3.0 * k, d), (w * .72, d - .3), (w, d - 2.0), (w, -1.6), (w, -4.0),
                (w * .8, low + 1.8), (w * .45, low + .4), (1.2 * k, low)]
    return [(x, y, z) for x, z in half(wr)] + [(-x, y, z) for x, z in half(wl)[::-1]]


def hull(bm, color):
    # segments: 0 spine slope, 1 roof, 2 shoulder, 3 upper side, 4 side, 5 lower side, 6-7 bilge, 8 keel,
    # 9..16 mirror (k <-> 16 - k), 17 spine top.
    def chunk(s, i):
        y, k = HULL[s][0], min(i, 16 - i) if i < 17 else -1
        if -18 < y < -7:                                    # mid chunk: bare steel, rust roof
            return RED if (k in (1, 5)) != (9 <= i <= 16) else GREEN   # port: swapped
        if 16 < y < 26:                                     # bow chunk: rust with a steel flank
            return GREEN if k in (2, 3) or (i == 1 and y < 22) else RED
        if y >= 26:                                         # ram nose
            return GREEN if k in (1, 2, 5, 6) else RED
        return GREEN if k in (-1, 2) or i in (5, 6, 7) else RED
    seg, caps = loft(bm, color, [hull_ring(*s) for s in HULL], painter=chunk)
    # hangar mouths in the waist, lit
    rows = [i for i, st in enumerate(HULL) if -6 <= st[0] < 16]
    for sgn, ks in ((1, (3, 4)), (-1, (13, 12))):
        backs = pull(bm, color, [seg[r, k] for r in rows for k in ks], GREEN,
                     lambda c, s=sgn: c - Vector((s * 2.6, 0, 0)))
        window(bm, color, backs, 0.6, 0.3)
    # armour plates and windows, the same stations on both sides
    for k, rows, col, out in ((1, (2, 10, 13), GREEN, .45), (1, (3, 11), RED, .45), (2, (0, 3, 11), RED, .45),
                              (2, (2, 10, 13), GREEN, .45), (5, (0, 2, 3, 10, 11), RED, .4)):
        for r in rows:
            for kk in (k, 16 - k):
                swap = kk > 8 and r in (2, 3, 10, 11)                    # port repairs: other colour
                plate(bm, color, seg[r, kk], (RED if col == GREEN else GREEN) if swap else col, 0.3, out)
    window(bm, color, [seg[r, k] for r in (0, 2, 3, 11) for k in (3, 13)], 0.8, 0.25)
    # ram plate on the bow face
    bmesh.ops.inset_individual(bm, faces=[caps[1]], thickness=0.5, depth=0.0)
    pull(bm, color, [caps[1]], GREEN, lambda c: Vector((c.x * .8, c.y + 1.6, c.z * .85 - .2)))
    # the spiked ram
    spike(bm, color, (0, 36.5, -2.0), (0, 1, -.08), 8.0, 1.9, (0, 0, 1.6))
    for s in (1, -1):
        for x, y, z, dx, dy, dz, ln, r in (
                (3.0, 36.4, .6, .25, 1, -.1, 5.6, 1.1), (3.0, 35.4, 2.8, .35, 1, .15, 3.4, .7),
                (5.4, 33.0, -2.2, .7, .8, -.2, 6.6, 1.5), (6.0, 31.0, 1.4, .9, .6, .1, 3.8, .9),
                (7.8, 27.6, -2.6, 1, .5, -.25, 5.4, 1.4)):
            spike(bm, color, (s * x, y, z), (s * dx, dy, dz), ln, r, (0, 1.4, 0))
    for s in (1, -1):                                       # side blades, evenly spaced on the two broad chunks
        for y, x in ((-15.5, 10.4), (-12.0, 10.4), (-8.5, 10.4), (18.5, 10.8), (22.0, 10.6)):
            spike(bm, color, (s * (x + (2.5 if s < 0 and y < 0 else 0)), y, -2.6), (s, .2, -.3), 3.6, 1.0, (0, 1.0, 0))
    for s, w in ((1, 10.6), (-1, 13.2)):                     # broadside casemates on the two flanks of the mid chunk
        for y in CASEMATE_Y:
            port(bm, color, (s * (w + .9), y, .4), (s, 0, 0), 1.6, 2.4, r_in=.74)
    for s in (1, -1):                                        # spinal gun collars beside the ram
        port(bm, color, (s * 1.55, 38.0, 1.0), (0, 1, 0), 1.2, 2.6, col=GREEN, lip=RED, r_in=.72)
    # gun barbettes on the centreline, then the welded-on salvage in line with them
    drum(bm, color, 0, 21.0, 4.4, 6.4, 3.0, 10, GREEN, RED)
    drum(bm, color, 0, 4.0, 2.4, 6.4, 3.0, 10, GREEN, RED)
    for x0, x1, y0, y1, z0, z1, col, t in (
            (-2.2, 2.2, 9.0, 15.0, 2.6, 5.0, GREEN, .8), (-1.6, 1.6, 10.0, 14.0, 4.6, 6.0, RED, .5),
            (-1.8, 1.8, -6.0, -.5, 2.6, 4.6, GREEN, .5), (-1.4, 1.4, 25.0, 31.0, 3.2, 5.0, RED, .6)):
        box(bm, color, x0, x1, y0, y1, z0, z1, col, t)
    for s in (1, -1):
        for x0, x1, y0, y1, z0, z1, col, t in (
                (3.6, 6.6, 9.0, 15.0, 1.8, 3.8, RED, .6), (4.0, 7.0, 18.0, 24.0, 4.0, 5.8, GREEN, .8)):
            box(bm, color, *sorted((s * x0, s * x1)), y0, y1, z0, z1, col, t)
        for y in (-4.6, -2.8, -1.0):                                    # radiator ribs
            box(bm, color, *sorted((s * 4.6, s * 8.4)), y - .4, y + .4, 2.0, 3.4, GREEN, .25)
        rod(bm, color, (s * 3.4, -8.0, 4.0), (s * 3.4, 1.0, 2.9), .6, .6, GREEN, 6)     # feed conduits
        rod(bm, color, (s * 3.4, .6, 2.9), (s * 1.6, 3.0, 3.2), .6, .6, GREEN, 6)


# ── command tower (sterncastle slot): salvaged cockpit and bridge modules ────
def module(bm, color, cx, cy, z0, w, l, h, yaw, col, roof=None, canopy=True):
    """A captured cockpit: chamfered cabin, sloped nose with a lit canopy, a lit slit each side. +Y is its nose."""
    c, sn = math.cos(yaw), math.sin(yaw)
    ring = lambda y, k, top: [(cx + x * w / 2 * k * c - y * sn, cy + x * w / 2 * k * sn + y * c, z0 + z * h)
                              for x, z in ((.7, 0), (1, .25), (1, .65 * top), (.65, top), (-.65, top), (-1, .65 * top),
                                           (-1, .25), (-.7, 0))]
    st = [(-l / 2, .85, .9), (-l / 2 + 1.0, 1, 1), (l * .12, 1, 1), (l / 2, .6, .5)]
    seg, caps = loft(bm, color, [ring(*s) for s in st], col,
                     painter=lambda s, i: (roof or col) if i == 3 else None)
    slits = [seg[1, 1], seg[1, 5]]
    if canopy:
        slits += [seg[2, 3], seg[2, 2], seg[2, 4]]
    window(bm, color, slits, 0.35, 0.2)


def sterncastle(bm, color):
    # the base: the citadel block the modules are welded to
    ring = lambda z, w, yf, yb: [(x, y, z) for x, y in ((w - 2.2, yf), (w, yf - 2.2), (w, yb + 1.5), (w - 1.5, yb),
                                                        (-w + 1.5, yb), (-w, yb + 1.5), (-w, yf - 2.2), (-w + 2.2, yf))]
    seg, caps = loft(bm, color, [ring(-.8, 8.6, 4.4, -8.6), ring(2.0, 8.6, 4.4, -8.6), ring(3.0, 7.8, 3.8, -8.0),
                                 ring(4.0, 7.6, 3.6, -7.8)],
                     painter=lambda s, i: GREEN if s == 1 or (s == 0 and i in (2, 6)) else None, cap1=GREEN)
    window(bm, color, [seg[0, i] for i in (0, 1, 5, 7)], 0.5, 0.25)
    module(bm, color, 3.6, -2.8, 3.8, 5.8, 9.6, 3.4, 0.0, RED, GREEN)
    ring = lambda z, r: [(-3.6 + r * math.cos(math.pi * (i + .5) / 5), -2.8 + r * math.sin(math.pi * (i + .5) / 5), z)
                         for i in range(10)]
    seg, caps = loft(bm, color, [ring(3.8, 3.2), ring(5.2, 3.4), ring(6.8, 3.4), ring(8.0, 2.4)], GREEN, cap1=RED)
    window(bm, color, [seg[1, i] for i in range(10)], 0.45, 0.2)
    module(bm, color, 0.0, -5.4, 7.0, 7.0, 7.0, 3.2, 0.0, GREEN, None, False)
    module(bm, color, 0.0, -2.6, 9.6, 4.8, 8.6, 2.8, 0.0, RED, GREEN)
    for x in (5.4, -5.4):
        drum(bm, color, x, 2.6, 3.6, 5.4, 1.6, 10, GREEN, RED)
        rod(bm, color, (x * .7, -6.0, 6.0), (x * .7, -6.0, 12.4), .4, .15, GREEN)      # antenna pair
        box(bm, color, x * .7 - .35, x * .7 + .35, -6.35, -5.65, 12.1, 12.8, YELLOW, .1)
    drum(bm, color, 0, -5.8, 11.6, 13.2, 2.7, 10, GREEN, RED)       # top gun seat
    rod(bm, color, (0, -7.8, 3.0), (0, -10.6, 7.0), .4, .4, GREEN)  # salvaged dish, astern
    rod(bm, color, (0, -10.5, 6.9), (0, -11.2, 7.8), .5, 2.3, GREEN, 10, cap1=RED)



# Corsair engine shapes: square, octagon, long rectangle. An outline is f(inset) -> [(x, z)].
def rect(hw, hh):
    return lambda t: [(hw - t, hh - t), (-hw + t, hh - t), (-hw + t, -hh + t), (hw - t, -hh + t)]


def octagon(r):
    return lambda t: [((r - t) * 1.08 * math.cos(math.pi * (i + .5) / 4), (r - t) * 1.08 * math.sin(math.pi * (i + .5) / 4))
                      for i in range(8)]


def nozzle(bm, color, shape, x, z, y0, y1, col=RED, band=GREEN, wall=.55):
    """An open engine from y0 aft to y1: collar band, a lip, a sunk dark throat with a blue bottom."""
    L = y0 - y1
    st = [(y0, .3), (y0 - L * .4, .3), (y0 - L * .44, 0), (y1 + L * .2, 0), (y1 + L * .18, -.25), (y1, -.25),
          (y1, wall), (y1 + .47, wall + .1)]
    loft(bm, color, [[(x + a, y, z + c) for a, c in shape(t)] for y, t in st], col,
         painter=lambda s, i: band if s in (2, 4, 5) else GREEN if s == 6 else None, cap1=BLUE)


def engine(bm, color):
    base = hull_ring(*HULL[0])
    rings = [[(x, 0.0, z) for x, y, z in base]]
    for y, kx, kz in ((-2.5, .96, .95), (-5.5, .82, .72)):
        rings.append([(x * kx, y, -1.5 + (z + 1.5) * kz) for x, y_, z in base])
    seg, caps = loft(bm, color, rings, GREEN, painter=lambda s, i: RED if i in (3, 4, 12, 13) else None)
    for k, col in ((1, RED), (6, GREEN), (10, GREEN), (15, RED)):
        plate(bm, color, seg[1, k], col, 0.2, 0.3)
    for x in (-2.3, 2.3):                                    # 2 x 2 block of square drives
        for z in (.1, -4.3):
            nozzle(bm, color, rect(2.15, 2.15), x, z, -3.0, -13.0)
    nozzle(bm, color, rect(5.4, 1.15), 0.0, 3.35, 0.6, -8.0, col=GREEN, band=RED, wall=.45)   # stern gallery slot
    for s in (1, -1):                                       # octagon side pods, uneven: captured from two ships
        if s > 0:
            nozzle(bm, color, octagon(2.5), 10.4, 0.4, 6.0, -11.5)
        else:
            nozzle(bm, color, octagon(3.0), -10.8, -0.8, 6.0, -15.0, col=GREEN, band=RED, wall=.7)
        box(bm, color, *sorted((s * 7.6, s * 9.6)), -2.0, 4.0, -.4, 1.2, GREEN)    # struts of the outer pods
        rod(bm, color, (s * 10.2, 5.0, 0.4), (s * 9.0, 9.0, -.6), 1.0, .4, GREEN)


# ── solar array (right side; origin at the spar root, grows +X, swept aft and raised) ──
def spar_at(u):
    return Vector((u, -.36 * u, .28 * u))


def panel(bm, color, u0, u1, v0, v1, lit, frame=GREEN, cell=RED):
    """A solar panel on the spar plane: v = fore/aft of the spar. A steel frame with a grid of cells."""
    nu, nv = 2, 3
    pt = lambda i, j, dz: spar_at(u0 + (u1 - u0) * i / nu) + Vector((0, v0 + (v1 - v0) * j / nv, dz))
    top = [[bm.verts.new(pt(i, j, .2)) for j in range(nv + 1)] for i in range(nu + 1)]
    bot = [[bm.verts.new(pt(i, j, -.2)) for j in range(nv + 1)] for i in range(nu + 1)]
    cells, others = [], []
    for i in range(nu):
        for j in range(nv):
            cells.append(bm.faces.new((top[i][j], top[i + 1][j], top[i + 1][j + 1], top[i][j + 1])))
            others.append(bm.faces.new((bot[i][j], bot[i][j + 1], bot[i + 1][j + 1], bot[i + 1][j])))
    rim = ([(i, 0) for i in range(nu + 1)] + [(nu, j) for j in range(1, nv + 1)]
           + [(i, nv) for i in range(nu - 1, -1, -1)] + [(0, j) for j in range(nv - 1, 0, -1)])
    for k, (i, j) in enumerate(rim):
        ii, jj = rim[(k + 1) % len(rim)]
        others.append(bm.faces.new((top[i][j], bot[i][j], bot[ii][jj], top[ii][jj])))
    paint(color, cells + others, frame)
    bmesh.ops.recalc_face_normals(bm, faces=cells + others)
    bm.normal_update()
    bmesh.ops.inset_individual(bm, faces=cells, thickness=0.3, depth=0.0, use_even_offset=True)
    paint(color, cells, cell)
    paint(color, [cells[i] for i in lit], YELLOW)


def sail(bm, color, side):
    rod(bm, color, spar_at(-.4), spar_at(20.6), 1.0, .5, GREEN, 8)
    for n, (u0, u1, fore, aft) in enumerate(((3.4, 8.8, 6.8, -6.8), (9.4, 14.8, 7.4, -6.4), (15.4, 20.0, 5.8, -5.6))):
        kind = {"frame": GREEN, "cell": GREEN} if side == "L" and n == 1 else {}      # captured replacement
        panel(bm, color, u0, u1, .7, fore + (2.4 if kind else 0), () if kind else (1,), **kind)
        if not (side == "L" and n == 2):                                            # lost, never replaced
            panel(bm, color, u0, u1, aft - (2.0 if kind else 0), -.7, (), **kind)
        for u in (u0 + .2, u1 - .2):
            p = spar_at(u)
            rod(bm, color, p + Vector((0, aft + .2, 0)), p + Vector((0, fore - .2, 0)), .3, .3, GREEN, 4)
        p = spar_at((u0 + u1) / 2)
        box(bm, color, p.x - .6, p.x + .6, p.y - .7, p.y + .7, p.z - .3, p.z + .9, YELLOW, .2)
    spike(bm, color, spar_at(20.4), spar_at(1), 3.0, .7)
    p = spar_at(10)
    rod(bm, color, (-.7, -4.5, -.8), p, .4, .3, GREEN)          # brace back to the hull


# ── hangar dock (right side; origin on the hull waist at platform height) ────
def pad_colour(x, y):
    """Flush markings of the dock floor: two berths, lit corner brackets, a centre cross, edge lights."""
    if 13.2 < x < 14.0 and any(abs(y - c) < .5 for c in (-8.4, -5.6, -2.8, 0.0, 2.8, 5.6, 8.4)):
        return YELLOW
    for c in (-5.6, 5.6):
        dx, dy = abs(x - 7.2), abs(y - c)
        if dx < 5.0 and dy < 4.4:
            if dx > 4.6 or dy > 4.0:
                return YELLOW if dx > 2.6 and dy > 2.0 else RED
            if (dx < .25 and dy < 1.8) or (dy < .25 and dx < 1.8):
                return RED
    return GREEN


def bay(bm, color, side):
    xs = [-2.8, 1.0, 2.2, 2.6, 4.6, 5.4, 6.95, 7.45, 9.0, 9.8, 11.8, 12.2, 13.2, 14.0, 14.4]
    ys = {-11.4, 11.4}
    for c in (-5.6, 5.6):
        ys |= {round(c + s * v, 2) for s in (1, -1) for v in (4.4, 4.0, 2.0, 1.8, .25)}
    ys |= {round(c + s * .5, 2) for c in (-2.8, 0.0, 2.8) for s in (1, -1)}
    ys = sorted(ys)
    top = [[bm.verts.new((x, y, 0)) for y in ys] for x in xs]
    for i, j, s in ((-1, -1, -1), (-1, 0, 1)):                     # clipped outer corners
        top[i][j].co.x -= 1.4
        top[i][j].co.y += s * 1.4
    cells = []
    for i in range(len(xs) - 1):
        for j in range(len(ys) - 1):
            f = bm.faces.new((top[i][j], top[i + 1][j], top[i + 1][j + 1], top[i][j + 1]))
            paint(color, [f], pad_colour((xs[i] + xs[i + 1]) / 2, (ys[j] + ys[j + 1]) / 2))
            cells.append(f)
    edge = ([top[i][0] for i in range(len(xs))] + [top[-1][j] for j in range(1, len(ys))]
            + [top[i][-1] for i in range(len(xs) - 2, -1, -1)] + [top[0][j] for j in range(len(ys) - 2, 0, -1)])
    low = [bm.verts.new((v.co.x * .9 if v.co.x > 0 else v.co.x, v.co.y * .92, -1.6)) for v in edge]
    for k in range(len(edge)):
        n = (k + 1) % len(edge)
        cells.append(bm.faces.new((edge[k], low[k], low[n], edge[n])))
        paint(color, [cells[-1]], RED)
    cells.append(bm.faces.new(low[::-1]))
    paint(color, [cells[-1]], GREEN)
    bmesh.ops.recalc_face_normals(bm, faces=cells)
    # clamp arms folded flat along the pad edges, a pair to each berth
    for y in (-10.7, -.6, .6, 10.7):
        drum(bm, color, 2.0, y, -.1, .9, .5, 6, GREEN, RED)
        box(bm, color, 2.0, 7.4, y - .28, y + .28, .1, .65, GREEN, .08)
        box(bm, color, 7.2, 8.8, y - .42, y + .42, -.05, .8, RED, .12)
    # fore and aft end blocks: the fore one carries the turret
    for y0, y1, x1, h in ((10.6, 15.2, 10.4, 3.4), (-14.2, -10.8, 6.0, 2.2)):
        lo = [(-1.5, y0, -2.0), (x1 - 1.0, y0, -2.0), (x1 - 1.0, y1, -2.0), (-1.5, y1, -2.0)]
        mid = [(-1.5, y0, .6), (x1, y0 + .3, .6), (x1, y1 - .3, .6), (-1.5, y1, .6)]
        hi = [(-1.5, y0 + .3, h), (x1 - 1.0, y0 + .5, h), (x1 - 1.0, y1 - .5, h), (-1.5, y1 - .3, h)]
        s2, c2 = loft(bm, color, [lo, mid, hi], GREEN)
        plate(bm, color, c2[1], RED, 0.4, 0.25)
    port(bm, color, (7.4, 15.5, -.1), (0, 1, 0), 1.45, 2.6, r_in=.74)           # forward gun under the turret
    spike(bm, color, (9.6, 13.6, -.8), (1, .5, -.2), 3.6, .8)
    spike(bm, color, (5.2, -13.6, -.8), (.7, -1, -.2), 3.6, .8)


# ── Blender objects ──────────────────────────────────────────────────────────
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0

MATERIAL = bpy.data.materials.new("corsair_vertex_colour")
MATERIAL.use_nodes = True
attr = MATERIAL.node_tree.nodes.new("ShaderNodeVertexColor")
attr.layer_name = "Color"
MATERIAL.node_tree.links.new(attr.outputs["Color"], MATERIAL.node_tree.nodes["Principled BSDF"].inputs["Base Color"])


def mesh_of(name, bm, mirror=False):
    open_edges = [e for e in bm.edges if len(e.link_faces) != 2]
    assert not open_edges, f"{name}: {len(open_edges)} open edges"
    if mirror:
        for v in bm.verts:
            v.co.x = -v.co.x
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    bm.normal_update()
    bent = [f for f in bm.faces if len(f.verts) > 3 and
            max(abs((v.co - f.calc_center_median()).dot(f.normal)) for v in f.verts) > 0.04]
    if bent:
        bmesh.ops.triangulate(bm, faces=bent, quad_method="SHORT_EDGE")
    bm.normal_update()
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = e.calc_face_angle(0.0) < math.radians(37)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(MATERIAL)
    me.color_attributes.active_color_index = me.color_attributes.render_color_index = 0
    return me


def link(name, data, parent=None, loc=(0, 0, 0), yaw=0.0):
    ob = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent, ob.location = parent, Vector(loc)
    ob.rotation_euler.z = yaw
    return ob


def turret_mesh(size):
    """Scrap gun house: base ring, a faceted armour house with patch plates, a slab mantlet and a sleeve per gun.
    Built at small-gun size and scaled with the gun. +Y is the front; the barrels are the game's weapon models."""
    k = GUN_K[size]
    bm, color = new_bm()
    V = lambda x, y, z: (x * k, y * k, z * k)
    circle = lambda r, z, n=12: [V(r * math.cos(2 * math.pi * (i + .5) / n), r * math.sin(2 * math.pi * (i + .5) / n), z)
                                 for i in range(n)]
    loft(bm, color, [circle(1.22, 0), circle(1.22, .14), circle(1.05, .28)], GREEN)          # base ring
    prof = [(1.0, 0), (1.0, .45), (.82, .85), (.55, 1.0), (-.55, 1.0), (-.82, .85), (-1.0, .45), (-1.0, 0)]
    st = [(-1.55, .75, .95), (-1.1, 1.28, 1.34), (.45, 1.28, 1.3), (.95, 1.08, 1.18)]        # y, half width, roof
    seg, caps = loft(bm, color, [[V(w * px, y, .2 + (top - .2) * pz) for px, pz in prof] for y, w, top in st])
    plate(bm, color, seg[1, 3], GREEN, .14 * k, .08 * k)                                     # hammered-on repairs
    plate(bm, color, seg[1, 1], GREEN, .1 * k, .09 * k)
    plate(bm, color, seg[1, 5], RED, .2 * k, .06 * k)
    twin = size == "large"
    mx = 1.08 if twin else .68
    face = lambda y, x, z0, z1, c: [V(-x + c, y, z0), V(x - c, y, z0), V(x, y, z0 + c), V(x, y, z1 - c),
                                    V(x - c, y, z1), V(-x + c, y, z1), V(-x, y, z1 - c), V(-x, y, z0 + c)]
    loft(bm, color, [face(.7, mx, .24, 1.3, .16), face(1.12, mx, .24, 1.3, .16), face(1.22, mx - .12, .34, 1.2, .14)],
         GREEN)                                                                              # mantlet
    for gx in ((-.56, .56) if twin else (0.0,)):
        port(bm, color, V(gx, 1.2, .76) , (0, 1, 0), .5 * k, .2 * k, col=RED, lip=RED, r_in=.43 * k)
    ring = lambda z, r: [V(-.45 + r * math.cos(2 * math.pi * i / 8), -.6 + r * math.sin(2 * math.pi * i / 8), z)
                         for i in range(8)]
    loft(bm, color, [ring(1.2, .4), ring(1.52, .34)], GREEN, cap1=RED)                       # commander's hatch
    if size != "small":                                                                      # salvaged rangefinder
        rod(bm, color, V(-1.55, -.05, 1.16), V(1.55, -.05, 1.16), .14 * k, .14 * k, GREEN, 6)
        for x in (-1.55, 1.55):
            box(bm, color, (x - .2) * k, (x + .2) * k, -.3 * k, .25 * k, .92 * k, 1.4 * k, GREEN, .07 * k)
    return mesh_of("turret_" + size, bm)


TURRETS = {s: turret_mesh(s) for s in ("small", "medium", "large")}


def guns(mid, size, kind):
    """(hardpoint id, x offset in the turret) per gun: large turrets are twins."""
    if kind == "turret" and size == "large":
        return [(mid, -.56 * GUN_K[size]), (mid + "_b", .56 * GUN_K[size])]
    return [(mid, 0.0)]


def top_z(part_ob, x, y):
    tree = BVHTree.FromPolygons([v.co for v in part_ob.data.vertices], [p.vertices for p in part_ob.data.polygons])
    return tree.ray_cast(Vector((x, y, 60)), Vector((0, 0, -1)))[0].z


# part -> mounts: (id, kind, size, x, y, z (None = on top), yaw degrees). Right side; the left mirrors x and yaw.
MOUNTS = {
    "hull": [("hull_full_1", "turret", "large", 0, 21.0, None, 0), ("hull_full_2", "turret", "large", 0, 4.0, None, 0),
             ("hull_fixed_1", "socket", "medium", -1.55, 38.0, 1.0, 0), ("hull_fixed_2", "socket", "medium", 1.55, 38.0, 1.0, 0)]
            + [(f"hull_{side}{n}_fixed", "socket", "medium", x, y, .4, yaw)
               for side, x, yaw in (("r", 11.5, -90), ("l", -14.1, 90)) for n, y in enumerate(CASEMATE_Y, 1)],
    "sterncastle": [("sterncastle_full", "turret", "large", 0, -5.8, None, 0),
                    ("sterncastle_partial_1", "turret", "small", -5.4, 2.6, None, 45),
                    ("sterncastle_partial_2", "turret", "small", 5.4, 2.6, None, -45)],
    "bay": [("bay_{s}_partial", "turret", "medium", 7.2, 12.9, None, -90),
            ("bay_{s}_fixed", "socket", "medium", 7.4, 15.5, -.1, 0)],
}
BUILD = {"hull": hull, "sterncastle": sterncastle, "engine": engine, "sail": sail, "bay": bay}
SEAT = {"sterncastle": CASTLE, "engine": (0, STERN_Y, 0), "sail_r": ARRAY, "sail_l": (-ARRAY[0], ARRAY[1], ARRAY[2]),
        "bay_r": (BAY_X, BAY_Y, BAY_Z), "bay_l": (-BAY_X, BAY_Y, BAY_Z)}
SIDED = ("sail", "bay")

for part, make in BUILD.items():
    for side in ("R", "L") if part in SIDED else ("",):
        name = f"{part}_{side}_A01" if side else f"{part}_A01"
        bm, color = new_bm()
        make(bm, color, side) if side else make(bm, color)
        ob = link(name, mesh_of(name, bm, side == "L"))
        if part == "hull":
            for mark, at in SEAT.items():
                link(f"Mount_{mark}__{name}", None, ob, at)
        else:
            link(f"Mount_hull__{name}", None, ob)
        sgn = -1 if side == "L" else 1
        for mid, kind, size, x, y, z, yaw in MOUNTS.get(part, []):
            mid, x, yaw = mid.format(s=side.lower()), x * sgn, math.radians(yaw * sgn)
            if kind == "turret":
                k = GUN_K[size]
                z = top_z(ob, x, y) - 0.02
                t = link(f"turret_{mid}__{name}", TURRETS[size], ob, (x, y, z), yaw)
                for gid, gx in guns(mid, size, kind):
                    link(f"HardpointEmpty_{gid}_{omf(size)}__{name}", None, t, (gx, 1.2 * k, .76 * k))
            else:
                link(f"HardpointEmpty_{mid}_{omf(size)}__{name}", None, ob, (x, y, z), yaw)
os.makedirs(DIR, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=DIR + "kit.blend")


# ── ship.tres ────────────────────────────────────────────────────────────────
def slot(name, categories):
    return {"id": name, "categories": categories.split()}


def entry(part, hp, mass, power, price, module_slots=(), **stats):
    out = {"kind": "corsair", "tier": 1, "hp": hp, "mass": mass, "power_draw": power, "price": price, **stats}
    if module_slots:
        out["module_slots"] = list(module_slots)
    mounts = MOUNTS.get(part.split("_")[0], [])
    if mounts:
        side = part.split("_")[1].lower() if part.split("_")[0] in SIDED else ""
        out["hardpoints"] = {gid: m[2] for m in mounts for gid, _ in guns(m[0].format(s=side), m[2], m[1])}
    return out


stats = {
    "hull_A01": entry("hull", 700, 3200, 14, 42000, [slot("hull_shield", "shield"), slot("hull_shield_2", "shield"),
                      slot("hull_cargo", "cargo"), slot("hull_utility", "utility")], power_capacity=60),
    "sterncastle_A01": entry("sterncastle", 260, 900, 8, 18000, [slot("sterncastle_sensor", "sensor jammer_medium jammer_large"),
                             slot("sterncastle_utility", "utility")], power_capacity=30),
    "engine_A01": entry("engine", 260, 1500, 24, 22000, [slot("engine_boost", "boost")], thruster_force=420000),
    "sail_R_A01": entry("sail_R", 60, 120, 1, 6000, power_regen=14, max_torque=4000),
    "sail_L_A01": entry("sail_L", 60, 120, 1, 6000, [slot("sail_utility", "utility")], power_regen=14, max_torque=4000),
    "bay_R_A01": entry("bay_R", 150, 500, 4, 8000, cargo_volume=120),
    "bay_L_A01": entry("bay_L", 150, 500, 4, 8000, [slot("bay_cargo", "cargo")], cargo_volume=120),
}
weapon_ids = [w for e in stats.values() for w in e.get("hardpoints", {})]
size_of = {w: z for e in stats.values() for w, z in e.get("hardpoints", {}).items()}
GUN = {"small": "autocannon-small", "medium": "autocannon-medium", "large": "autocannon-large"}
power = sum(e["power_draw"] for e in stats.values()) + 6 * len(weapon_ids) + 16
assert power <= 240, power
TYPE = {"full": "full_turret", "partial": "partial_turret", "gimbal": "gimbal", "fixed": "fixed"}
types = {w: TYPE[next(t for t in reversed(w.split("_")) if t in TYPE)] for w in weapon_ids}
ids = ["A01"]
slots = [{"parts": {p: p + "_%s"}, "ids": ids} for p in ("hull", "sterncastle", "engine")]
slots += [{"parts": {p + "_l": p + "_L_%s", p + "_r": p + "_R_%s"}, "ids": ids} for p in SIDED]
data = {
    "color_scheme": {"primary": "#8a4636", "secondary": "#6c7480"},   # rust and dark bare steel
    "base_stats": {"cargo_volume": 250, "hp": 600, "mass": 3000, "max_speed": 160, "linear_drag": 0.6,
                   "angular_drag": 3, "steering_brake": 0.5, "alignment_drag_base": 0.3, "thruster_force": 340000,
                   "torque_thrust_ratio": 0.28, "gyration_radius": 1.6, "max_torque": 60000, "power_capacity": 400,
                   "power_regen": 50},
    "part_stats": omf_parts(stats),
}
tail = {
    "hardpoint_types": types,
    "turret_arcs": {w: (360 if t == "full_turret" else 120) for w, t in types.items() if t.endswith("turret")},
    "default_loadout": {"weapons": {w: GUN[size_of[w]] for w in weapon_ids},
                        "fire_groups": {w: [1] for w in weapon_ids},
                        "core": "core_civic_large", "modules": {"hull_shield": "shield_standard"}},
    "kit": {"parts_file": "kit.blend", "slots": slots,
            "joins": [[c, "hull", "Mount_" + c, "Mount_hull"] for c in SEAT], "centre": True},
    "variants": {"corsair_manowar_a": {"display_name": "Man-o'-War", "rarity": "rare", "kit_id": "kit:A01-A01-A01-A01-A01"}},
    "assets": {},
    "effects": {"explosion": {"id": "explosion", "scale": 3.5}, "shield_hit": "shield_ripple"},
}
dump = lambda d: "".join(f"{k} = {json.dumps(v)}\n" for k, v in d.items())
base_price = sum(e["price"] for e in stats.values())
open(DIR + "ship.tres", "w").write(f'''[gd_resource type="Resource" load_steps=2 format=3]

[ext_resource type="Script" path="res://core/resources/ShipDefinition.gd" id="1"]

[resource]
script = ExtResource("1")
ship_class = "corsair_manowar"
display_name = "Man-o'-War"
class_type = "capital"
size_class = &"frigate"
base_value = {base_price}
description = "Corsair Fleet dreadnought, a salvaged ghost galleon: spiked ram, welded hull chunks, command tower, solar arrays and open hangar docks."
{dump(data)}core_size = "large"
{dump(tail)}''')
pts = [o.matrix_world @ Vector(c) for o in bpy.data.objects if o.type == "MESH" and o.parent is None
       for c in o.bound_box]
tris = sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == "MESH" for p in o.data.polygons)
bpy.context.view_layer.update()
box_ = []
for o in bpy.data.objects:
    if o.type == "MESH" and not o.parent:
        at = Vector(SEAT.get(o.name.rsplit("_A01", 1)[0].lower(), (0, 0, 0)))
        box_ += [Vector(c) + at for c in o.bound_box]
print("BUILT mounts", weapon_ids, "tris", tris, "power", power,
      "size", [round(max(p[i] for p in box_) - min(p[i] for p in box_), 1) for i in range(3)])

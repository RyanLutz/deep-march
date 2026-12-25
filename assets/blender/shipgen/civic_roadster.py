"""Civic Transit Union Roadster (fighter): a sports car of space, 12 to 14 m.
Builds content/ships/civic_roadster/kit.blend from nothing and writes ship.tres. Safe to run again.
Plan: docs/spec/system-shipgen/system-shipgen.md, "Civic Transit Union classes".
Slots (kit order): hull (fuselage with its own nose and canopy), engine (aft centre), flank L/R (fore sides),
tail L/R (aft sides), spine (top, behind the canopy). A part id is <shape A-C><tier 01-03>.
A shape letter is one role in every slot: A patrol, B interceptor, C enforcer.
    Blender -b --python civic_roadster.py
"""
import json, math, os
import bpy, bmesh
from mathutils import Vector

DIR = os.path.abspath(os.path.dirname(__file__) + "/../../../content/ships/civic_roadster") + "/"
RED, GREEN, YELLOW, BLUE = (1, 0, 0, 1), (0, 1, 0, 1), (1, 1, 0, 1), (0, 0, 1, 1)
SHARP = 30
STRIPE = (0, 1, 14, 15)     # racing stripe on the roof, continuous from the nose to the tail
PIN = (4, 11)               # pinstripe on the chine, continuous too
AFT = -2.5                  # hull / engine joint face
Z0 = 0.78                   # height of the aft deck (the spine seat)
FLANK_AT = (1.0, 1.4, 0.0)  # seats on the hull side, buried in the flank
TAIL_AT = (1.0, -1.5, 0.0)
SPINE_AT = (0.0, -1.5, Z0)
SIZES = ("small", "medium", "large")
GUN = {"small": 1.0, "medium": 1.45, "large": 2.0}         # port size
TURRET_W = {"small": 1.2, "medium": 1.6, "large": 3.2}     # turret width


def size_of(base, tier):
    """Tier 3 makes the main gun mount one size larger (a small core takes nothing above medium)."""
    return SIZES[min(SIZES.index(base) + (tier == 3), 1)]


# station: (y, half width, top, top half width, shoulder x, shoulder z, chine z, bottom)
def S(y, w, top, r, sx=1.08, sz=0.5, cz=0.02, lo=-0.66):
    return (y, w, top, r, sx, sz, cz, lo)


JA = S(AFT, 1.55, 0.70, 0.65, 1.08, 0.50, 0.02, -0.65)
DECK1 = (-2.1, 0.78, 0.62)      # the aft deck: the same top at every hull
DECK2 = (-0.6, 0.80, 0.60)


# ── mesh helpers ─────────────────────────────────────────────────────────────
def section(st):
    y, w, top, r, sx, sz, cz, lo = st
    right = [(0, top), (r * 0.55, top - 0.02), (r, top - 0.09), (sx, sz), (w, cz), (w * 0.97, cz - 0.16),
             (w * 0.76, lo + 0.06), (w * 0.4, lo), (0, lo)]
    return [(x, y, z) for x, z in right + [(-x, z) for x, z in right[-2:0:-1]]]


def paint(color, faces, col):
    for f in faces:
        for loop in f.loops:
            loop[color] = col


def loft(rings, colour_of, caps=True):
    """Closed tube through rings of equal size. Returns bm, color layer, {(row, side): face}, vertex rings."""
    bm = bmesh.new()
    color = bm.loops.layers.color.new("Color")
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    n, seg = len(rings[0]), {}
    for s in range(len(rings) - 1):
        for i in range(n):
            a, b = vs[s], vs[s + 1]
            seg[s, i] = bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
            paint(color, [seg[s, i]], colour_of(s, i))
    if caps:
        paint(color, [bm.faces.new(vs[0][::-1]), bm.faces.new(vs[-1])], RED)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm, color, seg, vs


def merge(a, b):
    """Copy the shell b into a (they may cross each other: one mesh, two extrusions)."""
    ca, cb = a.loops.layers.color["Color"], b.loops.layers.color["Color"]
    m = {v: a.verts.new(v.co) for v in b.verts}
    for f in b.faces:
        nf = a.faces.new([m[v] for v in f.verts])
        for new, old in zip(nf.loops, f.loops):
            new[ca] = old[cb]
    b.free()
    return a


def recess(bm, color, faces, frame=0.05, depth=0.04, pane=YELLOW, edge=GREEN, step=0.012):
    """A frame, then a steep step down to a pane (glass, or a vent)."""
    for thickness, deep in ((frame, 0.0), (step, -depth)):
        paint(color, faces, edge)
        bm.normal_update()
        bmesh.ops.inset_region(bm, faces=faces, thickness=thickness, depth=deep, use_even_offset=True)
    paint(color, faces, pane)


def body(stations):
    return loft([section(s) for s in stations], lambda s, i: GREEN if i in STRIPE + PIN else RED)


def end_face(bm, n, top=True):
    """The n-sided cap at the far (top) or near end in y."""
    caps = [f for f in bm.faces if len(f.verts) == n]
    return (max if top else min)(caps, key=lambda f: f.calc_center_median().y)


def port(bm, color, face, out, taper=0.8, pit=True, frame=0.05, depth=0.22):
    """Gun port on an end face: a short collar in the secondary colour, then a recessed muzzle.
    Returns the centre of the muzzle."""
    bm.normal_update()
    sign = 1 if face.normal.y > 0 else -1
    new = bmesh.ops.extrude_discrete_faces(bm, faces=[face])["faces"][0]
    c = new.calc_center_median()
    for v in new.verts:
        v.co = c + (v.co - c) * taper + Vector((0, sign * out, 0))
    paint(color, {f for v in new.verts for f in v.link_faces if f != new}, GREEN)
    centre = new.calc_center_median()
    if pit:
        recess(bm, color, [new], frame, depth, RED, GREEN)
    else:
        paint(color, [new], GREEN)
    return centre


def grow(bm, faces, move):
    """Extrude a region of faces out of the body (the old faces go, the walls join the body). `move(v, centre)` places each new point.
    Returns the new top faces and the new wall faces."""
    geom = bmesh.ops.extrude_face_region(bm, geom=faces)["geom"]
    verts = [g for g in geom if isinstance(g, bmesh.types.BMVert)]
    new = [g for g in geom if isinstance(g, bmesh.types.BMFace)]
    bmesh.ops.delete(bm, geom=[f for f in faces if f.is_valid], context="FACES")
    centre = sum((v.co for v in verts), Vector()) / len(verts)
    for v in verts:
        move(v, centre)
    bm.normal_update()
    return new


def fit(face, x, z, rx, rz, y):
    """Put the points of a face on an ellipse in the plane y (the same mapping as the nozzle)."""
    centre = sum((v.co for v in face.verts), Vector()) / len(face.verts)
    angles = [math.atan2(v.co.z - centre.z, v.co.x - centre.x) for v in face.verts]
    n = len(angles)
    turn = 1 if sum((angles[(k + 1) % n] - angles[k] + math.pi) % (2 * math.pi) - math.pi for k in range(n)) > 0 else -1
    steps = [turn * k * 2 * math.pi / n for k in range(n)]
    start = math.atan2(sum(math.sin(a - s) for a, s in zip(angles, steps)), sum(math.cos(a - s) for a, s in zip(angles, steps)))
    for v, st in zip(face.verts, steps):
        v.co = (x + rx * math.cos(start + st), y, z + rz * math.sin(start + st))


def sring(cx, cz, rx, rz, y, n=12, p=0.8):
    """A rounded-square ring in the plane y."""
    out = []
    for k in range(n):
        a = math.pi / 2 - 2 * math.pi * k / n
        c, s = math.cos(a), math.sin(a)
        out.append((cx + rx * math.copysign(abs(c) ** p, c), y, cz + rz * math.copysign(abs(s) ** p, s)))
    return out


def pod(stations, green=(0,), p=0.8):
    """A body along y. station: (y, centre x, centre z, half width, half height). Ring 0 is the top, going clockwise
    seen from behind: 3 is the outer side (right), 6 the bottom, 9 the inner side."""
    return loft([sring(cx, cz, rx, rz, y, 12, p) for y, cx, cz, rx, rz in stations],
                lambda s, i: GREEN if i in green and s >= 1 else RED)


def zloft(stations, colour=RED, n=12):
    """A body along z. station: (z, centre x, centre y, half x, half y): drums, pedestals, fins."""
    rings = [[(cx + rx * math.cos(2 * math.pi * k / n), cy + ry * math.sin(2 * math.pi * k / n), z) for k in range(n)]
             for z, cx, cy, rx, ry in stations]
    return loft(rings, lambda s, i: colour)


def fin_loft(x0, stations, colour=GREEN):
    """A thin fin along z. station: (z, leading y, trailing y, thickness)."""
    rings = []
    for z, lead, trail, t in stations:
        c = lead - trail
        rings.append([(x0, lead, z), (x0 + t / 2, lead - c * 0.2, z), (x0 + t / 2, trail + c * 0.25, z), (x0, trail, z),
                      (x0 - t / 2, trail + c * 0.25, z), (x0 - t / 2, lead - c * 0.2, z)])
    return loft(rings, lambda s, i: colour)


def wing(stations, raise_h=0.0):
    """Loft along the span. station: (x, leading y, trailing y, z, thickness). A positive raise_h bends the tip up."""
    x, lead, trail, z, t = stations[-1]
    chord = lead - trail
    if raise_h:
        h = raise_h
        stations = stations + [(x + 0.22, lead - 0.1, trail - 0.1, z + 0.18, t * 0.8),
                               (x + 0.22 + h * 0.3, lead - chord * 0.55 - h * 0.3, trail - 0.1 - h * 0.35, z + 0.18 + h, 0.05)]

    def ring(x, lead, trail, z, t):
        c = lead - trail
        return [(x, y, h) for y, h in ((lead, z), (lead - c * 0.18, z + t / 2), (trail + c * 0.25, z + t / 2), (trail, z),
                                       (trail + c * 0.25, z - t / 2), (lead - c * 0.18, z - t / 2))]
    bent = len(stations) - 3 if raise_h else len(stations)
    return loft([ring(*s) for s in stations], lambda s, i: GREEN if i in (0, 5) or s >= bent else RED)


def nozzle(bm, color, face, x, z, rx, rz, length):
    """Extrude a part of the rear face into a nozzle: collar, barrel, green lip and wall, blue bottom."""
    y = face.verts[0].co.y
    centre = sum((v.co for v in face.verts), Vector()) / len(face.verts)
    angles = [math.atan2(v.co.z - centre.z, v.co.x - centre.x) for v in face.verts]
    n = len(angles)
    turn = 1 if sum((angles[(k + 1) % n] - angles[k] + math.pi) % (2 * math.pi) - math.pi for k in range(n)) > 0 else -1
    steps = [turn * k * 2 * math.pi / n for k in range(n)]
    start = math.atan2(sum(math.sin(a - s) for a, s in zip(angles, steps)), sum(math.cos(a - s) for a, s in zip(angles, steps)))
    ring = [(math.cos(start + s), math.sin(start + s)) for s in steps]
    for scale, dy, col in ((1.0, 0.0, RED), (1.08, -length, RED), (0.86, 0.0, GREEN), (0.62, length * 0.7, GREEN)):
        new = bmesh.ops.extrude_discrete_faces(bm, faces=[face])["faces"][0]
        y += dy
        for v, (c, s) in zip(new.verts, ring):
            v.co = (x + rx * scale * c, y, z + rz * scale * s)
        paint(color, {f for v in new.verts for f in v.link_faces if f != new}, col)
        face = new
    paint(color, [face], BLUE)


def glass(bm, color, seg, faces, rows, **kw):
    """One pane per side over the given face columns (a left / right pair) and rows."""
    for i in faces:
        recess(bm, color, [seg[s, i] for s in rows], **kw)


# ── hull: fuselage with its own nose and canopy; the roof stays green from nose to tail ──────────
A_ST = [JA, S(*DECK1[:1], 1.57, 0.78, 0.62, 1.08, 0.51, 0.02, -0.66), S(-0.6, 1.58, 0.80, 0.60, 1.08, 0.52, 0.02, -0.67),
        S(0.2, 1.56, 1.20, 0.50, 1.06, 0.55, 0.02, -0.68), S(1.2, 1.52, 1.30, 0.46, 1.04, 0.54, 0.02, -0.66),
        S(2.1, 1.48, 1.06, 0.50, 1.02, 0.50, 0.02, -0.63), S(2.9, 1.40, 0.72, 0.52, 0.98, 0.44, 0.01, -0.60),
        S(3.8, 1.22, 0.52, 0.44, 0.86, 0.34, -0.02, -0.55),
        S(5.7, 0.62, 0.24, 0.22, 0.45, 0.10, -0.08, -0.38), S(6.4, 0.26, 0.10, 0.10, 0.20, 0.0, -0.12, -0.28)]
B_ST = [JA, S(-2.1, 1.55, 0.78, 0.62, 1.08, 0.51, 0.02, -0.66), S(-0.6, 1.52, 0.80, 0.60, 1.08, 0.52, 0.02, -0.66),
        S(0.4, 1.50, 1.04, 0.46, 1.02, 0.50, 0.02, -0.64), S(1.6, 1.45, 0.98, 0.43, 1.0, 0.48, 0.02, -0.62),
        S(2.6, 1.36, 0.62, 0.40, 0.92, 0.40, 0.0, -0.58), S(3.4, 1.20, 0.46, 0.34, 0.80, 0.30, -0.02, -0.52),
        S(6.2, 0.52, 0.17, 0.16, 0.34, 0.07, -0.06, -0.30),
        S(7.7, 0.30, 0.09, 0.09, 0.20, 0.0, -0.07, -0.21)]
C_ST = [JA, S(-2.1, 1.74, 0.78, 0.62, 1.2, 0.50, 0.02, -0.68), S(-0.6, 1.82, 0.80, 0.60, 1.25, 0.55, 0.02, -0.70),
        S(-0.1, 1.84, 1.12, 0.56, 1.25, 0.58, 0.02, -0.70), S(0.3, 1.84, 1.38, 0.50, 1.2, 0.60, 0.02, -0.70),
        S(0.9, 1.82, 1.40, 0.50, 1.2, 0.60, 0.02, -0.70), S(1.5, 1.80, 1.16, 0.52, 1.2, 0.56, 0.02, -0.68),
        S(2.5, 1.78, 0.84, 0.52, 1.16, 0.50, 0.02, -0.64), S(3.5, 1.72, 0.58, 0.50, 1.12, 0.42, 0.0, -0.58),
        S(4.5, 1.50, 0.38, 0.46, 0.98, 0.28, -0.04, -0.50), S(5.3, 1.12, 0.20, 0.38, 0.76, 0.12, -0.08, -0.42),
        S(5.8, 0.82, 0.08, 0.28, 0.58, 0.02, -0.10, -0.36)]


def hull_A(tier):
    """Coupe: a smooth teardrop, a wrap visor on both sides of the green roof. Tier 2: side glass. Tier 3: quarter glass."""
    bm, color, seg, _ = body(A_ST)
    glass(bm, color, seg, (2, 13), (2, 3, 4))
    glass(bm, color, seg, (2, 13), (5, 6))
    if tier >= 2:
        glass(bm, color, seg, (3, 12), (3, 4))
    if tier >= 3:
        glass(bm, color, seg, (3, 12), (6,))
    return bm, color, []


def hull_B(tier):
    """Interceptor: a needle nose with a spinal gun, a slim fastback. Tier 2: front slit. Tier 3: side slits; big gun."""
    bm, color, seg, _ = body(B_ST)
    glass(bm, color, seg, (2, 13), (2, 3, 4))
    if tier >= 2:
        glass(bm, color, seg, (3, 12), (3,), frame=0.04, depth=0.03)
    if tier >= 3:
        glass(bm, color, seg, (3, 12), (5,), frame=0.04, depth=0.03)
    if tier >= 3:       # small canard blades behind the nose
        for i in (4, 11):
            sign = 1 if i == 4 else -1
            paint(color, grow(bm, [seg[6, i]], lambda v, c, sign=sign: v.co.__setitem__(
                slice(None), (v.co.x + sign * 0.8, 4.3 + (v.co.y - 3.4) * 0.4, v.co.z))), GREEN)
    size = size_of("medium", tier)
    tip = end_face(bm, 16)      # the needle ends in a flush oval port
    at = tip.calc_center_median()
    paint(color, [tip], GREEN)
    return bm, color, [dict(id="hull_fixed", size=size, type="fixed", at=tuple(at))]


def hull_C(tier):
    """Enforcer: a broad ram nose, a targa bar over the cabin. Tier 2: rear glass. Tier 3: flank intakes."""
    bm, color, seg, _ = body(C_ST)
    for i in (2, 13):
        paint(color, [seg[4, i]], GREEN)      # the targa bar
    glass(bm, color, seg, (2, 13), (6, 7))
    glass(bm, color, seg, (2, 13), (2, 3), frame=0.04, depth=0.03)
    if tier >= 2:
        glass(bm, color, seg, (3, 12), (6, 7))
    if tier >= 3:
        for i in (3, 12):
            recess(bm, color, [seg[s, i] for s in (8, 9)], 0.07, 0.09, RED, RED)
    fan = bmesh.ops.poke(bm, faces=[end_face(bm, 16)])["faces"]       # ram lip round a wide low intake mouth
    lip = grow(bm, fan, lambda v, c: v.co.__setitem__(slice(None), (c.x + (v.co.x - c.x) * 0.97, v.co.y + 0.16, v.co.z)))
    paint(color, lip, GREEN)
    cap = [f for f in lip if f.normal.y > 0.9]
    mouth = grow(bm, cap, lambda v, c: v.co.__setitem__(slice(None), (c.x + (v.co.x - c.x) * 0.8, v.co.y - 0.3, c.z + (v.co.z - c.z) * 0.7)))
    paint(color, mouth, RED)
    return bm, color, []


# ── engines, aft from the aft joint ──────────────────────────────────────────
def tail(tier, stations, split):
    """Engine body: a loft aft of the joint, its rear face cut into parts. Tiers add shoulder vents."""
    bm, color, seg, vs = loft([section(s) for s in stations], lambda s, i: GREEN if i in STRIPE + PIN else RED, caps=False)
    front = [bm.faces.new(vs[0][::-1])]
    end = vs[-1]
    if split == 1:
        faces = [bm.faces.new(end)]
    elif split == 2:
        faces = [bm.faces.new(end[0:9]), bm.faces.new(end[8:] + end[:1])]
    else:       # four in a row
        faces = [bm.faces.new(c) for c in (end[2:7], end[0:3] + end[6:9], end[8:11] + end[14:] + end[:1], end[10:15])]
    paint(color, front + faces, RED)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if tier >= 2:
        for i in (2, 13):
            recess(bm, color, [seg[0, i]], 0.08, 0.08, RED, RED)
            if tier >= 3:
                recess(bm, color, [seg[1, i]], 0.08, 0.08, RED, RED)
    return bm, color, faces


def engine_A(tier):
    """Patrol: twin round exhausts in a clean tail."""
    bm, color, faces = tail(tier, [JA, S(-3.5, 1.62, 0.68, 0.64, 1.12, 0.48, 0.02, -0.64), S(-4.6, 1.52, 0.60, 0.60, 1.06, 0.43, 0.02, -0.60),
                                   S(-5.3, 1.40, 0.54, 0.56, 1.0, 0.38, 0.02, -0.55)], 2)
    for f in faces:
        nozzle(bm, color, f, math.copysign(0.7, f.calc_center_median().x), -0.04, 0.55, 0.46, 0.55)
    return bm, color, []


def engine_B(tier):
    """Interceptor: a narrow boat tail and one big oval exhaust."""
    bm, color, faces = tail(tier, [JA, S(-3.3, 1.38, 0.64, 0.58, 0.96, 0.44, 0.02, -0.62), S(-4.3, 1.14, 0.56, 0.5, 0.80, 0.37, 0.02, -0.55),
                                   S(-5.0, 1.04, 0.52, 0.46, 0.74, 0.34, 0.0, -0.52)], 1)
    nozzle(bm, color, faces[0], 0, -0.02, 0.82, 0.38, 1.0)
    return bm, color, []


def engine_C(tier):
    """Enforcer: a broad flared tail with four exhausts in a row."""
    bm, color, faces = tail(tier, [JA, S(-3.4, 1.80, 0.64, 0.68, 1.3, 0.46, 0.02, -0.64), S(-4.5, 1.96, 0.55, 0.68, 1.42, 0.42, 0.02, -0.60),
                                   S(-5.0, 1.92, 0.52, 0.66, 1.4, 0.40, 0.0, -0.58)], 4)
    for f in faces:
        x = f.calc_center_median().x
        nozzle(bm, color, f, math.copysign(1.42 if abs(x) > 0.9 else 0.42, x), -0.06, 0.28 if abs(x) > 0.9 else 0.32, 0.22 if abs(x) > 0.9 else 0.26, 0.45)
    return bm, color, []


# ── flanks (right side; the left is mirrored): the fore sides, beside the cockpit ────────────────
def outer(bm, color, seg, rows, tier_from, tier, columns=(2, 3), **kw):
    if tier >= tier_from:
        recess(bm, color, [seg[s, i] for s in rows for i in columns], 0.06, 0.12, RED, GREEN, **kw)


def flank_A(tier):
    """Intake cheek: a low sponson that carries the hull side line, its flat top at the window sill; a gun slot in the front edge. Tier 2: side intake. Tier 3: more vents."""
    size = size_of("small", tier)
    g = GUN[size]
    st = [(-0.3, 1.5, 0.12, 0.3, 0.2), (0.5, 1.45, 0.12, 0.4, 0.3), (1.8, 1.42, 0.12, 0.42, 0.3),
          (2.8, 1.28, 0.12, 0.34, 0.26), (3.5, 1.2, 0.12, 0.2 * g, 0.1 * g)]
    bm, color, seg, _ = pod(st, p=0.5)
    recess(bm, color, [seg[1, 3]], 0.05, 0.1, RED, GREEN, 0.04)
    if tier >= 2:
        recess(bm, color, [seg[2, 3]], 0.07, 0.1, RED, GREEN, 0.06)
    if tier >= 3:
        recess(bm, color, [seg[3, 3]], 0.05, 0.05, RED, RED, 0.03)
    at = port(bm, color, end_face(bm, 12), 0.05, 0.92, False)
    return bm, color, [dict(id="flank_{s}_gimbal", size=size, type="gimbal", at=tuple(at))]


def flank_B(tier):
    """Strakes: long thin blades along the flank. Tier 2: vents on top. Tier 3: more vents."""
    st = [(-0.8, 1.4, 0.0, 0.22, 0.10), (0.2, 1.65, 0.0, 0.42, 0.15), (1.8, 1.8, 0.0, 0.52, 0.17),
          (3.4, 1.5, 0.0, 0.36, 0.13), (3.9, 1.28, 0.0, 0.1, 0.07)]
    bm, color, seg, _ = pod(st)
    if tier >= 2:       # a fence along the blade
        paint(color, grow(bm, [seg[s, i] for s in (1, 2) for i in (0, 11)], lambda v, c: v.co.__setitem__(
            slice(None), (c.x + (v.co.x - c.x) * 0.4, v.co.y, v.co.z + (0.14, 0.14, 0.26)[tier - 1]))), GREEN)
    return bm, color, []


def flank_C(tier):
    """Armoured cheek: angular, flat topped at the window sill, heavy; a medium gun slot in the front edge. Tier 2: ammo hatch. Tier 3: side vents."""
    size = size_of("medium", tier)
    g = GUN[size]
    st = [(0.2, 1.7, 0.1, 0.3, 0.22), (1.0, 1.75, 0.1, 0.5, 0.32), (2.4, 1.8, 0.1, 0.55, 0.34),
          (3.4, 1.75, 0.1, 0.5, 0.3), (4.2, 1.7, 0.1, 0.2 * g, 0.1 * g)]
    bm, color, seg, _ = pod(st, p=0.35)
    if tier >= 2:
        recess(bm, color, [seg[s, 1] for s in (1, 2)], 0.07, 0.07, RED, GREEN, 0.04)
    if tier >= 3:       # an extra armour step along the outer face
        paint(color, grow(bm, [seg[s, i] for s in (1, 2) for i in (3, 4)], lambda v, c: v.co.__setitem__(
            slice(None), (v.co.x + 0.14, c.y + (v.co.y - c.y) * 0.85, c.z + (v.co.z - c.z) * 0.85))), RED)
    at = port(bm, color, end_face(bm, 12), 0.05, 0.92, False)
    return bm, color, [dict(id="flank_{s}_fixed", size=size, type="fixed", at=tuple(at))]


# ── tails: the aft sides ─────────────────────────────────────────────────────
def tail_A(tier):
    """Swept wings with raised tips (higher with each tier)."""
    bm, color = wing([(1.0, -0.4, -2.6, 0.0, 0.34), (2.0, -1.0, -3.0, 0.0, 0.26), (3.0, -1.9, -3.6, 0.04, 0.2),
                      (4.0, -2.9, -4.2, 0.1, 0.14)], (0.5, 0.9, 1.4)[tier - 1])[:2]
    return bm, color, []


def tail_B(tier):
    """Booster booms at engine height: a swept pylon with a straight inner edge, a boom that passes the engine, a booster nozzle. Tier 2: fin. Tier 3: taller fin."""
    ys = (-0.2, -1.2, -2.4, -3.6, -5.0, -6.3)
    outs = (1.85, 2.5, 2.85, 2.95, 3.0, 3.0)
    st = []
    for y, out in zip(ys, outs):
        inner = 1.2 + 1.2 * (-0.2 - y) / 6.1
        st.append((y, (inner + out) / 2, 0.05, (out - inner) / 2, 0.14 if y > -1 else 0.32))
    bm, color, seg, _ = pod(st)
    cx = st[-1][1]
    nozzle(bm, color, end_face(bm, 12, False), cx, 0.05, 0.24, 0.24, 0.35)
    if tier >= 2:
        h = (0, 0.6, 1.0)[tier - 1]
        fin = grow(bm, [seg[s, i] for s in (3, 4) for i in (0, 11)], lambda v, c: v.co.__setitem__(
            slice(None), (c.x + (v.co.x - c.x) * 0.25, v.co.y - (0.9 if v.co.y > c.y else 0.0), v.co.z + h)))
        paint(color, fin, GREEN)
    return bm, color, []


def tail_C(tier):
    """Short thick swept wings with a small fixed gun in a snout grown from the leading edge. Tier 2: top vent. Tier 3: tip fin; bigger gun."""
    size = size_of("small", tier)
    g = GUN[size]
    bm, color, seg, _ = wing([(1.0, -0.5, -2.5, -0.05, 0.5), (2.0, -0.9, -2.9, -0.06, 0.4), (3.0, -1.4, -3.4, -0.08, 0.3),
                              (3.3, -1.7, -3.5, -0.09, 0.22)], (0, 0, 0.7)[tier - 1])
    if tier >= 2:
        recess(bm, color, [seg[0, 1]], 0.05, 0.05, RED, RED)
    cap = grow(bm, [seg[1, 0], seg[1, 5]], lambda v, c: v.co.__setitem__(slice(None), (v.co.x, v.co.y + 0.6, v.co.z)))
    face = bmesh.ops.dissolve_faces(bm, faces=cap)["region"][0]
    fit(face, 2.5, -0.07, 0.24 * g, 0.18 * g, -0.45)
    paint(color, [face], GREEN)
    at = port(bm, color, face, 0.2, 0.8)
    return bm, color, [dict(id="tail_{s}_fixed", size=size, type="fixed", at=tuple(at))]


# ── spines: on the aft deck, behind the canopy ───────────────────────────────
def drum(stations, n=12, yc=-1.5):
    """A drum along z: (z, half x, half y) about the centre of the aft deck."""
    return zloft([(z, 0, yc, rx, ry) for z, rx, ry in stations], RED, n)


def spine_A(tier):
    """Low pedestal drum for a small full turret; in front of it one thin swept police light bar as wide as the deck, glass at both ends. Tier 2: front lens. Tier 3: medium turret, deeper bar."""
    size = size_of("small", tier)
    R = TURRET_W[size] / 2
    ped = 0.24 + 0.08 * SIZES.index(size)
    yc = -1.8
    bm, color, seg, _ = drum([(Z0 - 0.15, R * 1.1, R * 1.1), (Z0, R * 1.05, R * 1.05), (Z0 + ped * 0.6, R * 0.95, R * 0.95), (Z0 + ped, R * 0.88, R * 0.88)], yc=yc)
    paint(color, [seg[2, i] for i in range(12)], GREEN)
    depth = 0.35 if tier < 3 else 0.42
    front = yc + R * 0.95

    def bar(v, c):      # push the front quadrant out into a bar as wide as the deck
        v.co = (v.co.x * 1.4 / (0.5 * R * 1.0), v.co.y + depth, v.co.z - 0.12)
    new = grow(bm, [seg[s, i] for s in (0, 1) for i in (2, 3)], bar)
    for f in new:       # sweep the ends aft
        for v in f.verts:
            v.co.y -= 0.25 * abs(v.co.x) / 1.4
    bm.normal_update()
    for f in new:
        if f.normal.z > 0.5:
            paint(color, [f], GREEN)
    for sign in (1, -1):
        ends = [f for f in new if f.normal.x * sign > 0.7]
        if ends:
            recess(bm, color, ends, 0.03, 0.03, YELLOW, GREEN)
    if tier >= 2:
        lens = [f for f in new if f.normal.y > 0.5]
        paint(color, lens, YELLOW)
    return bm, color, [dict(id="spine_full", size=size, type="full_turret", at=(0, yc, Z0 + ped - 0.02), arc=360)]


def spine_B(tier):
    """Dorsal intake and fin: a slim teardrop with an open mouth, a low fin swept far back, grown from its back. Tier 2: side vents. Tier 3: taller fin."""
    st = [(-0.7, 0, Z0 + 0.15, 0.46, 0.35), (-1.3, 0, Z0 + 0.17, 0.55, 0.38), (-2.0, 0, Z0 + 0.17, 0.42, 0.32), (-2.45, 0, Z0 + 0.12, 0.16, 0.18)]
    bm, color, seg, _ = pod(st, green=(0, 11))
    recess(bm, color, [end_face(bm, 12)], 0.06, 0.25, RED, GREEN)
    if tier >= 2:
        for i in (3, 8):
            recess(bm, color, [seg[1, i]], 0.05, 0.06, RED, RED)
    h = (0.55, 0.7, 0.9)[tier - 1]
    fin = grow(bm, [seg[s, i] for s in (1, 2) for i in (0, 11)], lambda v, c: v.co.__setitem__(
        slice(None), (v.co.x * 0.3, v.co.y - (0.9 if v.co.y > c.y else 0.0), v.co.z + h)))
    paint(color, fin, GREEN)
    return bm, color, []


def spine_C(tier):
    """Gun hump: a low teardrop that flows back to the engine, a medium partial turret sunk half into it, facing forward. Tier 2: side vents. Tier 3: more vents."""
    size = size_of("medium", tier)
    st = [(-0.55, 0, Z0 + 0.1, 0.8, 0.2), (-1.0, 0, Z0 + 0.06, 1.0, 0.36), (-1.6, 0, Z0 + 0.06, 0.95, 0.36),
          (-2.2, 0, Z0 + 0.0, 0.7, 0.24), (-2.5, 0, Z0 - 0.04, 0.5, 0.16)]
    bm, color, seg, _ = pod(st, green=(0, 11), p=0.9)
    if tier >= 2:
        for i in (3, 8):
            recess(bm, color, [seg[1, i]], 0.05, 0.06, RED, RED)
    if tier >= 3:       # two low exhaust fins behind the turret
        for i in (1, 10):
            paint(color, grow(bm, [seg[3, i]], lambda v, c: v.co.__setitem__(slice(None), (v.co.x, v.co.y - (0.45 if v.co.y < c.y else 0.0), v.co.z + 0.24))), GREEN)
    base = Z0 + 0.42 - 0.22      # the turret sits half in the hump
    return bm, color, [dict(id="spine_partial", size=size, type="partial_turret", at=(0, -1.45, base), arc=120)]


SHAPES = {"hull": (hull_A, hull_B, hull_C), "engine": (engine_A, engine_B, engine_C), "flank": (flank_A, flank_B, flank_C),
          "tail": (tail_A, tail_B, tail_C), "spine": (spine_A, spine_B, spine_C)}
PAIRED = ("flank", "tail")
# part -> (origin in ship coordinates, its mount towards the hull)
JOINT = {"hull": ((0, 0, 0), None), "engine": ((0, AFT, 0), "hull"), "spine": (SPINE_AT, "hull"),
         "flank_R": (FLANK_AT, "hull"), "flank_L": ((-FLANK_AT[0], *FLANK_AT[1:]), "hull"),
         "tail_R": (TAIL_AT, "hull"), "tail_L": ((-TAIL_AT[0], *TAIL_AT[1:]), "hull")}
HULL_MOUNTS = {"engine": (0, AFT, 0), "flank_r": FLANK_AT, "flank_l": (-FLANK_AT[0], *FLANK_AT[1:]),
               "tail_r": TAIL_AT, "tail_l": (-TAIL_AT[0], *TAIL_AT[1:]), "spine": SPINE_AT}


# ── Blender objects ──────────────────────────────────────────────────────────
def joint_normals(me, origin):
    """The same normals on the aft joint face for hull and engine, from the section alone, so that shading runs through."""
    pts = [Vector((x, z)) for x, _, z in section(JA)]
    n = len(pts)
    edge = [Vector((pts[(i + 1) % n].y - pts[i].y, pts[i].x - pts[(i + 1) % n].x)).normalized() for i in range(n)]
    if edge[0].y < 0:
        edge = [-e for e in edge]
    normals = [Vector(v.vector) for v in me.corner_normals]
    for p in me.polygons:
        if abs(p.normal.y) > 0.6:
            continue
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co + origin
            if abs(co.y - AFT) > 1e-3:
                continue
            for i, q in enumerate(pts):
                if abs(co.x - q.x) < 1e-3 and abs(co.z - q.y) < 1e-3:
                    a, b = edge[i - 1], edge[i]
                    face = Vector((p.normal.x, p.normal.z)).normalized()
                    v = (a + b).normalized() if a.angle(b) < math.radians(SHARP) else max((a, b), key=face.dot)
                    normals[li] = Vector((v.x, 0, v.y))
    me.normals_split_custom_set(normals)


def mesh_of(name, bm, origin, mirror):
    open_edges = [e for e in bm.edges if len(e.link_faces) != 2]
    assert not open_edges, f"{name}: {len(open_edges)} open edges"
    for v in bm.verts:
        v.co = (-v.co.x if mirror else v.co.x, v.co.y, v.co.z)
        v.co -= origin
    if mirror:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    bm.normal_update()
    bent = [f for f in bm.faces if len(f.verts) == 4 and max(abs((v.co - f.calc_center_median()).dot(f.normal)) for v in f.verts) > 0.04]
    bmesh.ops.triangulate(bm, faces=bent)
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = e.calc_face_angle(math.pi) < math.radians(SHARP)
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


def turret_mesh(size):
    """Low smooth turret dome, longer at the back, a socket in the front. Base centred on the origin, front +y."""
    R = TURRET_W[size] / 2
    h = TURRET_W[size] * 0.28
    sts = [(0, R, R * 0.8, R * 0.9), (h * 0.3, R * 0.98, R * 0.78, R * 0.9), (h * 0.75, R * 0.8, R * 0.6, R * 0.8), (h, R * 0.45, R * 0.3, R * 0.5)]
    rings = []
    for z, rx, rf, rb in sts:
        ring = []
        for k in range(12):
            a = math.radians(15 + 30 * k)
            s = math.sin(a)
            ring.append((rx * math.cos(a), (rf if s > 0 else rb) * s, z))
        rings.append(ring)
    bm, color, seg, _ = loft(rings, lambda s, i: RED)
    recess(bm, color, [seg[s, 2] for s in (1, 2)], 0.05, 0.12, RED, GREEN)
    me = mesh_of("turret_" + size, bm, Vector(), False)
    return me, Vector((0, R * 0.7, h * 0.5))


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
MATERIAL = bpy.data.materials.new("Material")
MATERIAL.use_nodes = True
tree = MATERIAL.node_tree
vc = tree.nodes.new("ShaderNodeVertexColor")
vc.layer_name = "Color"
tree.links.new(vc.outputs["Color"], next(n for n in tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"])
TURRETS = {s: turret_mesh(s) for s in SIZES}

IDS = [f"{a}{t:02d}" for a in "ABC" for t in (1, 2, 3)]
tris, mounts_of = {}, {}      # part name -> triangles; (part, letter) -> mounts of tier 1 (id template, size, type)
for part, makers in SHAPES.items():
    for letter, make in zip("ABC", makers):
        for tier in (1, 2, 3):
            vid = f"{letter}{tier:02d}"
            for side in ("R", "L") if part in PAIRED else ("",):
                key = f"{part}_{side}" if side else part
                name = f"{key}_{vid}"
                origin, mark = Vector(JOINT[key][0]), JOINT[key][1]
                bm, color, mounts = make(tier)
                me = mesh_of(name, bm, origin, side == "L")
                if part in ("hull", "engine"):
                    joint_normals(me, origin)
                ob = link(name, me)
                tris[name] = sum(len(p.vertices) - 2 for p in me.polygons)
                if mark:
                    link(f"Mount_{mark}__{name}", None, ob)
                else:
                    for where, at in HULL_MOUNTS.items():
                        link(f"Mount_{where}__{name}", None, ob, Vector(at))
                for m in mounts:
                    hid = m["id"].format(s=side.lower())
                    x, y, z = m["at"]
                    at = Vector((-x if side == "L" else x, y, z)) - origin
                    if "arc" in m:      # a turret node with the mount on it
                        mesh, socket = TURRETS[m["size"]]
                        turret = link(f"turret_{hid}__{name}", mesh, ob, at)
                        link(f"HardpointEmpty_{hid}_{m['size']}__{name}", None, turret, socket)
                    else:
                        link(f"HardpointEmpty_{hid}_{m['size']}__{name}", None, ob, at)
                    if tier == 1:
                        mounts_of.setdefault((part, letter), []).append((hid, m["size"], m["type"], m.get("arc")))
os.makedirs(DIR, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=DIR + "kit.blend")


# ── ship.tres ────────────────────────────────────────────────────────────────
def slot(name, categories, size="small"):
    return {"id": name, "categories": categories.split(), "size": size}


# part -> letter: (hp, mass, power, price of tier 1, stats, [slots of tier 1, added at tier 2, added at tier 3])
# Pairs: one side, the price is for the pair. Module slots are on the left side only.
ROLES = {"A": "patrol", "B": "interceptor", "C": "enforcer"}
SHIELD = slot("hull_shield", "shield", "medium")
BOOST = slot("engine_boost", "boost engine", "medium")
PARTS = {
    "hull": {
        "A": (60, 420, 2, 2200, {}, [[SHIELD], [slot("hull_cargo", "cargo")], [slot("hull_utility", "utility")]]),
        "B": (48, 360, 2, 2800, {"max_speed": 8, "power_capacity": 20},
              [[SHIELD], [slot("hull_boost", "boost engine", "medium")], [slot("hull_utility", "utility")]]),
        "C": (95, 580, 2, 3200, {},
              [[SHIELD, slot("hull_utility", "utility", "medium")], [slot("hull_utility_2", "utility")], [slot("hull_cargo", "cargo")]])},
    "engine": {
        "A": (30, 180, 7, 1600, {}, [[BOOST], [], [slot("engine_utility", "utility")]]),
        "B": (24, 200, 7.5, 2400, {"thruster_force": 20000, "max_speed": 25, "max_torque": -600},
              [[BOOST], [], [slot("engine_boost_2", "boost")]]),
        "C": (40, 240, 7, 2000, {"thruster_force": 16000, "max_torque": 1200}, [[BOOST], [slot("engine_utility", "utility")], []])},
    "flank": {
        "A": (16, 60, 0.5, 900, {}, [[slot("flank_sensor", "sensor")], [], []]),
        "B": (10, 40, 0.5, 700, {"max_speed": 6, "max_torque": 800}, [[slot("flank_utility", "utility")], [], []]),
        "C": (26, 100, 0.5, 1800, {}, [[slot("flank_utility", "utility")], [], [slot("flank_utility_2", "utility")]])},
    "tail": {
        "A": (14, 55, 0.25, 800, {"max_torque": 600}, [[slot("tail_utility", "utility")], [], []]),
        "B": (12, 50, 0.25, 1300, {"max_speed": 4, "max_torque": 800}, [[slot("tail_boost", "boost")], [], []]),
        "C": (22, 90, 0.5, 1700, {}, [[slot("tail_utility", "utility")], [], [slot("tail_utility_2", "utility")]])},
    "spine": {
        "A": (10, 40, 0.5, 600, {}, [[slot("spine_sensor", "sensor")], [], []]),
        "B": (12, 45, 0.5, 900, {"max_speed": 6}, [[slot("spine_boost", "boost")], [], []]),
        "C": (24, 90, 0.5, 1100, {}, [[slot("spine_utility", "utility")], [], [slot("spine_utility_2", "utility")]])},
}
TIER_PRICE = (1, 1.8, 3)
CORE_FIT_POWER, SHIELD_POWER, LASER_POWER = 60, 8, 6.0      # core_civic_small; shield_standard; pulse_laser


def entry(part, letter, tier, side):
    hp, mass, power, price, stats, slots = PARTS[part][letter]
    up = tier - 1
    out = {"kind": ROLES[letter], "tier": tier, "hp": round(hp * (1 + 0.15 * up)), "mass": round(mass * (1 + 0.05 * up)),
           "power_draw": power + up * 0.25, "price": round(price * TIER_PRICE[up] / (2 if side else 1))}
    for name, value in stats.items():       # a higher tier makes the good side of the role stronger
        out[name] = round(value * (1 + 0.25 * up) if value > 0 else value)
    found = [s for group in slots[:tier] for s in group]
    if found and side != "R_":
        out["module_slots"] = found
    sized = {}
    for hid, size, _, _ in mounts_of.get((part, letter), []):
        if side == "" or hid.startswith(f"{part}_{side[0].lower()}_"):
            sized[hid] = size_of(size, tier)
    if sized:
        out["hardpoints"] = sized
    return out


stats, worst, all_mounts = {}, SHIELD_POWER, {}
for part, letters in PARTS.items():
    sides = ("L_", "R_") if part in PAIRED else ("",)
    most = 0
    for letter in letters:
        for tier in (1, 2, 3):
            drawn = 0
            for side in sides:
                e = stats[f"{part}_{side}{letter}{tier:02d}"] = entry(part, letter, tier, side)
                drawn += e["power_draw"] + LASER_POWER * len(e.get("hardpoints", {}))
            most = max(most, drawn)
    worst += most
    for (p, letter), ms in mounts_of.items():
        if p == part:
            for hid, size, typ, arc in ms:
                all_mounts[hid] = (typ, arc)
assert worst <= CORE_FIT_POWER, f"power {worst} > {CORE_FIT_POWER}"
assert set(stats) == set(tris)

ids = sorted(all_mounts)
tres = {
    "base_stats": {"cargo_volume": 10, "hp": 60, "mass": 350, "max_speed": 340, "linear_drag": 0.25, "angular_drag": 0.7,
                   "steering_brake": 0.9, "alignment_drag_base": 0.35, "thruster_force": 125000, "torque_thrust_ratio": 0.32,
                   "gyration_radius": 1.4, "max_torque": 9000, "power_capacity": 160, "power_regen": 40},
    "part_stats": stats,
    "core_size": "small",
    "hardpoint_types": {h: all_mounts[h][0] for h in ids},
    "turret_arcs": {h: all_mounts[h][1] for h in ids if all_mounts[h][1]},
    "default_loadout": {"weapons": {h: "pulse_laser" for h in ids}, "fire_groups": {h: [1] for h in ids},
                        "core": "core_civic_small", "modules": {"hull_shield": "shield_standard"}},
    "kit": {"parts_file": "kit.blend",
            "slots": [{"parts": {"hull": "hull_%s"}, "ids": IDS}, {"parts": {"engine": "engine_%s"}, "ids": IDS},
                      {"parts": {"flank_l": "flank_L_%s", "flank_r": "flank_R_%s"}, "ids": IDS},
                      {"parts": {"tail_l": "tail_L_%s", "tail_r": "tail_R_%s"}, "ids": IDS},
                      {"parts": {"spine": "spine_%s"}, "ids": IDS}],
            "joins": [["engine", "hull", "Mount_engine", "Mount_hull"],
                      ["flank_l", "hull", "Mount_flank_l", "Mount_hull"], ["flank_r", "hull", "Mount_flank_r", "Mount_hull"],
                      ["tail_l", "hull", "Mount_tail_l", "Mount_hull"], ["tail_r", "hull", "Mount_tail_r", "Mount_hull"],
                      ["spine", "hull", "Mount_spine", "Mount_hull"]],
            "centre": True},
    "variants": {"civic_roadster_a": {"display_name": "Roadster", "rarity": "common", "kit_id": "kit:A01-A01-A01-A01-A01"}},
    "assets": {},
    "effects": {"explosion": {"id": "explosion", "scale": 0.7}, "shield_hit": "shield_ripple"},
}
head = """[gd_resource type="Resource" load_steps=2 format=3]

[ext_resource type="Script" path="res://core/resources/ShipDefinition.gd" id="1"]

[resource]
script = ExtResource("1")
ship_class = "civic_roadster"
display_name = "Roadster"
class_type = "fighter"
base_value = 5000
size_class = &"fighter"
description = "Civic Transit Union police patrol, interceptor and enforcer, built from the kit (hull, engine, flank pair, tail pair, spine). Part roles: patrol, interceptor, enforcer. Numbers from assets/blender/shipgen/civic_roadster.py."
"""
with open(DIR + "ship.tres", "w") as out:
    out.write(head + "".join(f"{k} = {json.dumps(v)}\n" for k, v in tres.items()))
print("BUILT", len(tris), "parts; triangles", max(tris.values()), "max; worst mix power", worst)

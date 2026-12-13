"""Sol "Zenith" class template. Run inside Blender. Rebuilds the open file from the numbers below."""
import bisect, bmesh, bpy, math
import numpy as np
from mathutils import Matrix, Vector
from mathutils.geometry import delaunay_2d_cdt
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

# ---- parameters ----
CORE_RADIUS = 3.0     # m. Set by class.
CORE_SEGMENTS = 32
CORE_RINGS = 16

NOSE_RADIUS = 4.0     # m. Length and height, before narrowing.
CORE_SHOWING = 1.0    # m of core visible on each side of the nose, from above
# variance 1: nose profile
BODY_LENGTH = 3.0     # m of straight body, core centre to where the point starts. range 2.6 .. 3 .. 4.5
NOSE_POINT = 0.0      # -1 almost flat .. 0 round (hero) .. 1 pointed
POINT_DEPTH = (0.8, 4.0, 6.0)    # m the front reaches past the body, at -1, 0, 1
POINT_CURVE = (0.5, 0.5, 1.0)    # profile (1 - u^2)^k: 0.5 round, 1 gentle point. Always joins the body smoothly.
NOSE_TAIL = 1.2       # m the rounded top and bottom ends reach back past the core centre
SHELL_THICKNESS = 0.1
SHELL_GAP = 0.1       # m between the shell and the core
NOSE_FLARE = 0.3      # m the back ends bend outward at their tips
NOSE_FLARE_START = 1.2  # y where the bend begins
NOSE_FLARE_ROWS = 2   # cuts along the bent part
NOSE_AROUND = 32      # points around the shell (multiple of 4)
NOSE_DOME_ROWS = 8    # cuts along the curved front
SECTION = 2.0         # cross-section of the shell being built. 2 = oval.
PEAK = 0.0            # m of peak pulled out of the middle of the curve. Engine only.
RIDGE = 0.0           # 0 = the curve closes to a point. More = to an upright line, this part of full height.
RIDGE_ROUND = 0.0     # m the ends of that line are pulled forward, along a half circle
LOBES = False         # True = add the 2 lobe edge loops to this shell (engine only)
RING = None           # ready-made cross-section for a forked shell (see arm_ring). None = from SECTION.
PLAIN = None          # (up, side) points the forked cross-section turns into toward the rear
FILLED = None         # the forked cross-section with the notches bridged

# decoration: Sol glow (primary parts only). Any mix of dot, circle and lines, all centred on the nose point.
DOT = 0.0             # m across the glow of the dot on the point. 0 = none. Kept between DOT_MIN and dot_max().
DOT_MIN = 0.45
DOT_MAX = (1.15, 0.6) # m, on a round (or blunter) nose, and on the pointiest
CIRCLE = None         # circle around the point: None, or 0 = small .. 1 = as far back as it fits
CIRCLE_MIN = 0.45     # size of the smallest circle, as a part of the nose width
LINE_WIDTH = 0.6      # m of glow at the thickest. Shared by all lines and the circle. tested 0.45 .. 0.75
# lines pass through the point. Length = part of the way to the shell edge (LINE_MIN .. 1). 0 = no line.
LINE_V = 1.0          # top to bottom. Any variant with lines has this one.
LINE_H = 0            # side to side
LINE_PAIR = 0         # two lines mirrored left/right
PAIR_ANGLE = 45       # degrees of each pair line from vertical. 25 .. 70
LINE_MIN = 0.4
# lip, shared by everything
GLOW_RISE = 0.07      # m the glow stands above the surface
RIM_RISE = 0.12       # m the rim stands above the surface
# distances out from the glow edge, as parts of the thickness: wall top, flat rim, then the slope into the body
LIP = (0.053, 0.16, 0.46, 0.86)
FILLET = 0.3          # rounding where shapes meet, as a part of the thickness
END_GAP = 0.15        # m a full-length line stops short of the shell edge
GRID = 0.05           # m. Fineness of the outline tracing (not of the mesh).
OUTLINE_TOL = 0.01    # m. How far the mesh edge may stray from the true outline.
OUTLINE_STEP = 0.55   # m. Longest mesh edge along an outline.
SMALL_LOOP = 5.0      # m. Outlines shorter than this are traced finer.
SLOPE_COARSE = 2.5    # the outer slope outlines may stray this much more: they are barely seen

# engine: the nose shell again, laid flat and pointing aft
ENGINE_HEIGHT = 3.0   # m
ENGINE_WIDTH = 10.0   # m. Not a variance. Grows by itself when the weapon mounts need more room (style B).
ENGINE_BODY = 3.0     # m of straight sides, core centre to where the rear curve starts (the end of the core)
# variance: rear curve, seen from above
ENGINE_ROUND = 0.0    # -1 flat .. 0 perfect half circle (hero) .. 1 peak with inward-curved sides
ENGINE_FLAT_DEPTH = 0.44   # depth of the curve at -1, as a part of half the width (2.2 m on a 10 m engine)
ENGINE_PEAK = 0.55    # how far the peak at 1 reaches past the circle, as a part of half the width
ENGINE_RIDGE = 0.6    # height of the vertical ridge at the peak (at 1), as a part of the engine height
ENGINE_RIDGE_ROUND = 1.2  # m the top and bottom of the ridge sit forward of its middle (at 1): rounded side profile
ENGINE_DOME_ROWS = 10 # cuts along the rear curve
ENGINE_AROUND = 40    # points around the engine shell (multiple of 4)
ENGINE_TAIL = 1.2     # m the side ends reach forward past the core centre
ENGINE_SQUARE = 3.0   # cross-section: 2 = oval, higher = boxier. The nose stays oval.
# infill: a sub shape just under the nose and engine shells, ending in a flat face. Only it passes through the core.
# On the engine, weapons mount on the face.
WALL_FRONT = 0.0      # fore-aft place of the engine face (0 = core centre)
FACE_DEPTH = 3.0      # m the sub shape reaches back from the face, to where it is hidden under the shell
FACE = 0.0            # nose_shell puts the face at y = -FACE. engine_shell() swaps it, then turns the shell round.
# variance: engine style. The only shape choices on the engine are this and ENGINE_ROUND (pointiness).
ENGINE_STYLE = "A"
ENGINE_STYLES = {     # name: (mounts in the oval pocket, forked arms)
    "A": ((1.5,), ()),                                      # one mount each side
    "B": ((1.5, 1.0), ()),                                  # two mounts side by side
    "C": ((), ((15, 4.5, 1.0), (-15, 4.5, 1.0))),           # forked, even
    "D": ((), ((17, 4.2, 1.0), (-20, 4.8, 1.5))),           # forked, uneven
}
# mounts: sizes in m, listed from the core outward. Square, clear of the core from ahead.
MOUNTS = (1.5,)       # set by ENGINE_STYLE
MOUNT_SPACING = 0.25  # m between two mounts
# forked arms, one entry per arm, top to bottom: (degrees up from level, m from core centre to mount, mount size)
ENGINE_ARMS = ()      # set by ENGINE_STYLE
ARM_BODY = (3.2, 1.45)  # half width, half height of the middle part the arms grow from
ARM_ROOT = 1.2        # m half thickness of an arm where it starts
ARM_FILLET = 0.6      # rounding of the notch between arms
ARM_AROUND = 64       # points around a forked shell (multiple of 4)
ARM_FADE = 0.75        # the arms melt into a plain oval by this part of the rear curve's depth
ARM_NOTCH = 1.0       # the notch between arms thins out evenly and ends at this part of the depth (1 = the point)
# block that joins the engine to the core
BLOCK_WIDTH = 4.0
BLOCK_HEIGHT = 1.8
BLOCK_FRONT = 3.4     # m forward of the core centre. Rounded end.
BLOCK_BACK = 4.5      # m aft of the core centre. Ends inside the shell.
BLOCK_ARC = 12        # cuts around the rounded front

# thrusters: glow with the same kind of lip as the nose decoration, larger and deeper.
# Bars lie on the shell. Circles stick out, their face pointing straight back.
THRUSTER_RISE = 0.06  # m the glow stands off the shell
THRUSTER_DEPTH = 0.22 # m the rim stands behind the glow: how deep the glow sits
THRUSTER_LIP = (0.07, 0.17)  # m out from the glow edge: top of the wall, end of the flat rim
THRUSTER_BLEND = 0.6  # m past the rim over which the body curves up to meet it
HOLE_CLEAR = 0.15     # m least room between a rim and the edge of the weld hole
THRUSTER_STEP = 0.25  # m. Longest mesh edge along a bar.


def _arm(deg, near, far, radius):
    """A bar (or a circle if near == far) on the crest of the lobe that points `deg` up from level."""
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    if near == far:
        return ("c", near * c, near * s, radius)
    return ("b", near * c, near * s, far * c, far * s, radius)
# The thrusters of this ship, seen from behind (x sideways, z up, m): ("c", x, z, radius) or
# ("b", x0, z0, x1, z1, radius). Anything wholly right of the middle is mirrored. Made by random_thrusters().
THRUSTERS = [("b", -2.5, 0, 2.5, 0, 0.65)]
# rules for random_thrusters()
THRUSTER_GAP = 0.42        # m least distance between two glows, so rims never overlap
THRUSTER_SMALLEST = 0.2    # m radius. Nothing smaller reads at game distance.
THRUSTER_REACH = 0.8       # thrusters stay inside this part of the half width
THRUSTER_TALL = 1.1        # m glow and rim stay this far above or below the middle (oval engines)
THRUSTER_RIDGE_CLEAR = 0.3 # m from the middle that side thrusters keep when there is a ridge
GRILL_ONE = 0.36           # upright bars thicker than this come 1 per side
GRILL_TWO = 0.27           # thicker than this: 2 per side. Thinner: 3.

# ray halos: one flat halo on each side of the engine, mirrored. An arch around a centre dot, with blades.
# Blade tips sit evenly (by distance) on a target arc, 0 deg = forward .. 180 = aft. Every blade points at the dot.
HALO_BLADES = 7          # 5, 7 or 9 on this class. Odd on every Sol ship.
HALO_TARGET = 6.0        # m from the centre dot out to the target arc. 4 .. 8
HALO_LENGTH = 14.0       # m of the target arc, front to rear. 10 .. 18
HALO_STANDOFF = 1.0      # m from the engine side to the centre dot
HALO_ARCH = 2.5          # m radius of the arch. 1.5 .. 3.5, and a blade length less than HALO_TARGET
HALO_ARCH_MAX = 3.5
HALO_TWO_LEGS_MAX = 2.5  # a bigger arch gets one leg only. 0.4 less on the flattest engine.
HALO_SHIFT = 0.0         # target arc moved -1 aft .. 0 .. 1 forward
HALO_SHIFT_MAX = 0.4     # part of the fore-aft radius it moves at 1
HALO_BLADE_MIN = 1.0     # m. Shortest blade.
HALO_THICK = 1.0         # one number for arch and blade thickness. 0.75 .. 1.25
HALO_LEGS = "both"       # "fore", "rear" or "both". "both" on a big arch becomes "rear".
HALO_Y = -2.5            # fore-aft place of the centre dot with two legs
HALO_ONE_LEG_Y = -1.5    # where a single leg joins the engine. The halo moves so its leg is here.
HALO_ARCH_SIZE = (1.0, 1 / 3)   # width (flat in the halo's plane), height of the arch cross-section at thickness 1
HALO_BLADE_SIZE = (1.0, 1 / 3)  # width, height of a blade at its base
HALO_STUB = 0.7          # m an end without a leg reaches below the arch, tapering to a point
HALO_ARC_CUTS = 16
HALO_LEG_SINK = 1.0      # m a leg reaches deeper than the engine side it joins, in a halo part (hidden inside the engine)

# face colour codes the game reads
PRIMARY, SECONDARY, GLOW, ENGINE = (1,0,0,1), (0,1,0,1), (1,1,0,1), (0,0,1,1)
# Sol colours for screens only
PREVIEW = {PRIMARY: (0.07,0.033,0.014,1), SECONDARY: (0.74,0.41,0.036,1),
           GLOW: (1,0.75,0.03,1), ENGINE: (1,0.39,0.013,1)}

DIR = "/Users/ryan/Projects/deep-march-blender/assets/blender/shipgen/"


def paint(obj, code):
    a = obj.data.color_attributes.new("Attribute", 'FLOAT_COLOR', 'CORNER')
    for d in a.data:
        d.color = code


def point_shape():
    """(depth, curve) of the nose front for NOSE_POINT."""
    i0, mix = (1, NOSE_POINT) if NOSE_POINT >= 0 else (0, NOSE_POINT + 1)
    return (POINT_DEPTH[i0] + (POINT_DEPTH[i0 + 1] - POINT_DEPTH[i0]) * mix,
            POINT_CURVE[i0] + (POINT_CURVE[i0 + 1] - POINT_CURVE[i0]) * mix)


def nose_normal(p):
    """Outward direction of the nose surface at p."""
    a, h = CORE_RADIUS - CORE_SHOWING, NOSE_RADIUS
    depth, curve = point_shape()
    u = min(max((p.y - BODY_LENGTH) / depth, 0.0), 0.9999)
    ny = 4 * curve * u * max(1 - u * u, 0) ** (2 * curve - 1) / depth
    n = Vector((2 * p.x / a ** 2, ny, 2 * p.z / h ** 2))
    return n.normalized() if n.length > 1e-6 else Vector((0, 1, 0))


def meridian(q, samples=300):
    """Line along the outer surface at angle q around the nose, back to tip.
    Returns (distance to a given y, point at a given distance)."""
    a, h = CORE_RADIUS - CORE_SHOWING, NOSE_RADIUS
    depth, curve = point_shape()
    x, z = a * math.cos(q), h * math.sin(q)
    line = [Vector((x, -NOSE_TAIL, z))]
    for k in range(samples + 1):
        f = math.pi / 2 * (1 - k / samples)
        across = math.sin(f) ** (2 * curve)
        line.append(Vector((x * across, BODY_LENGTH + depth * math.cos(f), z * across)))
    dist = [0.0]
    for p0, p1 in zip(line, line[1:]):
        dist.append(dist[-1] + (p1 - p0).length)

    def along(values, keys, k):
        i = min(max(bisect.bisect_left(keys, k), 1), len(keys) - 1)
        w = (k - keys[i - 1]) / max(keys[i] - keys[i - 1], 1e-9)
        return values[i - 1], values[i], min(max(w, 0), 1)

    def distance_to(y):
        v0, v1, w = along(dist, [p.y for p in line], y)
        return v0 + (v1 - v0) * w

    def point(d):
        v0, v1, w = along(line, dist, d)
        return v0.lerp(v1, w)
    return distance_to, point


def section(q):
    """Point at angle q on the unit cross-section (|x|^n + |z|^n = 1)."""
    c, s = math.cos(q), math.sin(q)
    return (math.copysign(abs(c) ** (2 / SECTION), c), math.copysign(abs(s) ** (2 / SECTION), s))


def shell_end(q):
    """y where the shell strip at angle q ends: sides stop short of the core, top and bottom reach back past it."""
    keep = CORE_RADIUS + SHELL_GAP
    ia, ih = CORE_RADIUS - CORE_SHOWING - SHELL_THICKNESS, NOSE_RADIUS - SHELL_THICKNESS
    lo, hi = 0.0, math.pi / 2     # find where the cross-section is exactly `keep` from the centre
    for _ in range(50):
        mid = (lo + hi) / 2
        c, s = section(mid)
        lo, hi = (mid, hi) if math.hypot(ia * c, ih * s) < keep else (lo, mid)
    tail_half_width = ia * section(lo)[0]
    c, s = section(q)
    ix, iz = ia * c, ih * s
    need = keep ** 2 - ix * ix - iz * iz
    if need > 0:
        return math.sqrt(need)
    return -NOSE_TAIL * math.sqrt(max(1 - (ix / tail_half_width) ** 2, 0))


def circle_y():
    """CIRCLE 0 = small, near the point (CIRCLE_MIN of the nose width). 1 = as far back as a full circle fits:
    the sides of the shell end at the cut around the core."""
    half_w = CORE_RADIUS - CORE_SHOWING - SHELL_THICKNESS
    cut = math.sqrt((CORE_RADIUS + SHELL_GAP) ** 2 - half_w ** 2)     # frontmost point of the back edge
    back = cut + LINE_WIDTH * (0.5 + LIP[-1]) + 0.05
    depth, curve = point_shape()
    front = BODY_LENGTH + depth * math.cos(math.asin(CIRCLE_MIN ** (1 / (2 * curve))))
    distance_to, point = meridian(math.pi / 2)
    d0, d1 = distance_to(front), distance_to(min(back, front))      # measured along the surface
    return point(d0 + (d1 - d0) * CIRCLE).y


def dot_max():
    """A pointed nose takes a smaller dot, or the tip turns into a nozzle."""
    return DOT_MAX[0] + (DOT_MAX[1] - DOT_MAX[0]) * max(NOSE_POINT, 0)


def shapes():
    """Each glow shape as a skeleton: list of (point on the body, glow half width, lip size)."""
    out = []
    tip = Vector((0, BODY_LENGTH + point_shape()[0], 0))
    if DOT:
        d = min(max(DOT, DOT_MIN), dot_max())
        out.append([(tip, d / 2, d)])
    if CIRCLE is not None:
        y, loop = circle_y(), []
        for i in range(720):
            distance_to, point = meridian(2 * math.pi * i / 720)
            loop.append((point(distance_to(y)), LINE_WIDTH / 2, LINE_WIDTH))
        out.append(loop)
    pair = math.radians(PAIR_ANGLE)
    for length, angles in ((LINE_V, (0,)), (LINE_H, (math.pi / 2,)), (LINE_PAIR, (pair,)), (LINE_PAIR, (-pair,))):
        if not length:
            continue
        length = min(max(length, LINE_MIN), 1)
        for angle in angles:
            line = []
            for q in (math.pi / 2 - angle, 3 * math.pi / 2 - angle):    # the two halves, out from the point
                distance_to, point = meridian(q)
                total = distance_to(1e9)
                end = (total - distance_to(shell_end(q) + END_GAP)) * length
                inside = total - distance_to(circle_y()) if CIRCLE is not None else 0   # no lines inside a circle
                for i in range(int(end / 0.015) + 1):
                    r = min(i * 0.015, end)
                    if r < inside:
                        continue
                    taper = max(math.cos(math.pi / 2 * r / end), 0.0) ** 0.8
                    line.append((point(total - r), LINE_WIDTH / 2 * taper, LINE_WIDTH * max(min(taper * 3, 1), 0.04)))
            out.append(line)
    return out


def glow(obj):
    """Draw the pattern as one shape on the unrolled nose, trace its outlines (glow edge and lip steps),
    triangulate between them, and stand each point off the body. Shapes that meet merge with rounded corners."""
    parts = [part for part in shapes() if part]      # a line that falls wholly inside the circle has no points
    if not parts:
        return
    trees = []
    for part in parts:
        t = KDTree(len(part))
        for i, (p, _, _) in enumerate(part):
            t.insert(p, i)
        t.balance()
        trees.append(t)

    # the unrolled nose: direction = angle around the nose, distance = along the surface from the point
    around = 720
    lines, totals = [], []
    for i in range(around):
        distance_to, point = meridian(2 * math.pi * i / around)
        lines.append(point); totals.append(distance_to(1e9))
    reach = max(totals)
    rows = int(reach / 0.02) + 1
    table = np.array([[lines[i](max(totals[i] - k * 0.02, 0)) for k in range(rows + 1)] for i in range(around)])

    def surface(u, v):
        a = (math.atan2(v, u) % (2 * math.pi)) / (2 * math.pi) * around
        r = min(math.hypot(u, v) / 0.02, rows - 1e-6)
        i, k, fa = int(a) % around, int(r), a - int(a)
        fr, j = r - k, (i + 1) % around
        p = (table[i, k] * (1 - fr) + table[i, k + 1] * fr) * (1 - fa) + (table[j, k] * (1 - fr) + table[j, k + 1] * fr) * fa
        return Vector(p)

    def field(p):
        """(n, nearest shape's skeleton point, its lip size). n = 0 at the glow edge, LIP units outward."""
        found = []
        for t, part in zip(trees, parts):
            co, i, dist = t.find(p)
            _, half, size = part[i]
            gap = dist - half
            found.append((gap / size if gap > 0 else gap / LINE_WIDTH, co, size))
        found.sort(key=lambda f: f[0])
        n = found[0][0]
        for other, _, _ in found[1:]:
            h = max(FILLET - abs(n - other), 0) / FILLET
            n = min(n, other) - h * h * FILLET / 4
        return n, found[0][1], found[0][2]

    half = int(reach / GRID) + 2
    side = 2 * half + 1
    values = np.full((side, side), 99.0)
    for a in range(side):
        for b in range(side):
            u, v = (a - half) * GRID, (b - half) * GRID
            if math.hypot(u, v) <= reach + GRID:
                values[a, b] = min(field(surface(u, v))[0], 99.0)

    levels = (0.0,) + LIP
    coords, edges, level_of = [], [], []
    for level in levels:
        for loop in contours(values - level):
            pts = [Vector(((a - half) * GRID, (b - half) * GRID)) for a, b in loop]
            coarse = SLOPE_COARSE if level > LIP[1] else 1
            if sum((q - p).length for p, q in zip(pts, pts[1:])) < SMALL_LOOP:
                coarse *= 0.35          # small round shapes (the dot) look angular otherwise
            pts = resample(pts, OUTLINE_TOL * coarse, OUTLINE_STEP * (1.4 if level > LIP[1] else 1))
            if len(pts) < 3:
                continue
            first = len(coords)
            coords += pts; level_of += [level] * len(pts)
            edges += [(first + i, first + (i + 1) % len(pts)) for i in range(len(pts))]
    # extra points inside the glow around the nose point, where the body curves too sharply for edge-to-edge faces
    step = LINE_WIDTH / 4
    for a in range(-5, 6):
        for b in range(-5, 6):
            p2 = Vector((a * step, b * step))
            if field(surface(p2.x, p2.y))[0] < -0.12:
                coords.append(p2); level_of.append(0.0)
    verts2d, _, tris, origin, _, _ = delaunay_2d_cdt(coords, edges, [], 0, 1e-5)

    def inside(p2):
        return field(surface(p2.x, p2.y))[0]

    tip = Vector((0, BODY_LENGTH + point_shape()[0], 0))

    def stand(p2, level):
        """3D place of an outline point. The glow is flat from side to side; the lip eases into the body."""
        p = surface(p2.x, p2.y)
        _, mid, size = field(p)
        # at a sharp tip the surface direction flips from one side to the other, so shapes cross it level
        t = min((mid - tip).length / LINE_WIDTH, 1.0)
        t = t * t * (3 - 2 * t)
        up = Vector((0, 1, 0)).lerp(nose_normal(mid), t).normalized()
        anchor = tip.lerp(mid, t)
        bulge = max((anchor - p).dot(up), 0.0)   # how far the body falls away from the shape's middle
        if level <= LIP[1]:
            return p + up * (bulge + (GLOW_RISE if level == 0 else RIM_RISE))
        w = (level - LIP[1]) / (LIP[-1] - LIP[1])
        near = (p - mid).length
        edge = max(near - (level - LIP[1]) * size, 0.0)
        bulge *= (edge / max(near, 1e-6)) ** 2
        return p + (up * (bulge + RIM_RISE)) * (1 - w) ** 2.2 + nose_normal(p) * 0.008 * w

    bm = bmesh.new(); bm.from_mesh(obj.data)
    layer = bm.loops.layers.float_color["Attribute"]
    made, new_faces = {}, {}
    for tri in tris:
        c = sum((verts2d[i] for i in tri), Vector((0, 0))) / 3
        n = inside(c)
        if n > LIP[-1]:
            continue
        vs = []
        for i in tri:
            if i not in made:
                level = level_of[origin[i][0]] if origin[i] else min(levels, key=lambda l: abs(l - inside(verts2d[i])))
                made[i] = bm.verts.new(stand(verts2d[i], level))
            vs.append(made[i])
        # face outward: judged on the flat pattern, because surface directions are unreliable at a sharp tip
        p0, p1, p2 = (verts2d[i] for i in tri)
        if (p1.x - p0.x) * (p2.y - p0.y) - (p1.y - p0.y) * (p2.x - p0.x) > 0:
            vs.reverse()
        f = bm.faces.new(vs)
        f.smooth = True
        code = GLOW if n < 0 else PRIMARY
        for loop in f.loops:
            loop[layer] = code
        new_faces[f] = code
    # hard edges: only where glow meets primary
    for e in {e for f in new_faces for e in f.edges}:
        e.smooth = len({new_faces[f] for f in e.link_faces if f in new_faces}) < 2
    bm.to_mesh(obj.data); bm.free()


def contours(grid):
    """Closed outlines where grid crosses zero (marching triangles), in grid coordinates."""
    neg = grid < 0
    link, place = {}, {}

    def cross(p, q):
        key = (p, q) if p < q else (q, p)
        if key not in place:
            a, b = grid[key[0]], grid[key[1]]
            w = min(max(a / (a - b), 0.001), 0.999)
            place[key] = (key[0][0] + (key[1][0] - key[0][0]) * w, key[0][1] + (key[1][1] - key[0][1]) * w)
        return key

    mixed = neg[:-1, :-1].astype(int) + neg[1:, :-1] + neg[:-1, 1:] + neg[1:, 1:]
    for a, b in zip(*np.nonzero((mixed > 0) & (mixed < 4))):
        a, b = int(a), int(b)
        p00, p10, p11, p01 = (a, b), (a + 1, b), (a + 1, b + 1), (a, b + 1)
        for tri in ((p00, p10, p11), (p00, p11, p01)):
            cut = [cross(p, q) for p, q in zip(tri, tri[1:] + tri[:1]) if neg[p] != neg[q]]
            if cut:
                link.setdefault(cut[0], []).append(cut[1])
                link.setdefault(cut[1], []).append(cut[0])
    loops, seen = [], set()
    for start in link:
        if start in seen:
            continue
        loop, here = [], start
        while here is not None:
            seen.add(here); loop.append(place[here])
            here = next((k for k in link[here] if k not in seen), None)
        loops.append(loop)
    return loops


def resample(pts, tol, step):
    """Fewest points that stay within tol of the closed outline, with no edge longer than step."""
    far = max(range(len(pts)), key=lambda i: (pts[i] - pts[0]).length)
    keep = {0, far}
    todo = [(0, far), (far, len(pts))]
    while todo:
        i, j = todo.pop()
        a, b = pts[i], pts[j % len(pts)]
        d = b - a
        worst, at = 0.0, None
        for k in range(i + 1, j):
            w = min(max((pts[k] - a).dot(d) / max(d.length_squared, 1e-12), 0), 1)
            e = (pts[k] - a - d * w).length
            if e > worst:
                worst, at = e, k
        if at is not None and (worst > tol or sum((pts[k + 1] - pts[k]).length for k in range(i, j - 1)) > step):
            if worst <= tol:
                at = (i + j) // 2
            keep.add(at)
            todo += [(i, at), (at, j)]
    return [pts[i] for i in sorted(keep)]


def lobe_cuts(pts, lobes):
    """Which segments of a half cross-section to split. pts: (side, up), top to bottom.
    lobes: (first, tip, last) point numbers. One split above and one below each tip, at the sharpest bend."""
    bend = [0.0] * len(pts)
    for k in range(1, len(pts) - 1):
        bend[k] = abs((pts[k] - pts[k - 1]).angle_signed(pts[k + 1] - pts[k], 0.0))
    return sorted(max(range(a, b), key=lambda i: bend[i] + bend[i + 1])
                  for first, tip, last in lobes for a, b in ((first, tip), (tip, last)))


def spaced(count, cuts):
    """count equal steps from 0 to 1, with the steps listed in cuts halved."""
    return sorted([i / count for i in range(count + 1)] + [(i + 0.5) / count for i in cuts])


def nose_shell():
    """Half ellipsoid + straight band, cut back to stay SHELL_GAP away from the core. No boolean:
    each lengthwise strip just stops where it would get too close."""
    half_w, r = CORE_RADIUS - CORE_SHOWING, NOSE_RADIUS
    depth, curve = point_shape()
    n, dome = NOSE_AROUND, NOSE_DOME_ROWS
    verts, faces = [], []

    # where a strip ends, measured on the inner wall so the gap is true there.
    # Sides: stop short of the core. Top and bottom: rounded tail that reaches back past it.
    ia, ih = half_w - SHELL_THICKNESS, r - SHELL_THICKNESS

    def inner_edge(q):
        c, s = section(q)
        return Vector((ia * c, shell_end(q), ih * s))

    ring = RING
    if not ring:
        # space the strips evenly along the cut edge, so the curve stays smooth where it turns fast
        # one quarter is spaced, then mirrored, so left/right and top/bottom match exactly
        dense = [math.pi / 2 * k / 4000 for k in range(4001)]
        length = [0.0]
        for a0, a1 in zip(dense, dense[1:]):
            length.append(length[-1] + (inner_edge(a1) - inner_edge(a0)).length)
        m = n // 4

        def at(spots):
            angles = [dense[min(bisect.bisect_left(length, length[-1] * u - 1e-9), 4000)] for u in spots]
            angles[-1] = math.pi / 2
            return angles
        quarter = at(spaced(m, ()))
        if LOBES:       # top quarter only; the mirror below makes the one under the tip
            def strays(i):      # how far the true curve gets from the flat face between loop i and the next
                p = [Vector((r * section(q)[1], half_w * section(q)[0]))
                     for q in at([(i + j / 8) / m for j in range(9)] + [1.0])[:-1]]
                along = (p[-1] - p[0]).normalized()
                return max(abs(along.cross(v - p[0])) for v in p)
            quarter = at(spaced(m, (max(range(m), key=strays),)))
        half = quarter + [math.pi - q for q in quarter[-2::-1]]
        angles = half + [2 * math.pi - q for q in half[-2:0:-1]]
        ring = []
        for q in angles:
            c, sq = section(q)
            ring.append((half_w * c, r * sq, (half_w - SHELL_THICKNESS) * c, (r - SHELL_THICKNESS) * sq,
                         c, inner_edge(q).y))      # outer x z, inner x z, how high up, where it ends
    n = len(ring)

    def add(p):
        verts.append(p)
        return len(verts) - 1

    t = SHELL_THICKNESS
    tip = None if RIDGE else add((0, BODY_LENGTH + depth + PEAK, 0))
    out, inn = [], []
    for i, (x, z, ix, iz, c, end) in enumerate(ring):
        strip = []
        for k in range(0 if RIDGE else 1, dome + 1):      # row 0 is the ridge
            f = math.pi / 2 * k / dome
            across = math.sin(f) ** (2 * curve)
            y = BODY_LENGTH + depth * math.cos(f) + PEAK * (1 - across) ** 4   # 4th power: sides curve inward
            y -= RIDGE_ROUND * (1 - math.sqrt(max(1 - c * c, 0))) * (1 - across) ** 2   # c: how high up this strip is
            rx, rz, high = x, z, half_w
            if PLAIN:
                u = min(math.cos(f) / ARM_FADE, 1)      # 0 at the start of the curve, 1 where the arms are gone
                u = u * u * (3 - 2 * u)
                (px, pz), high = PLAIN[i], PLAIN[0][0]
                fx, fz = FILLED[i]
                g = max(1 - math.cos(f) / ARM_NOTCH, 0)              # how much of the notch is left
                rx, rz = fx + (px - fx) * u + (x - fx) * g, fz + (pz - fz) * u + (z - fz) * g
            strip.append(add((rx * across + RIDGE * high * c * (1 - across), y, rz * across)))   # x is the upright side
        bend = max(end, NOSE_FLARE_START)           # straight to here in one face, then cuts for the flare
        strip += [add((x, bend + (end - bend) * k / NOSE_FLARE_ROWS, z)) for k in range(NOSE_FLARE_ROWS + 1)]
        out.append(strip)
        x, z = ix, iz
        front = max(end, -FACE)   # the inside wall only shows between the face and the lip
        bend = max(end, min(front, NOSE_FLARE_START))
        inn.append([add((x, front, z))] +
                   [add((x, bend + (end - bend) * k / NOSE_FLARE_ROWS, z)) for k in range(NOSE_FLARE_ROWS + 1)])
    outside = set()   # faces that carry decoration (bake_nose.unroll)
    for i in range(n):
        j = (i + 1) % n
        s0, s1 = out[i], out[j]
        first = len(faces)
        if not RIDGE:
            faces.append((tip, s0[0], s1[0]))
        faces += [(s0[k], s0[k + 1], s1[k + 1], s1[k]) for k in range(len(s0) - 1)]
        outside.update(range(first, len(faces)))
        faces.append((s0[-1], inn[i][-1], inn[j][-1], s1[-1]))      # back lip
        faces += [(inn[i][k + 1], inn[i][k], inn[j][k], inn[j][k + 1])   # short inside wall
                  for k in range(len(inn[i]) - 1)]
    # the infill: the face, and its skin half way into the shell wall, so no slit shows
    deep = min(-FACE + FACE_DEPTH, BODY_LENGTH)   # never past where the point starts
    ys = (-FACE, -FACE + NOSE_FLARE_START, deep)  # the cut follows the flare
    rows = [[add(((r[0] + r[2]) / 2, y, (r[1] + r[3]) / 2)) for r in ring] for y in ys]
    faces.append(tuple(rows[0]))
    for a, b in zip(rows, rows[1:]):
        faces += [(a[i], b[i], b[(i + 1) % n], a[(i + 1) % n]) for i in range(n)]
    me = bpy.data.meshes.new("appendage_1-nose")
    me.from_pydata(verts, [], faces)
    me.update()
    mark = me.attributes.new("outside", 'BOOLEAN', 'FACE')
    for i in outside:
        mark.data[i].value = True
    bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)   # strips that end before the flare
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:
        f.smooth = True
    bm.to_mesh(me); bm.free()
    me.set_sharp_from_angle(angle=math.radians(35))
    o = bpy.data.objects.new("appendage_1-nose", me)
    bpy.context.scene.collection.objects.link(o)
    return o


def flare(obj):
    """Bend the back ends of the nose (shell and band together) outward, more toward the tips."""
    a, h = CORE_RADIUS - CORE_SHOWING, NOSE_RADIUS
    for v in obj.data.vertices:
        if v.co.y < NOSE_FLARE_START:
            w = (NOSE_FLARE_START - v.co.y) / (NOSE_FLARE_START + NOSE_TAIL)
            v.co += Vector((v.co.x / a ** 2, 0, v.co.z / h ** 2)).normalized() * NOSE_FLARE * w ** 2
    obj.data.update()


def arm_field(x, z):
    """About the distance outside the forked cross-section (negative = inside). x sideways, z up."""
    x = abs(x)
    bw, bh = ARM_BODY
    d = (((x / bw) ** 3 + abs(z / bh) ** 3) ** (1 / 3) - 1) * bh
    for angle, reach, size in ENGINE_ARMS:
        a = math.radians(angle)
        u, v = x * math.cos(a) + z * math.sin(a), z * math.cos(a) - x * math.sin(a)   # along, across the arm
        r = ARM_ROOT + (0.63 * size + 0.22 - ARM_ROOT) * min(max(u / reach, 0), 1)    # end is sized to its mount
        e = (max(u - reach, -u, 0) ** 3 + abs(v) ** 3) ** (1 / 3) - r
        h = max(ARM_FILLET - abs(d - e), 0) / ARM_FILLET
        d = min(d, e) - h * h * ARM_FILLET / 4
    return d


def arm_outline(inset=0.0, samples=720):
    """Right half of the cross-section, top to bottom, as (x, z), moved `inset` m inward."""
    pts = []
    for k in range(samples + 1):
        a = math.pi / 2 - math.pi * k / samples
        c, s = math.cos(a), math.sin(a)
        r = 9.0
        while arm_field(r * c, r * s) > 0:
            r -= 0.05
        lo, hi = r, r + 0.05
        for _ in range(20):
            mid = (lo + hi) / 2
            lo, hi = (mid, hi) if arm_field(mid * c, mid * s) <= 0 else (lo, mid)
        x, z, e = lo * c, lo * s, 1e-4
        gx = arm_field(x + e, z) - arm_field(x - e, z) if k not in (0, samples) else 0.0   # middle line: straight up/down
        gz = arm_field(x, z + e) - arm_field(x, z - e)
        g = math.hypot(gx, gz)
        pts.append((max(x - inset * gx / g, 0.0), z - inset * gz / g))
    return pts


def arm_ring(n, cuts=()):
    """The cross-section list nose_shell wants, for a forked engine. Mirrored left/right."""
    outer, inner = arm_outline(), arm_outline(SHELL_THICKNESS)
    keep = CORE_RADIUS + SHELL_GAP
    far = max(math.hypot(*p) for p in inner)
    ends = []
    for x, z in inner:        # near the core: stop short of it. Further out: reach forward, most at the arm tips.
        d = math.hypot(x, z)
        ends.append(math.sqrt(keep ** 2 - d * d) if d < keep else -ENGINE_TAIL * math.sqrt((d - keep) / (far - keep)))
    length = [0.0]
    for k in range(1, len(inner)):
        length.append(length[-1] + math.dist((*inner[k], ends[k]), (*inner[k - 1], ends[k - 1])))
    half, right = n // 2, []
    for u in spaced(half, cuts):
        k = min(bisect.bisect_left(length, length[-1] * u - 1e-9), len(inner) - 1)
        (ox, oz), (ix, iz) = outer[k], inner[k]
        right.append((oz, ox, iz, ix, math.cos(math.pi * u), ends[k]))   # nose coordinates: up first
    return right + [(a, -b, c, -d, e, f) for a, b, c, d, e, f in right[-2:0:-1]]


def arm_tips(pts):
    """Point number of each arm's tip in a right half cross-section, top to bottom."""
    angle = [math.degrees(math.atan2(p.y, p.x)) for p in pts]
    arms = sorted((a for a, _, _ in ENGINE_ARMS), reverse=True)
    mids = [90] + [(a + b) / 2 for a, b in zip(arms, arms[1:])] + [-90]
    return [max((k for k in range(len(pts)) if lo <= angle[k] <= hi), key=lambda k: pts[k].length)
            for hi, lo in zip(mids, mids[1:])]


def filled_ring(ring):
    """ring with the notch between each pair of neighbouring arms bridged by a straight run."""
    half = len(ring) // 2
    pts = [Vector((r[1], r[0])) for r in ring[:half + 1]]       # right side, (side, up), top to bottom
    tips = arm_tips(pts)
    out = list(pts)
    for a, b in zip(tips, tips[1:]):
        hull = []
        for p in pts[a:b + 1]:
            while len(hull) > 1 and (hull[-1] - hull[-2]).cross(p - hull[-1]) >= 0:
                hull.pop()
            hull.append(p)
        for k in range(a + 1, b):
            d = pts[k].normalized()
            for p0, p1 in zip(hull, hull[1:]):                  # where the ray through the point meets the bridge
                if d.cross(p0) * d.cross(p1) <= 0:
                    e = p1 - p0
                    out[k] = d * max(p0.cross(e) / d.cross(e), pts[k].length)
                    break
    right = [(p.y, p.x) for p in out]
    return right + [(a, -b) for a, b in right[-2:0:-1]]


def plain_ring(n, half_w, half_h, cuts=()):
    """n points around a plain oval (same oval as the unforked engine), in the order of arm_ring."""
    pts, length = [], [0.0]
    for k in range(2001):
        a = math.pi * k / 2000
        c, s = math.cos(a), math.sin(a)
        pts.append((half_h * math.copysign(abs(c) ** (2 / ENGINE_SQUARE), c), half_w * abs(s) ** (2 / ENGINE_SQUARE)))
        if k:
            length.append(length[-1] + math.dist(pts[-1], pts[-2]))
    right = [pts[min(bisect.bisect_left(length, length[-1] * u - 1e-9), 2000)] for u in spaced(n // 2, cuts)]
    return right + [(a, -b) for a, b in right[-2:0:-1]]


def mounts():
    """(x, z, size, tilt in degrees) of each weapon mount on the right side."""
    if not ENGINE_ARMS:
        return [(x, 0.0, size, 0.0) for x, size in mount_spots()]
    out = []
    for angle, reach, size in ENGINE_ARMS:
        a = math.radians(angle)
        x, z = reach * math.cos(a), reach * math.sin(a)
        for i, k in ((-1, -1), (1, -1), (1, 1), (-1, 1)):      # every corner inside the shell, clear of the core
            cx = x + size / 2 * (i * math.cos(a) - k * math.sin(a))
            cz = z + size / 2 * (i * math.sin(a) + k * math.cos(a))
            assert arm_field(cx, cz) < -SHELL_THICKNESS, "mount pokes through the arm"
            assert math.hypot(cx, cz) > CORE_RADIUS, "mount is behind the core: move the arm out"
        out.append((x, z, size, angle))
    return out


def mount_spots():
    """(x of centre, size) of each weapon mount on the right side. The left side mirrors it."""
    x, spots = CORE_RADIUS + 0.05, []
    for size in MOUNTS:
        spots.append((x + size / 2, size))
        x += size + MOUNT_SPACING
    return spots


def engine_width():
    """ENGINE_WIDTH, or more if the outer corner of a mount would poke through the shell. Forked: set by the arms."""
    if ENGINE_ARMS:
        return 2 * max(x for x, _ in arm_outline())
    inner, n = ENGINE_HEIGHT / 2 - SHELL_THICKNESS, ENGINE_SQUARE
    need = max((x + size / 2) / (1 - (size / 2 / inner) ** n) ** (1 / n) for x, size in mount_spots())
    return max(ENGINE_WIDTH, math.ceil((need + SHELL_THICKNESS) * 20 + 1) / 10)


def engine_shell():
    """Same code as the nose with other numbers, then turned: wide side to side, point aft."""
    g = globals()
    half = engine_width() / 2
    depth = half * (1 + min(ENGINE_ROUND, 0) * (1 - ENGINE_FLAT_DEPTH))
    height, ring, plain, filled = ENGINE_HEIGHT, None, None, None
    if ENGINE_ARMS:
        mounts()                                  # checks they fit
        pts = [Vector((r[1], r[0])) for r in arm_ring(ARM_AROUND)[:ARM_AROUND // 2 + 1]]
        tips = arm_tips(pts)
        edges = [0] + [(a + b) // 2 for a, b in zip(tips, tips[1:])] + [len(pts) - 1]     # one lobe per arm
        cuts = lobe_cuts(pts, list(zip(edges, tips, edges[1:])))
        ring = arm_ring(ARM_AROUND, cuts)
        filled = filled_ring(ring)
        plain = plain_ring(ARM_AROUND, engine_width() / 2, ENGINE_HEIGHT / 2, cuts)
        height = 2 * max(abs(p[0]) for p in ring)
    swap = dict(RING=ring, PLAIN=plain, FILLED=filled, CORE_SHOWING=CORE_RADIUS - height / 2, NOSE_RADIUS=engine_width() / 2,
                BODY_LENGTH=ENGINE_BODY, NOSE_DOME_ROWS=ENGINE_DOME_ROWS, NOSE_TAIL=ENGINE_TAIL,
                NOSE_POINT=0.0, POINT_DEPTH=(depth,) * 3, PEAK=max(ENGINE_ROUND, 0) * ENGINE_PEAK * half,
                RIDGE=max(ENGINE_ROUND, 0) * ENGINE_RIDGE,
                RIDGE_ROUND=max(ENGINE_ROUND, 0) * ENGINE_RIDGE_ROUND, NOSE_AROUND=ENGINE_AROUND, POINT_CURVE=(0.5,) * 3,
                SECTION=ENGINE_SQUARE, LOBES=True,
                FACE=WALL_FRONT)
    keep = {k: g[k] for k in swap}
    g.update(swap)
    try:
        o = nose_shell()
        flare(o)
    finally:
        g.update(keep)
    o.data.transform(Matrix(((0, 0, 1, 0), (0, -1, 0, 0), (1, 0, 0, 0), (0, 0, 0, 1))))   # a pure rotation
    o.name = o.data.name = "appendage_2-engine"
    return o


def engine_block():
    """Flat outline seen from above (rounded front), pulled up into a slab."""
    w, h = BLOCK_WIDTH / 2, BLOCK_HEIGHT / 2
    arc = [math.pi * k / BLOCK_ARC for k in range(BLOCK_ARC + 1)]
    outline = [(w, -BLOCK_BACK)] + [(w * math.cos(a), BLOCK_FRONT - w + w * math.sin(a)) for a in arc] + [(-w, -BLOCK_BACK)]
    n = len(outline)
    verts = [(x, y, z) for z in (-h, h) for x, y in outline]
    faces = [tuple(range(n - 1, -1, -1)), tuple(range(n, 2 * n))]
    faces += [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)]
    me = bpy.data.meshes.new("structure_1-block")
    me.from_pydata(verts, [], faces)
    me.update()
    for f in me.polygons:
        f.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(35))
    o = bpy.data.objects.new("structure_1-block", me)
    bpy.context.scene.collection.objects.link(o)
    return o


def _ends(shape):
    """(start, end, radius) of a thruster shape as 2D vectors."""
    if shape[0] == "c":
        return Vector(shape[1:3]), Vector(shape[1:3]), shape[3]
    return Vector(shape[1:3]), Vector(shape[3:5]), shape[5]


def thrusters_fit(shapes, half_width, forked):
    """True if nothing overlaps and nothing passes the shell edge."""
    placed = []
    for shape in shapes:
        a, b, r = _ends(shape)
        spine = [a.lerp(b, k / 24) for k in range(25)]
        placed.append((spine, r))
        if min(a.x, b.x) > 0:
            placed.append(([Vector((-p.x, p.y)) for p in spine], r))
        if r < THRUSTER_SMALLEST - 0.005 and shape[0] == "c":
            return False
        out = r + THRUSTER_LIP[1]
        for p in spine:
            far = abs(p.x) + out
            if far > half_width * THRUSTER_REACH:
                return False
            if not forked:
                room = THRUSTER_TALL * max(1 - (abs(p.x) / half_width) ** ENGINE_SQUARE, 0) ** (1 / ENGINE_SQUARE)
                if abs(p.y) + out > room + 0.02:
                    return False
    return all((p - q).length >= r + t + THRUSTER_GAP - 0.01
               for i, (one, r) in enumerate(placed) for two, t in placed[i + 1:] for p in one for q in two)


def random_thrusters(rng, style, pointiness):
    """One random set of thrusters that follows the Sol rules, for an engine style and ENGINE_ROUND."""
    g = globals()
    g["MOUNTS"], g["ENGINE_ARMS"] = ENGINE_STYLES[style]
    half, arms = engine_width() / 2, ENGINE_ARMS
    ridge = pointiness > 0          # nothing but a circle may sit on the point
    u = rng.uniform

    for attempt in range(4000):
        if attempt % 400 == 0:      # pick what to make once, then retry sizes, so tight kinds are not lost
            kind = rng.choice(("circle", "two circles", "bar") if arms else ("circles", "grill", "flat"))
            centre = rng.random() < 0.45
        shapes, inner = [], THRUSTER_RIDGE_CLEAR if ridge else THRUSTER_GAP / 2
        if centre:
            r = u(0.6, 0.85) if arms else u(0.65, 0.95)
            shapes.append(("c", 0, 0, r))
            inner = r + THRUSTER_GAP

        if arms:        # one lot per lobe, all the same kind; a bigger lobe gets a bigger one
            big = max(size for _, _, size in arms)
            base = u(0.25, 0.48) if kind == "bar" else u(0.3, 0.65) if kind == "circle" else u(0.25, 0.45)
            two = kind == "two circles"
            near, far = u(2.0, 2.6) if two else u(1.6, 2.4), u(3.3, 3.9) if two else u(3.2, 4.0)
            shrink = u(0.6, 1.0)
            for angle, _, size in arms:
                r = base * size / big
                if kind == "bar":
                    shapes.append(_arm(angle, near, far, r))
                elif kind == "circle":
                    shapes.append(_arm(angle, (near + far) / 2, (near + far) / 2, r))
                else:
                    shapes.append(_arm(angle, near, near, r))
                    shapes.append(_arm(angle, far, far, r * shrink))
        else:
            if kind == "circles":
                x, r = inner, u(0.4, 0.75)
                for i in range(rng.choice((1, 2, 3))):
                    x += r
                    shapes.append(("c", x, 0, r))
                    x += r + THRUSTER_GAP + u(0, 0.15)
                    r *= u(0.65, 1.0)
            elif kind == "grill":
                r = u(0.18, 0.46)
                count = 1 if r > GRILL_ONE else 2 if r > GRILL_TWO else 3
                h = u(0.45, 0.68)              # half length
                shrink = 1.0 if rng.random() < 0.5 else u(0.75, 0.92)
                step = 2 * r + THRUSTER_GAP + u(0.05, 0.6 if count == 1 else 0.3)
                if not ridge and not centre and rng.random() < 0.6:      # one bar in the middle
                    shapes.append(("b", 0, -h, 0, h, r))
                    x = step
                else:
                    x = inner + r + (u(0, 1.2) if count == 1 else 0)
                for i in range(count):
                    tall = h * shrink ** i
                    shapes.append(("b", x, -tall, x, tall, r))
                    x += step
            else:
                rows = rng.choice((1, 2))
                r = u(0.3, 0.68) if rows == 1 else u(0.2, 0.3)
                end = u(2.2, 3.4)
                across = not ridge and not centre and rng.random() < 0.7    # one bar over the middle
                for z in ((0,) if rows == 1 else (-(r + THRUSTER_GAP / 2), r + THRUSTER_GAP / 2)):
                    shapes.append(("b", -end, z, end, z, r) if across else ("b", inner + r, z, end, z, r))
                    if not across and end - inner - r < 0.5:
                        shapes.pop()

        if any(_ends(s)[0].x != 0 or s[0] == "b" for s in shapes) and thrusters_fit(shapes, half, bool(arms)):
            return [tuple(round(v, 2) if isinstance(v, float) else v for v in s) for s in shapes]
    raise RuntimeError("no thruster set fits")


def thrusters(shell):
    """The engines on the back of the engine shell, welded into it."""
    bvh = BVHTree.FromPolygons([v.co for v in shell.data.vertices], [p.vertices for p in shell.data.polygons])

    def shell_y(x, z):
        """How far back the shell reaches at this spot, seen from behind."""
        hit = bvh.ray_cast(Vector((x, -40, z)), Vector((0, 1, 0)))[0]
        return (hit or bvh.find_nearest(Vector((x, -5, z)))[0]).y

    shapes = []
    for shape in THRUSTERS:
        if shape[0] == "c":
            _, x, z, r = shape
            a, b = Vector((x, z)), Vector((x, z))
        else:
            _, x0, z0, x1, z1, r = shape
            a, b = Vector((x0, z0)), Vector((x1, z1))
        shapes.append((shape[0], a, b, r))
        if min(a.x, b.x) > 0:
            shapes.append((shape[0], Vector((-a.x, a.y)), Vector((-b.x, b.y)), r))

    wall, rim = THRUSTER_LIP
    verts, faces, glows, rims = [], [], [], []
    for kind, a, b, r in shapes:
        length = (b - a).length
        d = (b - a) / length if length else Vector((1, 0))
        n = Vector((-d.y, d.x))
        steps = math.ceil(length / THRUSTER_STEP)
        cap = 12 if length else 16
        turn = lambda v, t: v * math.cos(t) + Vector((-v.y, v.x)) * math.sin(t)
        # once around the outline: (point on the middle line, outward direction)
        loop = [(a + d * (length * k / steps), n) for k in range(steps)]
        loop += [(b, turn(n, -math.pi * k / cap)) for k in range(cap)]
        loop += [(b - d * (length * k / steps), -n) for k in range(steps)]
        loop += [(a, turn(-n, -math.pi * k / cap)) for k in range(cap)]
        reach = r + rim
        if kind == "c":          # flat face, just behind the rearmost bit of shell under it
            face = min(shell_y(a.x + reach * i / 4 * math.cos(t / 8 * math.pi), a.y + reach * i / 4 * math.sin(t / 8 * math.pi))
                       for i in range(5) for t in range(16)) - THRUSTER_RISE
            glow_at = lambda p: face
        else:                    # bends with the shell along the bar, straight across it
            def glow_at(p):
                mid = a + d * (p - a).dot(d)
                under = lambda t: shell_y(mid.x + n.x * t, mid.y + n.y * t)
                y0, y1 = under(-reach), under(reach)
                line = lambda t: y0 + (y1 - y0) * (t + reach) / (2 * reach)
                back = min(0.0, min(under(reach * j / 4) - line(reach * j / 4) for j in range(-4, 5)))
                return line((p - a).dot(n)) + back - THRUSTER_RISE
        # rings from the middle outward: (distance from the middle line, what it is)
        rings = [(r, "glow"), (r + wall, "rim"), (r + rim, "rim")]
        if kind == "c":          # a bar's glow is only cut across, see below
            rings[:0] = [(0, "glow"), (r * 0.55, "glow")]
        glow_faces = sum(what == "glow" for _, what in rings) - 1
        first = len(verts)
        edge = []                # outer rim: (point seen from behind, how far it stands off the shell)
        for anchor, out in loop:
            for dist, what in rings:
                p = anchor + out * dist
                y = glow_at(p) - (THRUSTER_DEPTH if what == "rim" else 0)
                verts.append((p.x, y, p.y))
            edge.append((p, shell_y(p.x, p.y) - y))
        rims.append((a, b, r + rim, edge))
        m, mine = len(rings), []
        for i in range(len(loop)):
            j = (i + 1) % len(loop)
            for k in range(m - 1):
                mine.append(((first + i * m + k, first + i * m + k + 1, first + j * m + k + 1, first + j * m + k), k < glow_faces))
        if kind == "b":          # join each edge point to the one straight across from it, tip to tip
            count, tip = len(loop), steps + cap // 2
            for k in range(count // 2):
                ids = dict.fromkeys(i % count for i in (tip - k - 1, tip - k, tip + k, tip + k + 1))
                mine.append((tuple(first + i * m for i in ids), True))
        # all glow faces must look backward (-y); flip this shape if they do not
        facing = 0.0
        for f, is_glow in mine:
            if is_glow:
                pts = [Vector(verts[v]) for v in f]
                facing += sum((p.cross(q) for p, q in zip(pts, pts[1:] + pts[:1])), Vector()).y
        for f, is_glow in mine:
            faces.append(f[::-1] if facing > 0 else f)
            glows.append(is_glow)

    me = bpy.data.meshes.new("appendage_3-thrusters")
    me.from_pydata(verts, [], faces)
    me.update()
    for poly, is_glow in zip(me.polygons, glows):
        poly.material_index = int(is_glow)
    bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:           # hard edge only where glow meets primary
        e.smooth = not (len(e.link_faces) == 2 and e.link_faces[0].material_index != e.link_faces[1].material_index)
    bm.to_mesh(me); bm.free()
    colors = me.color_attributes.new("Attribute", 'FLOAT_COLOR', 'CORNER')
    for poly in me.polygons:
        for i in poly.loop_indices:
            colors.data[i].color = ENGINE if poly.material_index else PRIMARY
    weld(shell, me, rims, shell_y)
    bpy.data.meshes.remove(me)
    return shell


def weld(shell, part, rims, shell_y):
    """Join the thrusters into the shell: cut one hole around them and fill it, from the hole edge to every rim,
    with a surface that rises smoothly from the body to the rim. rims: (end a, end b, radius, rim points)."""
    def gap(p, a, b, r):
        """(distance from p to this rim, nearest spot on the rim), seen from behind."""
        ab = b - a
        t = max(0, min(1, (p - a).dot(ab) / ab.length_squared)) if ab.length else 0
        mid = a + ab * t
        v = p - mid
        return v.length - r, mid + (v.normalized() if v.length > 1e-6 else Vector((0, 1))) * r

    def lift(p):
        """How far the body is pulled back at this spot."""
        best = 0.0
        for a, b, r, edge in rims:
            d, q = gap(p, a, b, r)
            u = max(d, 0) / THRUSTER_BLEND
            if u >= 1:
                continue
            (p0, h0), (p1, h1) = sorted(edge, key=lambda e: (e[0] - q).length_squared)[:2]
            w0, w1 = (p1 - q).length, (p0 - q).length
            h = (h0 * w0 + h1 * w1) / (w0 + w1) if w0 + w1 > 1e-9 else h0
            best = max(best, h * (1 - u * u * (3 - 2 * u)))
        return best

    flat = lambda co: Vector((co.x, co.z))
    bm = bmesh.new(); bm.from_mesh(shell.data)
    bm.normal_update()
    outside = bm.faces.layers.bool["outside"]
    under = set()          # faces right below a rim point go, however they face
    tree = BVHTree.FromBMesh(bm)
    bm.faces.ensure_lookup_table()
    for _, _, _, edge in rims:
        for p, _ in edge:
            hit = tree.ray_cast(Vector((p.x, -40, p.y)), Vector((0, 1, 0)))[2]
            if hit is not None:
                under.add(bm.faces[hit])
    gone = set()
    for f in bm.faces:
        mid = f.calc_center_median()
        if not f[outside] or mid.y > 0:
            continue
        near = min(gap(flat(c), a, b, r)[0] for c in [v.co for v in f.verts] + [mid] for a, b, r, _ in rims)
        # the hole edge must stay clear of every rim seen from behind, so close to a rim even steep faces go
        if f in under or (near < THRUSTER_BLEND and f.normal.y < -0.15) or (near < HOLE_CLEAR and f.normal.y < 0.1):
            gone.add(f)
    hole = [e for e in {e for f in gone for e in f.edges} if any(f not in gone for f in e.link_faces)]
    rim_verts = list({v for e in hole for v in e.verts})
    inner = list({v for f in gone for v in f.verts if all(g in gone for g in v.link_faces)})
    inner = [v.co.copy() for v in inner]
    bmesh.ops.delete(bm, geom=list(gone), context='FACES')
    hole = [e for e in hole if e.is_valid]

    old = set(bm.edges)
    bm.from_mesh(part)
    outer = [e for e in bm.edges if e not in old and len(e.link_faces) == 1]
    points = list({v for e in hole + outer for v in e.verts})
    number = {v: i for i, v in enumerate(points)}
    coords = [flat(v.co) for v in points]
    edges = [(number[e.verts[0]], number[e.verts[1]]) for e in hole + outer]
    border = [(coords[i], coords[j]) for i, j in edges[:len(hole)]]
    outlines = [(coords[i], coords[j]) for i, j in edges[len(hole):]]

    def within(p, loops):
        inside = False
        for a, b in loops:
            if (a.y > p.y) != (b.y > p.y) and p.x < a.x + (b.x - a.x) * (p.y - a.y) / (b.y - a.y):
                inside = not inside
        return inside

    def in_rim(p, spare=0.0):
        return any(gap(p, a, b, r)[0] < spare for a, b, r, _ in rims)

    # points inside the hole: two rows along the blend, then the old shell points, none crowding another
    wanted = []
    for a, b, r, edge in rims:
        for step in (0.3, 0.65):
            for p, _ in edge:
                _, q = gap(p, a, b, r)
                t = max(0, min(1, (q - a).dot(b - a) / (b - a).length_squared)) if (b - a).length else 0
                mid = a + (b - a) * t
                wanted.append(q + (q - mid).normalized() * THRUSTER_BLEND * step)
    wanted += [flat(co) for co in inner]
    extra = []
    for p in wanted:
        if within(p, border) and not in_rim(p, 0.1) and all((p - q).length > 0.17 for q in coords + extra):
            extra.append(p)
    out2d, _, tris, origin, _, _ = delaunay_2d_cdt(coords + extra, edges, [], 0, 1e-5)
    made = {}

    def vert(i):
        if i not in made:
            known = [k for k in origin[i] if k < len(points)]
            if known:
                made[i] = points[known[0]]
            else:
                p = out2d[i]
                made[i] = bm.verts.new((p.x, shell_y(p.x, p.y) - lift(p), p.y))
        return made[i]

    color = bm.loops.layers.float_color["Attribute"]
    outside = bm.faces.layers.bool["outside"]     # adding the part moved the layers
    new = []
    for tri in tris:
        c = sum((out2d[i] for i in tri), Vector((0, 0))) / 3
        if not within(c, border) or within(c, outlines):      # between the hole edge and the rims only
            continue
        p0, p1, p2 = (out2d[i] for i in tri)
        if (p1 - p0).cross(p2 - p0) < 0:       # counter-clockwise in (x, z) looks backward
            tri = tri[::-1]
        f = bm.faces.new([vert(i) for i in tri])
        f.smooth = True
        f[outside] = True
        for loop in f.loops:
            loop[color] = PRIMARY
        new.append(f)
    for e in {e for f in new for e in f.edges}:
        e.smooth = True
    open_edges = sum(len(e.link_faces) != 2 for e in {e for f in new for e in f.edges} if e.is_valid)
    bm.to_mesh(shell.data); bm.free()
    shell["weld_open_edges"] = open_edges      # 0 = no gap anywhere in the joint


def halo_arch():
    return min(HALO_ARCH, HALO_ARCH_MAX, HALO_TARGET - HALO_BLADE_MIN)


def halo_legs():
    """Two legs only fit a small arch. A flat engine is shorter, so its limit is lower."""
    if HALO_LEGS == "both" and halo_arch() > HALO_TWO_LEGS_MAX + 0.4 * min(ENGINE_ROUND, 0) + 1e-6:
        return "rear"
    return HALO_LEGS


def halo_y():
    """Fore-aft place of the centre dot: a rear leg pushes the halo forward, a fore leg pulls it aft."""
    return {"both": HALO_Y, "rear": HALO_ONE_LEG_Y + halo_arch(), "fore": HALO_ONE_LEG_Y - halo_arch()}[halo_legs()]


def halo_tips():
    """Blade tips as (forward, outward) from the centre dot."""
    out, along = HALO_TARGET, HALO_LENGTH / 2
    room = max(along - halo_arch() - HALO_BLADE_MIN, 0)
    shift = HALO_SHIFT * min(HALO_SHIFT_MAX * along, room)
    arc = [Vector((shift + along * math.cos(math.pi * i / 720), out * math.sin(math.pi * i / 720))) for i in range(721)]
    run = [0.0]
    for a, b in zip(arc, arc[1:]):
        run.append(run[-1] + (b - a).length)
    return [arc[min(bisect.bisect_left(run, run[-1] * k / (HALO_BLADES - 1) - 1e-9), 720)] for k in range(HALO_BLADES)]


def halos(shell=None):
    """Ray halos. Swept cross-sections only: the blade bases and legs just sink into their neighbours.
    With no shell this is a halo part in its own frame: the origin is the attach point on the engine side
    (set HALO_Y and HALO_ONE_LEG_Y to 0 first), the arch centre is HALO_STANDOFF outward, the legs sink HALO_LEG_SINK deeper."""
    assert HALO_BLADES % 2 == 1
    bvh = BVHTree.FromPolygons([v.co for v in shell.data.vertices], [p.vertices for p in shell.data.polygons]) if shell else None
    side = engine_width() / 2 if shell else 0.0
    dot_x = side + HALO_STANDOFF
    attach, mid = halo_legs(), halo_y()
    verts, faces, glows, sharp = [], [], [], set()

    def foot(u):
        """How far below the dot (toward the ship) a leg must go to sink into the shell."""
        if not bvh:
            return HALO_STANDOFF + 0.25 + HALO_LEG_SINK
        half = HALO_ARCH_SIZE[0] * HALO_THICK / 2
        hits = [bvh.ray_cast(Vector((40, mid + u + k * half, 0)), Vector((-1, 0, 0)))[0] for k in (-1, 0, 1)]
        xs = [h.x for h in hits if h]       # a leg past the end of the shell hangs free
        return max(dot_x - min(xs) + 0.25, 0.0) if xs else 0.0   # deep enough for both edges of the leg

    def loft(rings, glow_edge=None, hard=()):
        """rings: lists of (forward, outward, up), all the same length. Both halos come from this."""
        n = len(rings[0])
        for mirror in (1, -1):
            first = len(verts)
            for ring in rings:
                verts.extend((mirror * (dot_x + v), mid + u, z) for u, v, z in ring)
            mine = []
            for i in range(len(rings) - 1):
                a, b = first + i * n, first + (i + 1) * n
                for k in range(n):
                    j = (k + 1) % n
                    mine.append(((a + k, a + j, b + j, b + k), glow_edge is not None and k == glow_edge[0] and i in glow_edge[1]))
                for k in hard:
                    sharp.add((a + k, b + k))
            centre = sum((Vector(v) for v in verts[first:]), Vector()) / (len(verts) - first)
            volume = 0.0
            for f, _ in mine:
                p = [Vector(verts[v]) - centre for v in f]
                volume += p[0].dot(p[1].cross(p[2])) + p[0].dot(p[2].cross(p[3]))
            for f, is_glow in mine:
                faces.append(f[::-1] if volume < 0 else f)
                glows.append(is_glow)

    w, h = (v * HALO_THICK for v in HALO_ARCH_SIZE)
    # arch cross-section (outward from the dot, up): sharp outer edge, rounded top and bottom, glow set into the inner face
    profile = [(0.5, 0), (0.22, 0.38), (-0.18, 0.5), (-0.5, 0.42), (-0.41, 0.31),
               (-0.41, -0.31), (-0.5, -0.42), (-0.18, -0.5), (0.22, -0.38)]
    # path: (forward, outward) on the middle line, outward direction, size
    path = []
    legs = {1: attach in ("fore", "both"), -1: attach in ("rear", "both")}

    def end(s):
        u = s * halo_arch()
        if legs[s]:
            return [((u, -foot(u)), (s, 0), 1.0)]
        return [((u - s * 0.24, -HALO_STUB), (s, 0), 0.0), ((u, -HALO_STUB / 2), (s, 0), 0.7)]
    path += end(1)
    arc_first = len(path)
    for i in range(HALO_ARC_CUTS + 1):
        t = math.pi * i / HALO_ARC_CUTS
        d = (math.cos(t), math.sin(t))
        path.append(((halo_arch() * d[0], halo_arch() * d[1]), d, 1.0))
    path += end(-1)[::-1]
    rings = [[(p[0] + d[0] * r * w * k, p[1] + d[1] * r * w * k, z * h * k) for r, z in profile] for p, d, k in path]
    loft(rings, glow_edge=(4, range(arc_first, arc_first + HALO_ARC_CUTS)), hard=(0, 3, 4, 5, 6))

    w, h = (v * HALO_THICK for v in HALO_BLADE_SIZE)
    lens = [(0.5, 0), (0.22, 0.46), (-0.22, 0.46), (-0.5, 0), (-0.22, -0.46), (0.22, -0.46)]
    for tip in halo_tips():
        d = tip.normalized()
        n = Vector((-d.y, d.x))
        base = d * (halo_arch() - 0.18 * HALO_ARCH_SIZE[0] * HALO_THICK)   # where the arch is tallest: end stays hidden
        loft([[(base.x + n.x * a * w, base.y + n.y * a * w, z * h) for a, z in lens],
              [(tip.x, tip.y, 0)] * len(lens)], hard=(0, 3))

    me = bpy.data.meshes.new("appendage_4-halos")
    me.from_pydata(verts, [], faces)
    me.update()
    for poly, is_glow in zip(me.polygons, glows):
        poly.material_index = int(is_glow)
    bm = bmesh.new(); bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    for f in bm.faces:
        f.smooth = True
    for a, b in sharp:
        e = bm.edges.get((bm.verts[a], bm.verts[b]))
        if e:
            e.smooth = False
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bm.to_mesh(me); bm.free()
    colors = me.color_attributes.new("Attribute", 'FLOAT_COLOR', 'CORNER')
    for poly in me.polygons:
        for i in poly.loop_indices:
            colors.data[i].color = GLOW if poly.material_index else PRIMARY
    o = bpy.data.objects.new(me.name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def halo_points(shell):
    """Attach point for a halo on each side of an engine module: an empty on the outer surface, child of the engine."""
    bvh = BVHTree.FromPolygons([v.co for v in shell.data.vertices], [p.vertices for p in shell.data.polygons])
    hit = bvh.ray_cast(Vector((40, HALO_ONE_LEG_Y, 0)), Vector((-1, 0, 0)))[0]
    assert hit, "no engine side at the halo attach point"
    for side, sign in (("r", 1), ("l", -1)):
        e = bpy.data.objects.new(f"AttachEmpty_halo_{side}_{ENGINE_STYLE}", None)
        e.empty_display_type = 'ARROWS'
        e.location = (sign * hit.x, HALO_ONE_LEG_Y, 0)   # the engine is symmetric left/right
        e.parent = shell
        bpy.context.scene.collection.objects.link(e)


def random_decoration(rng):
    """One random pick of the decoration parameters, inside the class rules."""
    lines = rng.choice((0, 1, 2, 3, 4))
    circle = rng.random() < 0.5 or (lines == 0 and rng.random() < 0.7)
    dot = rng.random() < 0.4 or (lines == 0 and not circle)

    def length():
        return 1 if rng.random() < 0.5 else round(rng.uniform(LINE_MIN, 0.85), 2)
    pair = length() if lines >= 3 else 0
    return dict(
        DOT=round(rng.uniform(DOT_MIN, 0.8 if circle else DOT_MAX[0]), 2) if dot else 0,
        CIRCLE=round(rng.random(), 2) if circle else None,
        LINE_WIDTH=round(rng.uniform(0.45, 0.75), 2),
        LINE_V=length() if lines else 0,
        LINE_H=length() if lines in (2, 4) else 0,
        LINE_PAIR=pair,
        PAIR_ANGLE=rng.randint(25, 70))


def build():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.data.orphans_purge(do_recursive=True)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=CORE_RADIUS, segments=CORE_SEGMENTS, ring_count=CORE_RINGS)
    core = bpy.context.object
    core.name = core.data.name = "core_1-orb"
    bpy.ops.object.shade_smooth()
    paint(core, SECONDARY)

    nose = nose_shell()
    paint(nose, PRIMARY)
    glow(nose)
    flare(nose)

    globals()["MOUNTS"], globals()["ENGINE_ARMS"] = ENGINE_STYLES[ENGINE_STYLE]
    shell = engine_shell()
    paint(shell, PRIMARY)
    halo_points(shell)
    thrusters(shell)
    halos(shell)
    paint(engine_block(), PRIMARY)


def render(name, view, wire=True, frame=None):
    """view: 'top' (nose = up), 'side' (nose = right), 'angle' (front) or 'back'."""
    sc = bpy.context.scene
    meshes = [o for o in sc.objects if o.type == 'MESH']
    temp, mats = [], {}

    def mat(color):
        if color not in mats:
            mats[color] = bpy.data.materials.new("preview"); mats[color].diffuse_color = color
        return mats[color]

    grey = (0.55, 0.55, 0.55, 1)
    for o in meshes:
        data = o.data.color_attributes["Attribute"].data
        o.data.materials.clear()
        for p in o.data.polygons:
            code = tuple(round(v) for v in data[p.loop_start].color)
            m = mat((PREVIEW[code] if code in (GLOW, ENGINE) else grey) if wire else PREVIEW[code])
            if m.name not in o.data.materials:
                o.data.materials.append(m)
            p.material_index = o.data.materials.find(m.name)
        if wire:
            w = o.copy(); w.data = o.data.copy(); sc.collection.objects.link(w)
            w.data.materials.clear(); w.data.materials.append(mat((0.05, 0.05, 0.05, 1)))
            for p in w.data.polygons:
                p.material_index = 0
            mod = w.modifiers.new("w", 'WIREFRAME'); mod.thickness = 0.018; mod.use_even_offset = False
            temp.append(w)
    pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
    size = max(max(p[i] for p in pts) - min(p[i] for p in pts) for i in range(3))
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam); temp.append(cam)
    cam.data.type = 'ORTHO'; cam.data.ortho_scale = frame[0] if frame else size * 1.35
    d = Vector({'top': (0, 0, 1), 'side': (1, 0, 0), 'angle': (-1, 1, 0.8), 'front': (0, 1, 0), 'rear': (0, -1, 0), 'back': (-0.5, -1, 0.35)}[view]).normalized()
    center = Vector([(max(p[i] for p in pts) + min(p[i] for p in pts)) / 2 for i in range(3)])
    if frame:
        center = Vector(frame[1])   # fixed framing, so variants can be compared
    cam.location = center + d * 100
    cam.rotation_euler = (0, 0, 0) if view == 'top' else (-d).to_track_quat('-Z', 'Y').to_euler()
    sc.camera = cam
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.display.shading.light = 'STUDIO'
    sc.display.shading.color_type = 'MATERIAL'
    sc.render.resolution_x = sc.render.resolution_y = 800
    sc.render.film_transparent = False
    sc.render.filepath = DIR + "journal/" + name + ".png"
    bpy.ops.render.render(write_still=True)
    for o in temp:
        bpy.data.objects.remove(o, do_unlink=True)
    for o in meshes:
        o.data.materials.clear()
    for m in mats.values():
        bpy.data.materials.remove(m)
    bpy.data.orphans_purge(do_recursive=True)


def render_game(name, view, frame=None):
    """Approximation of the in-game look: Sol materials (data/factions/sol.tres), sun light, dark space."""
    src = [o for o in bpy.context.scene.objects if o.type == 'MESH']
    sc = bpy.data.scenes.new("game_preview")
    made, mats = [], {}
    looks = {PRIMARY: (0.8, 0.45, 0.0, 0.0), SECONDARY: (1.0, 0.15, 0.6, 0.0), GLOW: (0.0, 0.5, 0.0, 1.6),
             ENGINE: (0.0, 0.5, 0.0, 1.6)}   # metallic, roughness, clearcoat, emission
    for code, (metal, rough, coat, glow) in looks.items():
        m = bpy.data.materials.new("game"); m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = PREVIEW[code]
        b.inputs["Metallic"].default_value = metal
        b.inputs["Roughness"].default_value = rough
        b.inputs["Coat Weight"].default_value = coat
        b.inputs["Emission Color"].default_value = PREVIEW[code]
        b.inputs["Emission Strength"].default_value = glow
        mats[code] = m
    for o in src:
        c = o.copy(); c.data = o.data.copy(); sc.collection.objects.link(c); made.append(c)
        data = c.data.color_attributes["Attribute"].data
        c.data.materials.clear()
        for m in mats.values():
            c.data.materials.append(m)
        for p in c.data.polygons:
            p.material_index = list(mats).index(tuple(round(v) for v in data[p.loop_start].color))
    world = bpy.data.worlds.new("space"); world.use_nodes = True; sc.world = world
    nt = world.node_tree
    out = nt.nodes["World Output"]
    seen, lit = nt.nodes["Background"], nt.nodes.new("ShaderNodeBackground")
    seen.inputs["Color"].default_value = (0.004, 0.005, 0.01, 1)
    lit.inputs["Color"].default_value = (0.25, 0.27, 0.33, 1)   # what the metal reflects
    path, mix = nt.nodes.new("ShaderNodeLightPath"), nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(path.outputs["Is Camera Ray"], mix.inputs[0])
    nt.links.new(lit.outputs[0], mix.inputs[1]); nt.links.new(seen.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    for energy, color, d in ((4.0, (1, 0.95, 0.85), (-0.6, 0.4, 0.7)), (1.2, (0.6, 0.7, 1), (0.8, -0.5, 0.3))):
        l = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN'))
        l.data.energy = energy; l.data.color = color
        l.rotation_euler = (-Vector(d)).to_track_quat('-Z', 'Y').to_euler()
        sc.collection.objects.link(l); made.append(l)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); made.append(cam)
    cam.data.type = 'ORTHO'; cam.data.ortho_scale = frame[0] if frame else 13.0
    d = Vector({'top': (0, 0, 1), 'side': (1, 0, 0), 'angle': (-1, 1, 0.8), 'front': (0, 1, 0)}[view]).normalized()
    cam.location = Vector(frame[1] if frame else (0, 2, 0)) + d * 100
    cam.rotation_euler = (0, 0, 0) if view == 'top' else (-d).to_track_quat('-Z', 'Y').to_euler()
    sc.camera = cam
    sc.render.engine = 'BLENDER_EEVEE'
    sc.view_settings.view_transform = 'Standard'
    sc.render.resolution_x = sc.render.resolution_y = 800
    sc.render.filepath = DIR + "journal/" + name + ".png"
    bpy.ops.render.render(write_still=True, scene=sc.name)
    bpy.data.scenes.remove(sc)
    for o in made:
        bpy.data.objects.remove(o, do_unlink=True)
    for m in mats.values():
        bpy.data.materials.remove(m)
    bpy.data.worlds.remove(world)
    bpy.data.orphans_purge(do_recursive=True)

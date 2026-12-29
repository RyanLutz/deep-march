"""Shared helpers of the Rust Warlords small fleet (pirate_rust_<class>.py). The shell kit is the Doomsday's.
Rust look: RED = rust, GREEN = bare metal, YELLOW = lit glass, BLUE = engine throat (flat aft face only).
Frame: +Y forward, +Z up, metres; port is -X. Parts are drawn in ship coordinates; a part's origin is its seat.
Stats, sizes, core, roles and prices are read from the Draugr class of the same size position.
Audit exceptions (by intent, as the Doomsday): closed shells set into the main form, centre parts not symmetric.
floating() fails the build when a shell of a part touches no other shell of it.
"""
import json, math, os, re
import bpy, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sizes import omf, omf_parts

SHIPS = os.path.abspath(os.path.dirname(__file__) + "/../../../content/ships") + "/"
RED, GREEN, YELLOW, BLUE = (1, 0, 0, 1), (0, 1, 0, 1), (1, 1, 0, 1), (0, 0, 1, 1)
UP = Vector((0, 0, 1))


def paint(color, faces, col):
    for f in faces:
        for loop in f.loops:
            loop[color] = col


class Part:
    def __init__(self):
        self.bm = bmesh.new()
        self.color = self.bm.loops.layers.color.new("Color")

    def loft(self, rings, col=RED, painter=None, cap0=None, cap1=None):
        """A closed tube through rings of equal size. painter(row, segment) may give a face its own colour."""
        bm, n = self.bm, len(rings[0])
        vs = [[bm.verts.new(p) for p in r] for r in rings]
        faces, seg = [], {}
        for s in range(len(vs) - 1):
            for i in range(n):
                a, b = vs[s], vs[s + 1]
                f = seg[s, i] = bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
                paint(self.color, [f], (painter and painter(s, i)) or col)
                faces.append(f)
        for ring, c in ((vs[0][::-1], cap0), (vs[-1], cap1)):
            f = bm.faces.new(ring)
            paint(self.color, [f], c or col)
            faces.append(f)
        bmesh.ops.recalc_face_normals(bm, faces=faces)
        return seg

    def prism(self, outline, z0, z1, col=RED, top=None, shrink=1.0):
        """Vertical prism from an (x, y) outline; the top is scaled by `shrink` about its centre."""
        cx = sum(p[0] for p in outline) / len(outline)
        cy = sum(p[1] for p in outline) / len(outline)
        return self.loft([[(x, y, z0) for x, y in outline],
                          [(cx + (x - cx) * shrink, cy + (y - cy) * shrink, z1) for x, y in outline]], col, cap1=top or col)

    def beam(self, a, b, w, h=None, col=RED, w1=None):
        """A square bar from a to b; w1 = width at b."""
        a, b = Vector(a), Vector(b)
        d = (b - a).normalized()
        u = d.cross(UP if abs(d.z) < 0.95 else Vector((1, 0, 0))).normalized()
        v = u.cross(d)
        h = h or w
        rings = []
        for p, k in ((a, 1.0), (b, (w1 / w) if w1 else 1.0)):
            rings.append([p + (u * sx * w + v * sz * h) * 0.5 * k for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
        self.loft(rings, col)

    def nozzle(self, outline, x, z, y0, y1, lip=.55, col=RED):
        """Open engine from y0 aft to y1. outline(grow) -> [(x, z)]. A lip, a dark sunk wall, a blue bottom (the
        engine point)."""
        st = [(y0, 0), (y1 + lip * 3, 0), (y1 + lip * 3, .35), (y1, .35), (y1, -lip), (y1 + lip * .96, -lip * 1.18)]
        self.loft([[(x + a, y, z + c) for a, c in outline(g)] for y, g in st], col,
                  painter=lambda s, i: GREEN if s == 4 else None, cap1=BLUE)

    def spike(self, base, direction, length, width, col=GREEN, thick=None):
        """A welded blade: a diamond root, one point. The root sits 0.3 m inside the surface."""
        d = Vector(direction).normalized()
        base = Vector(base) - d * 0.3
        u = d.cross(UP if abs(d.z) < 0.95 else Vector((1, 0, 0))).normalized()
        v = u.cross(d)
        t = thick or width * 0.6
        ring = [self.bm.verts.new(base + p) for p in (u * width / 2, v * t / 2, -u * width / 2, -v * t / 2)]
        tip = self.bm.verts.new(base + d * (length + 0.3))
        faces = [self.bm.faces.new((ring[i], ring[(i + 1) % 4], tip)) for i in range(4)]
        faces.append(self.bm.faces.new(ring[::-1]))
        paint(self.color, faces, col)
        bmesh.ops.recalc_face_normals(self.bm, faces=faces)

    def pipe(self, path, r, col=GREEN, n=6, flange=True, mouth=None):
        """A round pipe along a polyline. flange: a thicker collar at the start. mouth: a sunk open end."""
        pts = [Vector(p) for p in path]
        dirs = [(b - a).normalized() for a, b in zip(pts, pts[1:])]
        u = dirs[0].cross(UP if abs(dirs[0].z) < 0.95 else Vector((1, 0, 0))).normalized()
        for d in dirs[1:]:      # a flat path keeps its side axis square to the bend plane, so no ring collapses
            if dirs[0].cross(d).length > 0.1:
                u = dirs[0].cross(d).normalized()
                break
        rings = []

        def ring(p, d, rad):
            nonlocal u
            u = (u - d * u.dot(d)).normalized()
            v = d.cross(u)
            return [p + (u * math.cos(2 * math.pi * i / n) + v * math.sin(2 * math.pi * i / n)) * rad for i in range(n)]

        for i, p in enumerate(pts):
            d = dirs[0] if i == 0 else dirs[-1] if i == len(pts) - 1 else (dirs[i - 1] + dirs[i]).normalized()
            rings.append(ring(p, d, r))
        if flange:
            rings = [ring(pts[0], dirs[0], r * 1.35), ring(pts[0] + dirs[0] * 0.5, dirs[0], r * 1.35),
                     ring(pts[0] + dirs[0] * 0.5, dirs[0], r)] + rings[1:]
        cap1 = col
        if mouth:
            end, d = pts[-1], dirs[-1]
            rings += [ring(end, d, r * 1.3), ring(end + d * 0.7, d, r * 1.3), ring(end + d * 0.7, d, r * 0.85),
                      ring(end - d * 0.5, d, r * 0.7)]
            cap1 = mouth
        self.loft(rings, col, cap1=cap1)

    def chain(self, a, b, sag, link=1.3, col=GREEN):
        """A hanging chain of chunky links, every second link turned 90 degrees."""
        a, b = Vector(a), Vector(b)

        def at(t):
            return a.lerp(b, t) - UP * sag * 4 * t * (1 - t)

        length = sum((at((i + 1) / 20) - at(i / 20)).length for i in range(20))
        count = max(2, round(length / (link * 0.72)))
        for k in range(count):
            p, q = at(k / count), at((k + 1) / count)
            d = (q - p).normalized()
            side = d.cross(UP if abs(d.z) < 0.95 else Vector((1, 0, 0))).normalized()
            u = (side if k % 2 else side.cross(d)).normalized()
            w = d.cross(u)
            c, hl, hw, s = (p + q) / 2, link * 0.5, link * 0.33, link * 0.11
            outline = [(-hl, -hw), (hl, -hw), (hl, hw), (-hl, hw)]
            rings = [[c + d * (x * fx) + u * (y * fy) + w * z for x, y in outline]
                     for fx, fy, z in ((1, 1, -s), (1, 1, s), (.55, .35, s), (.55, .35, -s))]
            bm = self.bm
            vs = [[bm.verts.new(p_) for p_ in r] for r in rings]
            faces = [bm.faces.new((vs[j][i], vs[j][(i + 1) % 4], vs[(j + 1) % 4][(i + 1) % 4], vs[(j + 1) % 4][i]))
                     for j in range(4) for i in range(4)]
            paint(self.color, faces, col)
            bmesh.ops.recalc_face_normals(bm, faces=faces)

    def box(self, x0, x1, y0, y1, z0, z1, col=RED, top=None, shrink=1.0):
        self.prism([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], z0, z1, col, top, shrink)

    def pad(self, x, y, z, half, z0=None):
        """The round foundation under a turret: a drum from z0 with a top flange; its top is at z."""
        z0 = z - .7 if z0 is None else z0
        st = [(z0, half * .9), (z - .35, half * .9), (z - .35, half), (z, half)]
        self.loft([[(x + r * math.cos(2 * math.pi * (i + .5) / 10), y + r * math.sin(2 * math.pi * (i + .5) / 10), h)
                    for i in range(10)] for h, r in st], RED, painter=lambda s, i: GREEN if s == 2 else None)

    def sleeve(self, x, z, y0, y1, r, col=GREEN):
        """The collar a barrel comes out of: a round tube along +Y with a dark sunk face."""
        st = [(y0, r), (y1, r * 1.1), (y1, r * .8), (y1 - .2, r * .7)]
        self.loft([[(x + q * math.cos(2 * math.pi * i / 8), y, z - q * math.sin(2 * math.pi * i / 8))
                    for i in range(8)] for y, q in st], col, cap1=GREEN)

    # ── fleet forms ──────────────────────────────────────────────────────────
    def body(self, stations, col=RED, painter=None, cap0=None, cap1=None):
        """A chamfered hull through stations (y, port x, starboard x, bottom z, top z). Segments 0 1 8 9 = top,
        2 7 = sides."""
        rings = []
        for y, a, b, z0, z1 in stations:
            c, w, h = (a + b) / 2, (b - a) / 2, z1 - z0
            right = [(c + w * .62, z1), (b, z1 - h * .3), (b, z0 + h * .3), (c + w * .6, z0)]
            left = [(2 * c - x, z) for x, z in right[::-1]]
            rings.append([(x, y, z) for x, z in [(c, z1)] + right + [(c, z0)] + left])
        return self.loft(rings, col, painter, cap0, cap1)

    def slab(self, outline, z, t, col=RED, edge=None):
        """A flat plate (wing, fin foot) from an (x, y) outline, t thick about z; the top is a little smaller."""
        cx = sum(p[0] for p in outline) / len(outline)
        cy = sum(p[1] for p in outline) / len(outline)
        k = 1 - min(.12, t * .2)
        self.loft([[(x, y, z - t / 2) for x, y in outline],
                   [(cx + (x - cx) * k, cy + (y - cy) * k, z + t / 2) for x, y in outline]],
                  col, painter=(lambda s, i: edge) if edge else None, cap1=col)

    def fin(self, root, tip, t, col=GREEN):
        """An upright blade: root = (x, y lead, y trail, z), tip the same."""
        rings = []
        for (x, lead, trail, z), k in ((root, 1.0), (tip, .45)):
            rings.append([(x - t * k / 2, lead, z), (x + t * k / 2, lead, z),
                          (x + t * k / 2, trail, z), (x - t * k / 2, trail, z)])
        self.loft(rings, col)

    def canopy(self, x, y0, y1, z, hw, h):
        """A raked cockpit from y0 (aft) to y1 (fore): rust frame, two lit panes."""
        def ring(y, w, t):
            return [(x - w, y, z - .15), (x + w, y, z - .15), (x + w * .6, y, z + t), (x - w * .6, y, z + t)]
        d = y1 - y0
        self.loft([ring(y0, hw, h * .7), ring(y0 + d * .45, hw * .95, h), ring(y1, hw * .7, .02)])
        for s in (-1, 1):
            self.beam((x + s * hw * .32, y0 + d * .22, z + h * .88), (x + s * hw * .3, y0 + d * .48, z + h),
                      hw * .42, .08, YELLOW)
            self.beam((x + s * hw * .29, y0 + d * .56, z + h * .84), (x + s * hw * .25, y0 + d * .82, z + h * .34),
                      hw * .36, .08, YELLOW)

    def socket(self, x, yf, z, r, back):
        """A fixed gun socket: an eight-sided cheek from `back` to a bare collar with a sunk face at yf."""
        st = [(back, .55), (back + (yf - back) * .25, 1.0), (yf - r * .7, 1.0), (yf - r * .65, 1.2), (yf, 1.2),
              (yf, .66), (yf - r * .35, .55)]
        self.loft([[(x + r * k * math.cos(math.pi / 8 + i * math.tau / 8), y,
                     z - r * k * math.sin(math.pi / 8 + i * math.tau / 8)) for i in range(8)] for y, k in st],
                  RED, painter=lambda s, i: GREEN if s in (2, 3, 4) else None, cap1=GREEN)

    def drum(self, x, z, y0, y1, r, col=RED, n=10, hoops=2):
        """An oil drum: an open nozzle from y0 (fore) to y1 with bare hoops."""
        lip = r * .2
        self.nozzle(round_(r - lip * .3, n), x, z, y0, y1, lip, col)
        L = y0 - y1
        for k in range(hoops):
            y = y0 - L * (.2 + .3 * k)
            self.loft([[(x + a, yy, z + c) for a, c in round_(r * 1.08, n)(0)] for yy in (y, y - L * .08)], GREEN)

    def box_engine(self, x, z, y0, y1, hw, hh, col=RED, bands=2):
        """A square box engine with bare bands."""
        lip = min(hw, hh) * .2
        self.nozzle(rect(hw - lip * .3, hh - lip * .3), x, z, y0, y1, lip, col)
        L = y0 - y1
        for k in range(bands):
            y = y0 - L * (.2 + .3 * k)
            self.loft([[(x + a, yy, z + c) for a, c in rect(hw * 1.08, hh * 1.08)(0)] for yy in (y, y - L * .08)],
                      GREEN)

    def stack(self, x, y, z, h, r, lean=.45, col=GREEN):
        """An exhaust stack that rises and bends aft, open at the top."""
        self.pipe([(x, y, z - .3), (x, y, z + h * .7), (x, y - h * lean, z + h)], r, col, 6, True, col)

    def teeth(self, a, b, n, direction, length, width, col=GREEN):
        """A row of n spikes at equal steps from a to b."""
        a, b = Vector(a), Vector(b)
        for i in range(n):
            self.spike(a.lerp(b, (i + .5) / n), direction, length, width, col)

    def claw(self, pts, w, col=RED):
        """A jointed grapple arm: beams through pts, a pin at every joint, a hooked bare tip at the last."""
        pts = [Vector(p) for p in pts]
        for i, (a, b) in enumerate(zip(pts[:-2], pts[1:-1])):
            self.beam(a, b, w * (1 - .15 * i), w * (1 - .15 * i), col, w * (.85 - .15 * i))
            self.pipe([b - UP * w * .75, b + UP * w * .75], w * .55, GREEN, 6, False)
        self.spike(pts[-2], pts[-1] - pts[-2], (pts[-1] - pts[-2]).length, w * 1.1, GREEN)


# Warlord engine shapes: oil drum, square box, exhaust pipe bundle. An outline is f(grow) -> [(x, z)].
def round_(r, n=12):
    return lambda g: [((r + g) * math.cos(2 * math.pi * (i + .5) / n), (r + g) * math.sin(2 * math.pi * (i + .5) / n))
                      for i in range(n)]


def rect(hw, hh):
    return lambda g: [(hw + g, hh + g), (-hw - g, hh + g), (-hw - g, -hh - g), (hw + g, -hh - g)]


MATERIAL = None


def mesh_of(name, bm):
    bent = [f for f in bm.faces if len(f.verts) > 4 or len(f.verts) == 4 and
            max(abs((v.co - f.calc_center_median()).dot(f.normal)) for v in f.verts) > 0.04]
    bm.normal_update()
    if bent:
        bmesh.ops.triangulate(bm, faces=bent, quad_method="SHORT_EDGE", ngon_method="BEAUTY")
    bm.normal_update()
    assert all(len(e.link_faces) == 2 for e in bm.edges), f"{name}: open edges"
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        e.smooth = e.calc_face_angle() < math.radians(34)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(MATERIAL)
    me.color_attributes.active_color_index = me.color_attributes.render_color_index = 0
    return me



def octa_ring(p, x, y, stations, n=10, col=RED, cap=None, painter=None):
    """A round upright solid: stations = (z, radius)."""
    p.loft([[(x + r * math.cos(2 * math.pi * (i + .5) / n), y + r * math.sin(2 * math.pi * (i + .5) / n), z)
             for i in range(n)] for z, r in stations], col, painter, cap1=cap or col)


# Rust gun house per size. Frame: pivot at the base centre, guns along +Y.
TURRET = {
    "large": {"ring": 3.0, "w": 2.6, "yb": -2.9, "yf": 1.9, "h": 2.8, "gz": 1.7, "gy": 1.9, "gx": (-1.25, 1.25),
              "mant": (2.35, 1.6, 2.45, .6, 2.7), "sleeve": (.75, 3.1), "plates": 3},
    "medium": {"ring": 2.0, "w": 1.65, "yb": -2.0, "yf": 1.2, "h": 1.9, "gz": 1.15, "gy": 1.25, "gx": (0.0,),
               "mant": (1.15, .95, 1.65, .4, 1.9), "sleeve": (.6, 2.25), "plates": 2},
    "small": {"ring": .85, "w": .7, "yb": -.85, "yf": .5, "h": .85, "gz": .52, "gy": .5, "gx": (0.0,),
              "mant": (.5, .4, .7, .18, .85), "sleeve": (.26, .95), "plates": 2},
}


def turret_mesh(size):
    t = TURRET[size]
    R, w, yb, yf, h, gz = (t[k] for k in ("ring", "w", "yb", "yf", "h", "gz"))
    p = Part()
    # base ring with equal bolt lugs
    octa_ring(p, 0, 0, [(-.15, R), (.35, R), (.55, R * .88)], 10, GREEN)
    for i in range(4):
        c, sn = math.cos(math.pi * (i + .5) / 2), math.sin(math.pi * (i + .5) / 2)
        p.beam((c * (R - .15), sn * (R - .15), .2), (c * (R + .3), sn * (R + .3), .2), .55, .45, RED)

    def ring(y, kw, kh):
        return [(x * kw, y, .4 + (z - .4) * kh) for x, z in ((-w, .4), (w, .4), (w, h * .62), (w * .6, h),
                                                             (-w * .6, h), (-w, h * .62))]

    p.loft([ring(yb, .72, .8), ring(yb + .8, 1, 1), ring(yf - .5, 1, 1), ring(yf, .94, .94)])
    # welded plates: the same count each side, equal steps, two colours in turn
    n = t["plates"]
    step = (yf - .5 - (yb + .8)) / n
    for i in range(n):
        y0 = yb + .8 + step * i
        for d in (-1, 1):
            col = GREEN if (i + (d > 0)) % 2 else RED
            p.box(*sorted((d * (w - .1), d * (w + .16 + .07 * (i % 2)))), y0 + .08, y0 + step + .06, .55, h * .6, col)
            p.beam((d * w * .93, y0 + step / 2, h * .66), (d * w * .66, y0 + step / 2, h * .97), step * .78, .22, col)
            p.spike((d * w, y0 + step / 2, h * .5), (d, -.25, .3), R * .34, R * .2, GREEN)
    for y in (yb + 1.0, yf - 1.0):                                   # weld straps over the roof
        p.box(-w * .62, w * .62, y - .18, y + .18, h - .1, h + .16, GREEN)
    for d in (-1, 1):                                                # twin exhausts on the bustle
        x = d * w * .42
        p.pipe([(x, yb + .9, h * .7), (x, yb - .15, h * .85), (x, yb - .15, h + .4)], w * .13, GREEN, 6, False, GREEN)
    # mantlet: a thick scrap plate with a brow, one collar per gun
    mw, y0, y1, z0, z1 = t["mant"]
    p.box(-mw, mw, y0, y1, z0, z1, RED)
    p.box(-mw - .2, mw + .2, y1 - .55, y1 + .2, z1 - .15, z1 + .25, GREEN)
    p.box(-mw - .2, mw + .2, y1 - .5, y1 + .12, z0 - .15, z0 + .2, GREEN)
    for d in (-1, 1):
        p.box(*sorted((d * (mw - .25), d * (mw + .2))), y1 - .5, y1 + .15, z0, z1, GREEN)
    r, end = t["sleeve"]
    for x in t["gx"]:
        p.sleeve(x, gz, y1 - .3, end, r)
    return mesh_of("turret_" + size, p.bm)




def floating(name, bm):
    """Every shell of a part must touch (or sit inside) the rest: nothing floats."""
    left, shells = set(bm.faces), []
    while left:
        stack, piece = [left.pop()], []
        while stack:
            f = stack.pop()
            piece.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g in left:
                        left.remove(g)
                        stack.append(g)
        verts = list({v for f in piece for v in f.verts})
        at = {v: i for i, v in enumerate(verts)}
        shells.append((BVHTree.FromPolygons([v.co for v in verts], [[at[v] for v in f.verts] for f in piece], epsilon=.03),
                       [v.co.copy() for v in verts]))

    def inside(p, tree):
        hits, o, d = 0, p.copy(), Vector((.5377, .6131, .5781)).normalized()
        while (hit := tree.ray_cast(o, d)[0]) is not None and hits < 64:
            hits, o = hits + 1, hit + d * .05
        return hits % 2

    def touch(a, b):
        return a[0].overlap(b[0]) or inside(a[1][0], b[0]) or inside(b[1][0], a[0])

    seen, todo = {0}, [0]
    while todo:
        i = todo.pop()
        for j in range(len(shells)):
            if j not in seen and touch(shells[i], shells[j]):
                seen.add(j)
                todo.append(j)
    loose = [tuple(round(x, 1) for x in shells[j][1][0]) for j in range(len(shells)) if j not in seen]
    if loose:
        print("FLOATING", name, len(loose), "of", len(shells), "shells, at", loose[:12])


def link(name, data, parent=None, loc=(0, 0, 0), yaw=0.0):
    ob = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent, ob.location = parent, Vector(loc)
    ob.rotation_euler.z = yaw
    return ob


WEAPON = {"small": "autocannon-small", "medium": "autocannon-medium", "large": "autocannon-large"}


def build(cls, display, blurb, draugr, parts, mount_size_check=True):
    """parts = [(slot, draugr part whose numbers it takes, seat (None for the hull), make() -> Part, mounts)].
    mounts = [(id, "socket" | "turret", size, x, y, z, yaw degrees)] in ship coordinates; a large turret has two guns,
    the second id ends in _b."""
    global MATERIAL
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    MATERIAL = bpy.data.materials.new("pirate_vertex_colour")
    MATERIAL.use_nodes = True
    attr = MATERIAL.node_tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Color"
    MATERIAL.node_tree.links.new(attr.outputs["Color"],
                                 MATERIAL.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    text = open(SHIPS + draugr + "/ship.tres").read()
    ref = {k: json.loads(v) for k, v in re.findall(r"^(\w+) = (\{.*\})$", text, re.M)}
    turrets, stats, types = {}, {}, {}
    seats = {slot: seat for slot, _, seat, _, _ in parts if seat is not None}
    for slot, src, seat, make, mounts in parts:
        name = slot + "_A01"
        part = make()
        floating(name, part.bm)
        origin = Vector(seat or (0, 0, 0))
        for v in part.bm.verts:
            v.co -= origin
        ob = link(name, mesh_of(name, part.bm))
        if seat is None:
            for other, at in seats.items():
                link(f"Mount_{other}__{name}", None, ob, at)
        else:
            link(f"Mount_hull__{name}", None, ob)
        have = {}
        for mid, kind, size, x, y, z, yaw in mounts:
            pos = Vector((x, y, z)) - origin
            if kind == "turret":
                if size not in turrets:
                    turrets[size] = turret_mesh(size)
                t = TURRET[size]
                base = link(f"turret_{mid}__{name}", turrets[size], ob, pos, math.radians(yaw))
                for k, gx in enumerate(t["gx"]):
                    hid = mid + ("_b" if k else "")
                    link(f"HardpointEmpty_{hid}_{omf(size)}__{name}", None, base, (gx, t["gy"], t["gz"]))
                    have[hid] = size
            else:
                link(f"HardpointEmpty_{mid}_{omf(size)}__{name}", None, ob, pos)
                have[mid] = size
        entry = {k: v for k, v in ref["part_stats"][src + "_A01"].items() if k != "hardpoints"}
        entry["kind"] = "scrap"
        for m in entry.get("module_slots", []):
            m["id"] = slot.lower() + "_" + m["id"].split("_", 1)[1]
        if have:
            entry["hardpoints"] = have
        stats[name] = entry
        for hid in have:
            types[hid] = next(t for k, t in (("full", "full_turret"), ("partial", "partial_turret"), ("fixed", "fixed"))
                              if k in hid.split("_"))
    sizes = {h: s for e in stats.values() for h, s in e.get("hardpoints", {}).items()}
    old = ref["part_stats"]
    want = sorted(omf(s) for e in old.values() for s in e.get("hardpoints", {}).values())
    assert not mount_size_check or sorted(map(omf, sizes.values())) == want, (sorted(sizes.values()), want)
    os.makedirs(SHIPS + cls, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=SHIPS + cls + "/kit.blend")

    arcs = [v for v in ref["turret_arcs"].values()]
    loadout = ref["default_loadout"]
    data = {
        "base_stats": ref["base_stats"], "part_stats": omf_parts(stats),
        "hardpoint_types": types,
        "turret_arcs": {h: (360 if t == "full_turret" else 180) for h, t in types.items() if t.endswith("turret")},
        "default_loadout": {"weapons": {h: WEAPON[sizes[h]] for h in types}, "fire_groups": {h: [1] for h in types},
                            "core": loadout["core"], "modules": loadout["modules"]},
        "kit": {"parts_file": "kit.blend", "slots": [{"parts": {s: s + "_%s"}, "ids": ["A01"]} for s, *_ in parts],
                "joins": [[s, "hull", "Mount_" + s, "Mount_hull"] for s in seats], "centre": True},
        "variants": {cls + "_a": {"display_name": display, "rarity": next(iter(ref["variants"].values()))["rarity"],
                                  "kit_id": "kit:" + "-".join(["A01"] * len(parts))}},
        "assets": {}, "effects": ref["effects"],
    }
    keep = "".join(re.findall(r"^(?:class_type|size_class|roles|base_value|core_size) = .*\n", text, re.M))
    open(SHIPS + cls + "/ship.tres", "w").write(f'''[gd_resource type="Resource" load_steps=2 format=3]

[ext_resource type="Script" path="res://core/resources/ShipDefinition.gd" id="1"]

[resource]
script = ExtResource("1")
ship_class = "{cls}"
display_name = "{display}"
{keep}description = "Rust Warlords {blurb} Numbers from assets/blender/shipgen/pirate_{cls}.py."
''' + "".join(f"{k} = {json.dumps(v)}\n" for k, v in data.items()))
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == "MESH")
    lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
    for slot, *_ in parts:
        for v in bpy.data.objects[slot + "_A01"].data.vertices:
            p = v.co + Vector(seats.get(slot, (0, 0, 0)))
            for i in range(3):
                lo[i], hi[i] = min(lo[i], p[i]), max(hi[i], p[i])
    print(f"BUILT {cls} tris {tris} size x {hi.x - lo.x:.1f} y {hi.y - lo.y:.1f} z {hi.z - lo.z:.1f}")

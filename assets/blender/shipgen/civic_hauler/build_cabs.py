"""Civic hauler cockpits, one part per role: A bulk cargo, B mining, C armed convoy, D passenger.
Traced from the top and side views of the design sheet. Run after build_hull.py:
    Blender -b --python build_cabs.py -- <picture folder>
"""
import math, os, sys
import bpy, bmesh
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from plotkit import materials, loft, recess, groove, mats

SEAT = Vector((0, (430 - 190) / 20.2, (1030 - 975) / 20.2))        # the hull's cab mount
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
materials()

# hull top along Y (front to back), from build_hull.py's stations
TOP = [(17.33, 1.39), (16.34, 1.83), (11.39, 3.17), (7.67, 3.96), (4.21, 4.16), (.5, 4.16), (-1.24, 4.85)]


def top(y):
    for (ya, za), (yb, zb) in zip(TOP, TOP[1:]):
        if y >= yb:
            return za + (zb - za) * (ya - y) / (ya - yb)
    return TOP[-1][1]


def ring(y, wb, wt, z, m=.5, sink=.35):
    """6 points: flat roof (half wt, height z), sloped side down to half wb, foot sunk into the hull.
    m: how far the side slope reaches down, 0..1 of the height above the hull."""
    z = max(z, top(y) + .1)
    mid, base = z - (z - top(y)) * m, top(y) - sink
    return [Vector((px, y, pz)) for px, pz in ((-wt, z), (wt, z), (wb, mid), (wb, base), (-wb, base), (-wb, mid))]


def deck(stations, **kw):
    bm, sides, caps = loft([ring(*s, **kw) for s in stations])
    return bm, sides, caps


def split(stations, i, n):
    """Cut segment i of a station list into n equal ones (one window per piece)."""
    a, b = stations[i], stations[i + 1]
    return stations[:i] + [tuple(p + (q - p) * k / n for p, q in zip(a, b)) for k in range(n)] + stations[i + 1:]


def windows(bm, faces, rim=.18):
    for f in faces:                                                # one pane per face, hull between
        recess(bm, [f], rim, (0, 0, -.1), mat=2)


def octa_disc(x, y, z, r, n=12):
    return [Vector((x + r * math.cos(a), y + r * math.sin(a), z)) for a in (math.pi / n + i * 2 * math.pi / n for i in range(n))]


def foot():
    """Each cab forms out from the hull's seat outline, so no open seat shows around it."""
    bm, _, _ = loft([[Vector((x, y, top(y) + h)) for x, h in ((-w + .2, .12), (w - .2, .12), (w, .0), (w, -.35), (-w, -.35), (-w, .0))]
                     for y, w in ((16.0, .95), (11.39, 2.1), (8.0, 2.5))])
    return bm


def finish(pieces, role):
    seat = foot()
    pieces = pieces + [seat]
    verts, faces, mi = [], [], []
    for bm in pieces:
        bm.verts.index_update()
        base = len(verts)
        verts += [v.co.copy() for v in bm.verts]
        for f in bm.faces:
            faces.append([base + v.index for v in f.verts]); mi.append(f.material_index)
        bm.free()
    me = bpy.data.meshes.new(f"Cab_{role}")
    me.from_pydata(verts, [], faces)
    for m in mats:
        me.materials.append(m)
    me.polygons.foreach_set("material_index", mi)
    ob = bpy.data.objects.new(me.name, me); bpy.context.collection.objects.link(ob)
    e = bpy.data.objects.new(f"Mount_cab__{role}", None); bpy.context.collection.objects.link(e)
    e.parent, e.location = ob, SEAT


def tier(levels, cuts=()):
    """A cab body seen in plan. levels: (right-half outline front to back, height or f(y)), bottom to top.
    cuts: {segment: pieces} splits an outline segment into equal panes. Returns bm, faces[level][edge], roof.
    Edge 0 is the front right corner, edge -1 the front, edge -2 the front left corner."""
    cuts = dict(cuts)

    def outline(pts):
        out = [pts[0]]
        for i, (p, q) in enumerate(zip(pts, pts[1:])):
            n = cuts.get(i, 1)
            out += [(p[0] + (q[0] - p[0]) * k / n, p[1] + (q[1] - p[1]) * k / n) for k in range(1, n + 1)]
        return out

    rings = []
    for pts, z in levels:
        r = outline(pts)
        r = r + [(-x, y) for x, y in reversed(r)]
        rings.append([Vector((x, y, z(y) if callable(z) else z)) for x, y in r])
    bm, sides, caps = loft(rings)
    return bm, sides, caps[1]


foot_z = lambda y: top(y) - .35
above = lambda h, cap=99: (lambda y: min(top(y) + h, cap))


def panes(bm, sides, level, right, rim=.14, corners=True):
    """Glaze the front, both front corners (if `corners`) and the first `right` side panes each side."""
    n = len(sides[level])
    edges = [n - 1] + ([n - 2, 0] if corners else []) + [i for k in range(1, right + 1) for i in (k, n - 2 - k)]
    windows(bm, [sides[level][i] for i in edges], rim)


# A: bulk cargo. A small cab with a square windshield, and a tall cargo hump with a roof hatch.
cab, s, roof = tier([([(.75, 15.7), (1.5, 14.6), (2.0, 11.5), (2.1, 7.8)], foot_z),
                     ([(.75, 15.4), (1.5, 14.4), (1.95, 11.5), (2.05, 7.8)], above(.3)),
                     ([(.7, 14.0), (1.2, 13.4), (1.55, 11.0), (1.65, 7.8)], above(1.75)),
                     ([(.55, 13.5), (1.0, 13.0), (1.3, 10.8), (1.4, 7.8)], above(2.0))], cuts={1: 2})
panes(cab, s, 1, 2)
groove(cab, [roof], .45)
hump, _, hroof = tier([([(1.9, 9.3), (2.5, 8.4), (2.5, 1.0), (2.2, .3)], foot_z),
                       ([(1.9, 9.0), (2.5, 8.1), (2.5, 1.1), (2.2, .5)], 4.8),
                       ([(1.4, 7.6), (1.9, 6.9), (1.9, 1.5), (1.6, 1.0)], 5.8)])
groove(hump, [hroof], .45)
finish([cab, hump], "A")

# B: mining. A wide faceted canopy down to the hull sides, and one large sensor dome on a ringed base.
canopy, c, _ = loft([[Vector((-wt, y, z)), Vector((wt, y, z)), Vector((ws, y, top(y) + .25)), Vector((ws, y, top(y) - 1.1)),
                      Vector((-ws, y, top(y) - 1.1)), Vector((-ws, y, top(y) + .25))]
                     for y, ws, wt, z in ((16.6, 1.25, .7, 2.3), (12.6, 3.0, 1.6, 4.3), (8.2, 3.3, 1.9, 4.95))])
windows(canopy, [c[i][e] for i in (0, 1) for e in (0, 1, 5)], .14)
neck, _, _ = deck([(8.4, 3.0, 2.2, 4.95), (6.6, 2.7, 2.4, 4.85), (1.6, 2.7, 2.4, 4.85), (.8, 2.2, 1.8, 4.5)], m=.35)
ball, b, cap = loft([octa_disc(0, 4.3, z, r, 16) for z, r in (
    (4.5, 2.45), (5.0, 2.45), (5.0, 2.2), (5.5, 2.15), (5.5, 1.85), (6.2, 1.7), (6.75, 1.3), (7.05, .7))])
for f in b[0] + b[1]:
    f.material_index = 4
finish([canopy, neck, ball], "B")

# C: armed convoy. An armoured nose, a band of slit windows, a heavy brow that overhangs them.
def plan(front):
    return [(.9, front), (2.0, front - 1.1), (2.6, 11.2), (2.6, 7.4)]


brow_plan = [(1.0, 14.2), (2.15, 13.2), (2.75, 11.25), (2.7, 7.4)]
body, s, broof = tier([(plan(16.0), lambda y: min(top(y) - .35, 3.3)), (plan(16.0), above(.2, 3.5)), (plan(14.0), 3.35), (plan(13.7), 4.35),
                       (brow_plan, 4.35), (brow_plan, 4.65),
                       ([(.75, 13.2), (1.65, 12.4), (2.25, 11.0), (2.2, 7.4)], 5.15)], cuts={1: 2})
panes(body, s, 2, 2, .09)
groove(body, [broof], .35)
rear, _, rroof = tier([([(2.4, 8.2), (2.5, 7.5), (2.5, 1.2), (2.2, .4)], foot_z),
                       ([(2.0, 8.2), (2.1, 7.5), (2.1, 1.3), (1.8, .8)], 5.15)])
groove(rear, [rroof], .4)
plates = []
for sx in (-1, 1):
    plate, _, _ = loft([[Vector((sx * x, y, z)) for x, z in ((1.9, 5.45), (2.6, 5.45), (3.45, 4.7), (3.45, 3.6), (1.9, 3.6))]
                        for y in (8.6, 6.4)])
    bmesh.ops.recalc_face_normals(plate, faces=plate.faces)
    plates.append(plate)
finish([body, rear] + plates, "C")

# D: passenger. Two decks with windows around them. Both end before the top bay plot (Y -1.2).
head = above(1.45, 4.9)
low_plan = [(1.0, 15.3), (2.3, 14.4), (3.2, 9.6), (3.0, 6.0)]
lower, s, lroof = tier([(low_plan, foot_z),
                        (low_plan, lambda y: head(y) - .95),
                        ([(.95, 15.0), (2.15, 14.15), (3.0, 9.6), (2.8, 6.0)], head),
                        ([(.75, 14.4), (1.8, 13.7), (2.6, 9.6), (2.4, 6.0)], lambda y: head(y) + .25)],
                       cuts={1: 4, 2: 3})
panes(lower, s, 1, 6, .13, corners=False)
up_plan = [(.85, 12.3), (1.6, 11.6), (2.0, 4.4), (2.0, -1.1)]
upper, s, uroof = tier([(up_plan, foot_z),
                        (up_plan, 4.95),
                        ([(.8, 11.8), (1.45, 11.15), (1.8, 4.4), (1.8, -.9)], 5.95),
                        ([(.6, 11.3), (1.15, 10.8), (1.35, 4.4), (1.35, -.5)], 6.3)],
                       cuts={1: 5, 2: 2})
panes(upper, s, 1, 5, .15, corners=False)
finish([lower, upper], "D")

bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "cabs.glb"))

# pictures: each cockpit on the hull
with bpy.data.libraries.load(os.path.join(HERE, "hull.blend")) as (src, dst):
    dst.objects = [n for n in src.objects if n == "Hull"]
for o in dst.objects:
    bpy.context.collection.objects.link(o)
out = sys.argv[sys.argv.index("--") + 1]
sc = bpy.context.scene
sc.render.engine = "BLENDER_WORKBENCH"
sh = sc.display.shading
sh.light, sh.color_type, sh.show_cavity, sh.show_object_outline, sh.cavity_type = "STUDIO", "MATERIAL", True, True, "BOTH"
sc.view_settings.view_transform = "Standard"
sc.render.resolution_x, sc.render.resolution_y = 800, 450
sc.world = bpy.data.worlds.new("w"); sc.world.color = (.12, .13, .16); sh.background_type = "WORLD"
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = "ORTHO"
for name, d, size in (("angle", (-1, 1, .85), 36), ("top", (0, 0, 1), 36), ("side", (-1, 0, 0), 36), ("front", (0, 1, 0), 20)):
    d = Vector(d).normalized()
    cam.location = d * 90 + Vector((0, 1, 1))
    cam.rotation_euler = (0, 0, -math.pi / 2) if name == "top" else d.to_track_quat("Z", "Y").to_euler()
    cam.data.ortho_scale = size
    for role in "ABCD":
        for o in sc.objects:
            if o.name.startswith("Cab_"):
                o.hide_render = o.name != f"Cab_{role}"
        sc.render.filepath = os.path.join(out, f"cab{role}_{name}.png")
        bpy.ops.render.render(write_still=True)
print("DONE")

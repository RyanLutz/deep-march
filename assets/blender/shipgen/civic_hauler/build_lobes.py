"""Civic hauler side lobes, one part per role: A bulk cargo, B mining, C armed convoy, D passenger.
Modelled in ship coordinates on the right side (+X) and mirrored. Every shape is traced from the top and side views of the design sheet. Run after build_hull.py:
    Blender -b --python build_lobes.py -- <picture folder>
"""
import math, os, sys
import bpy, bmesh
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from plotkit import materials, loft, recess, mats, paint, groove

SEAT = Vector((84 / 20.2 - .3, (430 - 547) / 20.2, (1030 - 1014) / 20.2))   # the hull's side mount, right side
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
materials()


X0 = SEAT.x                          # inner face of every lobe
PX = 37.5                            # design sheet enlarged 5x: pixels per metre


def Y(x):                            # sheet x (top or side view) to ship Y
    return 17.33 - (x - 20) / PX


def W(y):                            # top view y to half width; centre line at 615
    return (615 - y) / PX


def Z(y):                            # side view y to height
    return 4.85 - (y - 1345) / PX


def quad(bm, pts, mat=4):
    f = bm.faces.new([bm.verts.new(p) for p in pts])
    f.material_index = mat
    f.normal_update()
    return f


def box(bm, x0, x1, y0, y1, z0, z1, mat=4):
    v = [Vector((x, y, z)) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]
    for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
        quad(bm, [v[i] for i in f], mat)


def ring(yi, yo, outer, lo, hi, c=.8, x0=X0):
    """8 points, chamfered outer side. yi / yo: ship Y of the inner and outer edge (a swept face)."""
    k = lambda x: yi + (yo - yi) * (x - x0) / (outer - x0)
    pts = ((x0, hi), (outer - c * 1.6, hi), (outer - c * .5, hi - c * .5), (outer, hi - c * 1.3),
           (outer, lo + c * 1.3), (outer - c * .5, lo + c * .5), (outer - c * 1.6, lo), (x0, lo))
    return [Vector((x, k(x), z)) for x, z in pts]


def body(stations, **kw):
    """stations: (yi, yo, outer, lo, hi), front to back."""
    bm, sides, (f, b) = loft([ring(*s, **kw) for s in stations])
    return bm, sides, f, b


def nozzle(x, z, r, y0=Y(1185), y1=Y(1300)):
    """Fat nozzle, all secondary, with a lit throat."""
    def disc(y, k):
        return [Vector((x + r * k * math.cos(a), y, z + r * k * math.sin(a))) for a in (math.pi / 12 + i * math.pi / 6 for i in range(12))]
    bm, sides, (_, back) = loft([disc(y0, 1.0), disc(y1, .93)])
    for f in bm.faces:
        f.material_index = 4
    new = recess(bm, [back], r * .16, (0, .9, 0), mat=4)
    for f in new:
        f.normal_update()
        if f.normal.y < -.9:
            f.material_index = 3
    return bm


def dome(x, y, z, r):
    """Ore tank top with a secondary ring around its base."""
    def disc(h, k):
        return [Vector((x + r * k * math.cos(a), y + r * k * math.sin(a), z + h)) for a in (math.pi / 8 + i * math.pi / 4 for i in range(8))]
    bm, seg, _ = loft([disc(0, 1.14), disc(.4, 1.14), disc(.4, .94), disc(1.1, .76), disc(1.5, .42)])
    for f in bm.faces:
        f.material_index = 0
    for f in seg[0] + seg[1]:
        f.material_index = 4
    return bm


def finish(pieces, role, mount=None):
    """Join the bmeshes into Lobe_<role>_r, add the mirrored left part and the mount empties."""
    verts, faces, mi = [], [], []
    for bm in pieces:
        bm.verts.index_update()
        base = len(verts)
        verts += [v.co.copy() for v in bm.verts]
        for f in bm.faces:
            faces.append([base + v.index for v in f.verts]); mi.append(f.material_index)
        bm.free()
    for side, sx in (("r", 1), ("l", -1)):
        me = bpy.data.meshes.new(f"Lobe_{role}_{side}")
        me.from_pydata([(v.x * sx, v.y, v.z) for v in verts], [], [f if sx > 0 else f[::-1] for f in faces])
        for m in mats:
            me.materials.append(m)
        me.polygons.foreach_set("material_index", mi)
        ob = bpy.data.objects.new(me.name, me); bpy.context.collection.objects.link(ob)
        marks = [(f"Mount_side_{side}__{role}_{side}", SEAT)]
        if mount:
            marks.append((f"HardpointEmpty_side_{side}_OMF120__{role}_{side}", Vector(mount)))
        for name, at in marks:
            e = bpy.data.objects.new(name, None); bpy.context.collection.objects.link(e)
            e.parent = ob; e.location = (at.x * sx, at.y, at.z)


# A: bulk cargo. A deep box, swept grille intake, a cargo door on the top and on the side.
hw, lo, hi = W(197), -4.0, 2.8
bm, sides, front, _ = body([(Y(480), Y(580), hw - .5, lo + .5, hi - .3), (Y(600), Y(600), hw, lo, hi),
                        (Y(1080), Y(1080), hw, lo, hi), (Y(1180), Y(1180), hw - 1.4, lo + .7, hi - .5)])
front.material_index = 4                                           # the port surround
recess(bm, [front], .45, (0, -1.0, 0), mat=1)
for i in range(1, 8):                                              # louvres
    x = X0 + .45 + i * (hw - .5 - X0 - .9) / 8
    yf = Y(480) + (Y(580) - Y(480)) * (x - X0) / (hw - .5 - X0) - .65
    box(bm, x - .14, x + .14, yf - .3, yf, lo + 1.1, hi - .9)
groove(bm, [sides[1][0]], .8)                                      # cargo doors: top and side
groove(bm, [sides[1][3]], .55)
finish([bm, nozzle(W(340), -.1, 2.15)], "A")

# B: mining. A low box, a swept scoop with a dark lip, three tank domes, two side hatches.
hw, lo, hi = W(200), -4.0, 1.6
bm, sides, front, _ = body([(Y(440), Y(545), hw - .6, lo + .9, hi - .1), (Y(530), Y(610), hw, lo + .2, hi),
                            (Y(1110), Y(1110), hw, lo, hi), (Y(1190), Y(1190), hw - 1.5, lo + .7, hi - .4)])
for f in sides[0]:                                                 # the dark scoop lip
    f.material_index = 4
front.material_index = 4
recess(bm, [front], .5, (0, -1.4, 0), mat=1)
groove(bm, [sides[1][3]], .45)                                     # side hatch
finish([bm, nozzle(W(343), -.6, 2.15)] + [dome(W(325), Y(x), hi - .05, 2.0) for x in (690, 853, 1020)], "B")


# C: armed convoy. A gun pod with a dark square face, and a swept wing through it.
def wing(pts, t):
    """A planform (x, y) loop extruded from +t/2 to -t/2; the tip is thinner."""
    thick = lambda x: t * (1.0 - .75 * max(0.0, (x - 9.0) / (W(45) - 9.0)))
    top = [Vector((x, y, thick(x) / 2 + .1)) for x, y in pts]
    bot = [Vector((v.x, v.y, -thick(v.x) / 2 + .1)) for v in top]
    bm = bmesh.new()
    a, b = [bm.verts.new(v) for v in top], [bm.verts.new(v) for v in bot]
    bm.faces.new(a)
    bm.faces.new(b[::-1])
    for i in range(len(pts)):
        j = (i + 1) % len(pts)
        bm.faces.new((a[j], a[i], b[i], b[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm, top


hw, lo, hi = 8.9, -3.6, 2.2
pod, psides, front, _ = body([(Y(640), Y(640), hw - .5, -1.6, 1.5), (Y(730), Y(730), hw, lo + .6, hi),
                         (Y(1050), Y(1050), hw, lo, hi), (Y(1190), Y(1190), hw - .2, -2.6, 2.0)])
front.material_index = 4
recess(pod, [front], .55, (0, -.9, 0), mat=4)
blade, top = wing([(X0, Y(655)), (8.4, Y(755)), (W(45), Y(950)), (W(45), Y(1095)), (W(285), Y(1030)),
                   (X0, Y(1060))], 1.5)
blade.faces.ensure_lookup_table()
groove(blade, [blade.faces[0]], .8)                                # wing seam
groove(pod, [psides[1][0]], .6)
# the swept hood above the gun face: the wing's leading edge runs out of the hull here
hood, _ = wing([(X0, Y(520)), (hw - 1.2, Y(700)), (hw - 1.2, Y(760)), (X0, Y(760))], .5)
bmesh.ops.translate(hood, verts=hood.verts, vec=(0, 0, 1.55))
finish([pod, blade, hood, nozzle(W(343), -.2, 2.1)], "C", mount=(W(343), Y(640) - .9, -.05))

# D: passenger. A slim pod that curves out from the nose, with one long window band.
lo, hi = -2.7, 2.3
ST = [(430, 4.4, -1.0, .9), (520, 5.0, -1.6, 1.3), (620, 6.3, -2.2, 1.8), (720, 8.2, -2.6, 2.15),
      (800, 8.9, lo, hi), (880, 9.15, lo, hi), (1150, 9.15, -2.5, hi), (1215, 8.7, -1.8, 1.9)]
bm, sides, _, _ = body([(Y(x), Y(x), o, a, b) for x, o, a, b in ST], c=.55)
# the band: on the outer side, from the second station to the end of the windows
band = [(Y(x), o) for x, o, a, b in ST[1:7]]
for (ya, oa), (yb, ob) in zip(band, band[1:]):
    za0, za1 = (-.3, .6) if oa < 6 else (-.55, .95)
    zb0, zb1 = (-.3, .6) if ob < 6 else (-.55, .95)
    n = Vector((ya - yb, ob - oa, 0)).normalized()                # outward in the plan
    a0, a1 = Vector((oa, ya, za0)) + n * .04, Vector((oa, ya, za1)) + n * .04
    b0, b1 = Vector((ob, yb, zb0)) + n * .04, Vector((ob, yb, zb1)) + n * .04
    steps = max(1, round((ya - yb) / 1.5))
    for k in range(steps):                                        # windows with hull between them
        t, u = k / steps, (k + .86) / steps
        quad(bm, [a0.lerp(b0, t), a0.lerp(b0, u), a1.lerp(b1, u), a1.lerp(b1, t)], 2)
groove(bm, [sides[4][0], sides[5][0]], .6)
finish([bm, nozzle(W(360), -.1, 1.8, Y(1210), Y(1300))], "D")

bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "lobes.glb"))

# pictures: each pair on the hull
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
sc.render.resolution_x, sc.render.resolution_y = 800, 600
sc.world = bpy.data.worlds.new("w"); sc.world.color = (.12, .13, .16); sh.background_type = "WORLD"
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = "ORTHO"
for name, d, size in (("angle", (-1, 1, .85), 46), ("top", (0, 0, 1), 46), ("rear", (-.8, -1, .6), 42)):
    d = Vector(d).normalized()
    cam.location = d * 90
    cam.rotation_euler = (0, 0, -math.pi / 2) if name == "top" else d.to_track_quat("Z", "Y").to_euler()
    cam.data.ortho_scale = size
    for role in "ABCD":
        for o in sc.objects:
            if o.name.startswith("Lobe_"):
                o.hide_render = o.name.split("_")[1] != role
        sc.render.filepath = os.path.join(out, f"{role}_{name}.png")
        bpy.ops.render.render(write_still=True)
print("DONE")

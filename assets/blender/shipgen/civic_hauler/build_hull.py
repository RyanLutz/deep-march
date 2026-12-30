"""Civic hauler hull (hull with plots), traced on the user's drawing (side and top views), 35 m long.
Plots: cab (shallow seat), top (shallow deck seat), skirt (stern engines), side_l / side_r (seat for a whole side lobe).
Run: Blender -b --python build_hull.py -- <picture folder>
ponytail: helpers copied from hulltest/build_hull.py; move both to one module when a third hull needs them.
"""
import math, os, sys
import bpy, bmesh
from mathutils import Matrix, Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from plotkit import materials, loft, recess, emit, paint, groove

HERE = os.path.dirname(os.path.abspath(__file__))
PX = 20.2                                   # pixels per metre (length 35 m, chosen)
def Y(x): return (430 - x) / PX             # drawing x (nose left) to +Y forward
def Z(y): return (1030 - y) / PX
def W(p): return p / PX

bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
materials()


def ring(x, w, top, bot, f=.6):
    w, t, b = W(w), Z(top), Z(bot)
    h = t - b
    return [Vector((px, Y(x), pz)) for px, pz in (
        (-w * f, t), (w * f, t), (w, t - h * .28), (w, b + h * .28),
        (w * .6, b), (-w * .6, b), (-w, b + h * .28), (-w, t - h * .28))]


# ---- body: (x, half width, top y, bottom y, top flat share)
bm, sides, (nose, stern) = loft([ring(*s) for s in (
    (80, 24, 1002, 1028), (100, 46, 993, 1040), (200, 82, 966, 1048, .62), (275, 96, 950, 1050, .62),
    (345, 76, 946, 1060), (420, 76, 946, 1078), (455, 84, 932, 1096, .66), (640, 84, 932, 1096, .66),
    (680, 80, 942, 1092), (728, 66, 960, 1080))])
groove(bm, [sides[i][0] for i in (3, 4, 5)])                              # neck deck seam
groove(bm, [sides[i][0] for i in (7, 8)])                                 # stern deck seam
recess(bm, [sides[i][0] for i in (1, 2)], W(9), (0, 0, -.3))              # cab plot: x 100..275
recess(bm, [sides[6][0]], W(7), (0, 0, -.3))                              # top plot: x 455..640
for edge, sx in ((2, 1), (6, -1)):
    recess(bm, [sides[6][edge]], W(7), (-sx * .3, 0, 0))                  # side plots: a lobe plugs in
recess(bm, [stern], W(8), (0, W(34), 0))                                   # engine plot: stern recess
emit(bm, "Hull")


# ---- cargo sponsons with the front intake: (x, outer half width, top y, bottom y)
def sponson(x, o, top, bot):
    t, b = Z(top), Z(bot)
    c = (t - b) * .22
    return [Vector((px, Y(x), pz)) for px, pz in (
        (W(55), t), (W(o) - W(14), t), (W(o), t - c * .6), (W(o), t - c),
        (W(o), b + c), (W(o), b + c * .6), (W(o) - W(14), b), (W(55), b))]


bm, sides, (front, back) = loft([sponson(*s) for s in (
    (362, 122, 972, 1064), (385, 138, 966, 1074), (475, 168, 954, 1096), (598, 168, 954, 1096),
    (640, 120, 960, 1090), (700, 104, 970, 1080))])
recess(bm, [front], W(9), (0, -W(30), 0))                                  # intake mouth
emit(bm, "Lobe", mirror=True)    # not the hull: a side part, here the drawn shape


def plot(name, loc, out):
    e = bpy.data.objects.new(name, None)
    e.location = loc
    e.rotation_euler = Vector(out).to_track_quat("Y", "Z").to_euler()
    e.empty_display_type, e.empty_display_size = "ARROWS", 1.2
    bpy.context.collection.objects.link(e)
    e.parent = bpy.data.objects["Hull"]


plot("Mount_cab__hull", (0, Y(190), Z(975)), (0, 0, 1))
plot("Mount_top__hull", (0, Y(547), Z(958)), (0, 0, 1))
plot("Mount_skirt__hull", (0, Y(728) + W(34), Z(1020)), (0, -1, 0))
for side, sx in (("l", -1), ("r", 1)):
    plot(f"Mount_side_{side}__hull", (sx * (W(84) - .3), Y(547), Z(1014)), (sx, 0, 0))

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "hull.blend"), compress=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "hull.glb"))

out = sys.argv[sys.argv.index("--") + 1]
sc = bpy.context.scene
sc.render.engine = "BLENDER_WORKBENCH"
sh = sc.display.shading
sh.light, sh.color_type, sh.show_cavity, sh.show_object_outline, sh.cavity_type = "STUDIO", "MATERIAL", True, True, "BOTH"
sc.view_settings.view_transform = "Standard"
sc.render.resolution_x, sc.render.resolution_y = 1600, 900
sc.world = bpy.data.worlds.new("w"); sc.world.color = (.12, .13, .16); sh.background_type = "WORLD"
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = "ORTHO"
lobes = [o for o in sc.objects if o.name.startswith("Lobe")]
for name, d, size, lobe in (("angle", (-1, 1, .85), 36, False), ("top", (0, 0, 1), 38, False), ("lobes", (-1, 1, .85), 36, True),
                           ("rear", (-.8, -1, .6), 30, False)):
    for o in lobes:
        o.hide_render = not lobe
    d = Vector(d).normalized()
    cam.location = d * 90
    cam.rotation_euler = (0, 0, -math.pi / 2) if name == "top" else d.to_track_quat("Z", "Y").to_euler()
    cam.data.ortho_scale = size
    sc.render.filepath = os.path.join(out, name + ".png")
    bpy.ops.render.render(write_still=True)
print("TRIS", sum(len(p.vertices) - 2 for o in sc.objects if o.type == "MESH" for p in o.data.polygons))

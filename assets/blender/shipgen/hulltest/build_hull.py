"""Test hull for the plot method: one hand-traced hull with 4 empty plots (cab, skirt, two sides).
Coordinates are pixels traced on the user's four-view drawing (side and top views at 2.5x).
ponytail: one-off test script; move the shared pieces into partkit.py when the method is approved.
Run: Blender -b --python build_hull.py -- <picture folder>
"""
import math, os, sys
import bpy, bmesh
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
PX = 75.25                      # pixels per metre (assumed hull length: 20 m)
def Y(x): return (800 - x) / PX          # drawing x (nose left) to +Y forward
def Z(y): return (250 - y) / PX
def W(p): return p / PX

GREY, DARK = (0.62, 0.64, 0.66, 1), (0.08, 0.09, 0.11, 1)
bpy.ops.wm.read_factory_settings(use_empty=True)
mats = []
for name, col in (("hull", GREY), ("dark", DARK)):
    m = bpy.data.materials.new(name); m.diffuse_color = col; mats.append(m)


def loft(rings):
    """Closed loft of 8-point rings. Returns the bmesh, the side faces [segment][edge] and both caps."""
    bm = bmesh.new()
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    n = len(rings[0])
    sides = [[bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i])) for i in range(n)]
             for a, b in zip(vs, vs[1:])]
    caps = bm.faces.new(vs[0]), bm.faces.new(list(reversed(vs[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm, sides, caps


def recess(bm, faces, rim, move, dark=True, floor_z=None):
    """Inset a face region by `rim` and push it in by `move`. floor_z makes a flat floor."""
    bm.normal_update()
    bmesh.ops.inset_region(bm, faces=faces, thickness=rim, use_even_offset=True)
    bm.normal_update()
    ext = bmesh.ops.extrude_face_region(bm, geom=faces)
    new = [g for g in ext["geom"] if isinstance(g, bmesh.types.BMFace)]
    verts = [g for g in ext["geom"] if isinstance(g, bmesh.types.BMVert)]
    bmesh.ops.delete(bm, geom=[f for f in faces if f.is_valid], context="FACES")
    if floor_z is None:
        bmesh.ops.translate(bm, verts=verts, vec=Vector(move))
    else:
        for v in verts:
            v.co.z = floor_z
    if dark:
        for f in new:
            f.material_index = 1
    return new


def emit(bm, name, mirror=False):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    for m in mats:
        me.materials.append(m)
    out = []
    for suffix, sx in (("", 1), ("_r", -1)) if mirror else (("", 1),):
        data = me if sx == 1 else me.copy()
        if sx == -1:
            data.transform(__import__("mathutils").Matrix.Scale(-1, 4, (1, 0, 0))); data.flip_normals()
        ob = bpy.data.objects.new(name + suffix, data); bpy.context.collection.objects.link(ob); out.append(ob)
    return out


# ---- main hull: (x, half width, top y, bottom y, top flat fraction)
ST = [(62, 80, 240, 362, .62), (75, 90, 236, 368, .70), (230, 142, 185, 385, .72), (350, 165, 143, 397, .70),
      (400, 170, 93, 400, .60), (575, 170, 75, 440, .58), (720, 170, 58, 447, .58), (1080, 170, 58, 447, .58),
      (1280, 170, 82, 395, .60), (1545, 148, 98, 325, .62)]
rings = []
for x, w, yt, yb, f in ST:
    w, t, b = W(w), Z(yt), Z(yb)
    h = t - b
    rings.append([Vector(p) for p in (
        (-w * f, Y(x), t), (w * f, Y(x), t), (w, Y(x), t - h * .26), (w, Y(x), b + h * .26),
        (w * .6, Y(x), b), (-w * .6, Y(x), b), (-w, Y(x), b + h * .26), (-w, Y(x), t - h * .26))])
# the stern face leans like the drawing
for p in rings[-1]:
    p.y = Y(1520 + 30 * (p.z - Z(325)) / (Z(98) - Z(325)))
bm, sides, (nose, stern) = loft(rings)
# cab plot: open cockpit in the top deck, from the nose to the cab roof step
recess(bm, [sides[i][0] for i in range(0, 3)], W(16), (0, 0, 0), floor_z=Z(300))
# skirt plot: deep stern recess for a nozzle set
recess(bm, [stern], W(20), (0, W(75), 0))
# fixed nose window
recess(bm, [nose], W(16), (0, -W(14), 0))
emit(bm, "Hull")

# ---- side pods: (x, outer half width, top y, bottom y)
INNER = 150
POD = [(605, 175, 128, 370), (690, 250, 128, 370), (805, 250, 128, 370), (968, 250, 128, 370),
       (1085, 250, 128, 370), (1295, 185, 175, 305)]
rings = []
for x, o, yt, yb in POD:
    t, b = Z(yt), Z(yb)
    c = (t - b) * .2
    rings.append([Vector(p) for p in (
        (W(INNER), Y(x), t), (W(o) - W(22), Y(x), t), (W(o), Y(x), t - c * .6), (W(o), Y(x), t - c),
        (W(o), Y(x), b + c), (W(o), Y(x), b + c * .6), (W(o) - W(22), Y(x), b), (W(INNER), Y(x), b))])
bm, sides, _ = loft(rings)
socket = [sides[2][i] for i in (1, 2, 3, 4, 5)]          # outer face and both chamfers
recess(bm, socket, W(12), (-W(34), 0, 0))                # side plot: wing or pod socket
recess(bm, [sides[0][i] for i in (1, 2, 3, 4, 5)], W(12), (-W(22), -W(18), 0))   # intake
recess(bm, [sides[4][3]], W(18), (-W(22), 0, 0))         # rear slot
emit(bm, "Pod", mirror=True)


# ---- dorsal ridges and belly plates: (x, half width, z low, z high)
def box8(st, name, slot=False):
    rings = []
    for x, w, lo, hi in st:
        w, c = W(w), min(W(14), (hi - lo) * .4)
        rings.append([Vector(p) for p in (
            (-w + c, Y(x), hi), (w - c, Y(x), hi), (w, Y(x), hi - c), (w, Y(x), lo + c),
            (w - c, Y(x), lo), (-w + c, Y(x), lo), (-w, Y(x), lo + c), (-w, Y(x), hi - c))])
    bm, sides, caps = loft(rings)
    if slot:
        recess(bm, [sides[2][0]], W(10), (0, 0, -W(30)))
    elif name == "Ridge_front":
        recess(bm, [caps[0]], W(9), (0, -W(30), 0))
    emit(bm, name)


box8([(432, 55, Z(120), Z(66)), (465, 55, Z(115), Z(60)), (600, 42, Z(100), Z(60)), (660, 40, Z(95), Z(66))], "Ridge_front")
box8([(995, 55, Z(90), Z(50)), (1085, 62, Z(90), Z(42)), (1240, 80, Z(105), Z(42)), (1455, 48, Z(112), Z(84)),
      (1485, 45, Z(112), Z(97))], "Ridge_rear", slot=True)
box8([(195, 70, Z(395), Z(375)), (225, 90, Z(408), Z(370)), (340, 95, Z(418), Z(380)), (370, 80, Z(405), Z(385))], "Belly_front")
box8([(1185, 80, Z(402), Z(380)), (1215, 95, Z(405), Z(375)), (1310, 80, Z(362), Z(330))], "Belly_rear")

# ---- plot empties: +Y of the empty is the outward direction of the part
def plot(name, loc, out):
    e = bpy.data.objects.new(name, None)
    e.location = loc
    e.rotation_euler = Vector(out).to_track_quat("Y", "Z").to_euler()
    e.empty_display_type, e.empty_display_size = "ARROWS", 0.8
    bpy.context.collection.objects.link(e)
    e.parent = bpy.data.objects["Hull"]      # ShipFactory finds a part's mounts among its children


plot("Mount_cab__hull", (0, Y(225), Z(185)), (0, .34, .94))
plot("Mount_nose__hull", (0, Y(62), Z((236 + 368) / 2)), (0, 1, 0))
plot("Mount_skirt__hull", (0, Y(1540 - 30), Z(211)), (0, -1, 0))
for side, sx in (("l", -1), ("r", 1)):
    plot("Mount_side_" + side + "__hull", (sx * W(216), Y(886), Z(249)), (sx, 0, 0))

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "hull_test.blend"), compress=True)

bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "hull_test.glb"))

# ---- pictures
out = sys.argv[sys.argv.index("--") + 1]
sc = bpy.context.scene
sc.render.engine = "BLENDER_WORKBENCH"
sh = sc.display.shading
sh.light, sh.color_type, sh.show_cavity, sh.show_object_outline = "STUDIO", "MATERIAL", True, True
sh.cavity_type = "BOTH"
sc.view_settings.view_transform = "Standard"
sc.render.resolution_x, sc.render.resolution_y = 1600, 900
sc.world = bpy.data.worlds.new("w"); sc.world.color = (0.12, 0.13, 0.16); sh.background_type = "WORLD"
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = "ORTHO"
for name, d, up, size in (("angle", (-1, 1, .85), "Z", 21), ("top", (0, 0, 1), "X", 22), ("side", (-1, 0, 0), "Z", 22),
                          ("nose", (0, 1, 0), "Z", 16), ("stern", (0, -1, 0), "Z", 16), ("rear", (-.8, -1, .5), "Z", 17)):
    d = Vector(d).normalized()
    cam.location = d * 60
    if name == "top":
        cam.rotation_euler = (0, 0, -math.pi / 2)        # nose left, like the drawing
    else:
        cam.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    cam.data.ortho_scale = size
    sc.render.filepath = os.path.join(out, name + ".png")
    bpy.ops.render.render(write_still=True)
print("TRIS", sum(len(p.vertices) - 2 for o in sc.objects if o.type == "MESH" for p in o.data.polygons))

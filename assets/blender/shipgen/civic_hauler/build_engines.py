"""Four stern engine sets for the hauler, as the user described them (no sheet):
A (thrust) one wide-mouth bell, B (power) a ring nozzle with a centre nozzle that reaches further aft,
C (side and reverse) four square nozzles near the corners, D (top speed) one bell that tapers down."""
import bpy, bmesh, math, os, sys
from mathutils import Vector
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from plotkit import materials, mats, loft

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
materials()
HULL, ENGINE, SECONDARY = 0, 3, 4
CZ = .495                                    # socket centre height (Mount_skirt__hull)
SEAT = Vector((0, -13.05, CZ))               # floor of the 1.7 m socket; the hull ends at Y -14.75


def octagon(y, w, h):
    """The socket outline: half width w, half height h."""
    return [Vector((x, y, CZ + z)) for x, z in (
        (-w * .6, h), (w * .6, h), (w, h * .44), (w, -h * .44),
        (w * .6, -h), (-w * .6, -h), (-w, -h * .44), (-w, h * .44))]


def plug(end, w, h):
    """Fills the socket and forms out to a face at Y `end`."""
    bm, _, _ = loft([octagon(SEAT.y, 2.87, 2.57), octagon(-14.75, 2.87, 2.57), octagon(end, w, h)])
    return bm


def circle(y, r, x=0, z=CZ, n=16, turn=0.0):
    return [Vector((x + r * math.cos(turn + i * math.tau / n), y, z + r * math.sin(turn + i * math.tau / n))) for i in range(n)]


def nozzle(profile, x=0, z=CZ, n=16, turn=0.0):
    """profile: (y, radius) from the front, out along the outer wall, over the lip, in to the throat."""
    bm, _, (_, throat) = loft([circle(y, r, x, z, n, turn) for y, r in profile])
    for f in bm.faces:
        f.material_index = SECONDARY
    throat.material_index = ENGINE
    return bm


def ring_nozzle(profile, n=24):
    """A closed (y, radius) profile swept round the axis; the segment marked True is the lit throat."""
    bm = bmesh.new()
    rings = [[bm.verts.new(p) for p in circle(y, r, n=n)] for y, r, _ in profile]
    for k, (a, b) in enumerate(zip(rings, rings[1:] + rings[:1])):
        for i in range(n):
            f = bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
            f.material_index = ENGINE if profile[k][2] else SECONDARY
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def finish(pieces, role):
    verts, faces, mi = [], [], []
    for bm in pieces:
        bm.verts.index_update()
        base = len(verts)
        verts += [v.co.copy() for v in bm.verts]
        for f in bm.faces:
            faces.append([base + v.index for v in f.verts]); mi.append(f.material_index)
        bm.free()
    me = bpy.data.meshes.new(f"Skirt_{role}")
    me.from_pydata(verts, [], faces)
    for m in mats:
        me.materials.append(m)
    me.polygons.foreach_set("material_index", mi)
    ob = bpy.data.objects.new(me.name, me); bpy.context.collection.objects.link(ob)
    e = bpy.data.objects.new(f"Mount_skirt__{role}", None); bpy.context.collection.objects.link(e)
    e.parent, e.location = ob, SEAT


# A: one wide-mouth bell
finish([plug(-15.3, 2.2, 2.0),
        nozzle([(-15.2, 1.35), (-15.9, 1.5), (-17.0, 2.25), (-18.4, 3.0), (-18.4, 2.75), (-17.0, 1.9), (-16.0, 1.1)])], "A")
# D: one nozzle that tapers down
finish([plug(-15.2, 2.55, 2.3),
        nozzle([(-15.1, 2.4), (-15.9, 2.35), (-18.2, 1.45), (-18.2, 1.2), (-16.6, 1.0)])], "D")
# C: four square nozzles near the corners
quad = [nozzle([(-15.5, .95 * 1.414), (-16.4, 1.02 * 1.414), (-16.4, .82 * 1.414), (-15.75, .62 * 1.414)],
               x, CZ + z, n=4, turn=math.pi / 4) for x in (-1.45, 1.45) for z in (-1.25, 1.25)]
finish([plug(-15.6, 2.75, 2.5)] + quad, "C")
# B: ring nozzle, and a centre nozzle that reaches further aft
finish([plug(-15.1, 2.6, 2.35),
        ring_nozzle([(-15.0, 1.6, False), (-15.0, 2.65, False), (-16.5, 2.65, False), (-16.5, 2.4, False),
                     (-15.6, 2.3, True), (-15.6, 1.85, False), (-16.5, 1.75, False), (-16.5, 1.6, False)]),
        nozzle([(-15.0, 1.0), (-16.6, 1.05), (-17.8, 1.3), (-17.8, 1.12), (-16.8, .75)])], "B")

bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "engines.glb"))

# pictures: each engine set on the hull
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
sc.render.resolution_x, sc.render.resolution_y = 600, 450
sc.world = bpy.data.worlds.new("w"); sc.world.color = (.12, .13, .16); sh.background_type = "WORLD"
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type, cam.data.ortho_scale = "ORTHO", 12
for name, d in (("angle", (-1, -1, .75)), ("rear", (0, -1, 0)), ("side", (-1, 0, 0))):
    d = Vector(d).normalized()
    cam.location = d * 90 + Vector((0, -14.8, CZ))
    cam.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    for role in "ABCD":
        for o in sc.objects:
            if o.name.startswith("Skirt_"):
                o.hide_render = o.name != f"Skirt_{role}"
        sc.render.filepath = os.path.join(out, f"skirt{role}_{name}.png")
        bpy.ops.render.render(write_still=True)
print("DONE")

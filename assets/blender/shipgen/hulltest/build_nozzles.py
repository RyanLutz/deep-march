"""Nozzle sets A-D for the test hull's stern skirt (no backplate). +Y forward, +Z up, metres.
A part's origin is its Mount_skirt empty, 0.6 m aft of the recess floor. Nozzles point to -Y; the foot goes +Y into the hull.
Run: Blender -b --python build_nozzles.py -- <picture folder>
"""
import math, os, sys
# Roles (approved 2026-12-29): A exploration (top speed), B transport (power recharge),
# C trade and hauling (thrust), D combat (side and reverse thrust).
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
FOOT = 1.0      # depth behind the origin: 0.6 m back to the recess floor, then hidden in the hull
# id: name, [(x, z, radius, length)]
SETS = {
    "A": ("single", [(0, 0, 1.19, 1.0)]),
    "B": ("twin", [(-.81, 0, .74, .85), (.81, 0, .74, .85)]),
    "C": ("quad", [(x, z, .58, .7) for x in (-.6, .6) for z in (.6, -.6)]),
    "D": ("main and four", [(0, 0, .93, .95)] + [(x, z, .35, .6) for x in (-1.02, 1.02) for z in (.73, -.73)]),
}

bpy.ops.wm.read_factory_settings(use_empty=True)
mats = []
for name, col in (("hull", (.62, .64, .66, 1)), ("dark", (.08, .09, .11, 1)), ("engine", (.1, .45, 1.0, 1))):
    m = bpy.data.materials.new(name); m.diffuse_color = col; mats.append(m)


def nozzle(x, z, r, length, verts, faces, dark):
    # (distance out from the floor, radius factor), from the foot to the throat
    prof = [(-FOOT, .75), (length * .15, .75), (length * .15, .86), (length * .38, 1.0), (length * .62, 1.0),
            (length, .86), (length, .72), (length * .7, .60)]
    base = len(verts)
    for out, f in prof:
        for i in range(8):
            a = i * math.pi / 4
            verts.append((x + r * f * math.cos(a), -out, z + r * f * math.sin(a)))
    for s in range(len(prof) - 1):
        for i in range(8):
            a, b = base + s * 8 + i, base + s * 8 + (i + 1) % 8
            faces.append((a, b, b + 8, a + 8)); dark.append(False)
    faces.append(tuple(base + i for i in range(7, -1, -1))); dark.append(False)                       # foot end
    faces.append(tuple(base + (len(prof) - 1) * 8 + i for i in range(8))); dark.append(True)  # throat


parts = []
for pid, (title, nozzles) in SETS.items():
    verts, faces, dark = [], [], []
    for n in nozzles:
        nozzle(*n, verts, faces, dark)
    me = bpy.data.meshes.new(pid); me.from_pydata(verts, [], faces)
    for m in mats:
        me.materials.append(m)
    for poly, d in zip(me.polygons, dark):
        poly.material_index = 2 if d else 0
    # the game finds engine faces by vertex colour: red is hull, blue is engine (zenith.py codes)
    col = me.color_attributes.new("Attribute", "FLOAT_COLOR", "CORNER")
    for poly in me.polygons:
        for i in poly.loop_indices:
            col.data[i].color = (0, 0, 1, 1) if poly.material_index == 2 else (1, 0, 0, 1)
    me.color_attributes.render_color_index = me.color_attributes.active_color_index = 0
    me.validate(); me.update()
    ob = bpy.data.objects.new(f"Nozzle_{pid}", me); bpy.context.collection.objects.link(ob)
    e = bpy.data.objects.new(f"Mount_skirt__{pid}", None); bpy.context.collection.objects.link(e); e.parent = ob
    parts.append((ob, pid, title, nozzles))
    # the stern opening is about 3.4 x 2.5 m
    assert all(abs(x) + r <= 1.7 and abs(z) + r <= 1.25 for x, z, r, _ in nozzles), pid
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "nozzles.blend"), compress=True)

bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "nozzles.glb"), export_vertex_color="ACTIVE")

# ---- sheet: grey with wire edges. Top row angled, bottom row from behind.
out = sys.argv[sys.argv.index("--") + 1]
black = bpy.data.materials.new("wire"); black.diffuse_color = (.03, .03, .03, 1)
sc = bpy.context.scene
sc.render.engine = "BLENDER_WORKBENCH"
sh = sc.display.shading
sh.light, sh.color_type, sh.background_type = "STUDIO", "MATERIAL", "WORLD"
sc.view_settings.view_transform = "Standard"
sc.world = bpy.data.worlds.new("w"); sc.world.color = (0.12, 0.13, 0.16)
sc.render.resolution_x, sc.render.resolution_y = 600, 500
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type, cam.data.ortho_scale = "ORTHO", 4.4
for ob, pid, *_ in parts:
    w = ob.copy(); w.data = ob.data.copy(); sc.collection.objects.link(w)
    w.data.materials.clear(); w.data.materials.append(black)
    mod = w.modifiers.new("w", "WIREFRAME"); mod.thickness, mod.use_even_offset = .018, False
for ob, pid, *_ in parts:
    for o in sc.objects:
        if o.type == "MESH":
            o.hide_render = o.data.name.split(".")[0] != pid
    for name, d in (("angle", (-.75, -1, .45)), ("rear", (0, -1, 0))):
        d = Vector(d).normalized()
        cam.location = d * 30
        cam.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
        sc.render.filepath = os.path.join(out, f"{pid}_{name}.png")
        bpy.ops.render.render(write_still=True)
print("TRIS", {pid: sum(len(p.vertices) - 2 for p in ob.data.polygons) for ob, pid, *_ in parts})

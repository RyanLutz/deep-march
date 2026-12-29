"""Demo, not a kit: what a whole Accord ship with built-in turrets looks like (turret idea, docs/ideas/turrets.md).
Opens content/ships/accord_frigate/s04/parts.blend, puts a turret on each seat and an autocannon on each turret hardpoint.
Hierarchy: hull part > turret (turns) > HardpointEmpty > weapon. Turrets of one model share one mesh.
Run:  Blender -b --python accord_turret_demo.py   Writes accord_turret_demo.blend and journal/accord_turret_demo_*.png."""
import math, os, sys
import bpy, mathutils
D = os.path.dirname(os.path.abspath(__file__)) + "/"
sys.path.insert(0, D)
from accord_prows import loft
V = mathutils.Vector
ROOT = D + "../../../"
SHIP = ROOT + "content/ships/accord_frigate/s04/parts.blend"
GUN = ROOT + "content/weapons/autocannon-small/autocannon-small.glb"
# turret model per seat size: barrels across, housing half width, base radius
MODELS = {"small": ("S01", (0.0,), 0.62, 0.5), "medium": ("M01", (-0.42, 0.42), 1.05, 0.72)}
BARREL_Z = 0.55                                     # barrel axis above the seat top
SHOW_YAW = {"medium": (0.0, 35.0), "small": (-50.0,)}   # turn some turrets, to show that they turn


def turret_mesh(tid, half, base):
    """Octagon base ring, then a chamfered housing with a sloped front plate. Covers the weapons' back boxes."""
    ring = [(base * math.cos(a), base * math.sin(a)) for a in (math.pi / 8 + i * math.pi / 4 for i in range(8))]
    verts = [(x, y, z) for z in (-0.05, 0.2) for x, y in ring]
    faces = [(i, (i + 1) % 8, (i + 1) % 8 + 8, i + 8) for i in range(8)] + [tuple(range(7, -1, -1)), tuple(range(8, 16))]
    hv, hf = loft([(-1.15, half * 0.85, 0.15, BARREL_Z + 0.35, 0.18), (-0.9, half, 0.15, BARREL_Z + 0.45, 0.22),
                   (0.25, half, 0.15, BARREL_Z + 0.45, 0.22), (0.75, half * 0.8, 0.15, BARREL_Z + 0.15, 0.15)])
    faces += [[i + len(verts) for i in f] for f in hf]
    verts += hv
    me = bpy.data.meshes.new("turret_" + tid)
    me.from_pydata(verts, [], faces)
    return me


def material(name, rgb):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1)
    return m


def main():
    bpy.ops.wm.open_mainfile(filepath=SHIP)
    sc = bpy.context.scene
    hull, tur, gun_mat = material("hull", (0.42, 0.42, 0.44)), material("turret", (0.62, 0.6, 0.55)), material("gun", (0.2, 0.2, 0.22))
    for o in sc.objects:
        if o.type == "MESH" and not o.name.endswith("convcolonly"):
            o.data.materials.append(hull)
        if o.name.endswith("convcolonly"):
            o.hide_set(True)
    before = set(sc.objects)
    bpy.ops.import_scene.gltf(filepath=GUN)
    template = [o for o in sc.objects if o not in before]
    gun_root = next(o for o in template if o.parent is None)
    for o in template:
        if o.type == "MESH":
            o.data.materials.clear()
            o.data.materials.append(gun_mat)
    meshes, count, report = {}, {"small": 0, "medium": 0}, []
    for seat in sorted([o for o in sc.objects if o.name.startswith("HardpointEmpty_accord_hp_")], key=lambda o: o.name):
        size = seat.name.rsplit("_", 1)[1]
        tid, xs, half, base = MODELS[size]
        if tid not in meshes:
            meshes[tid] = turret_mesh(tid, half, base)
            meshes[tid].materials.append(tur)
        part = seat.parent
        yaw = SHOW_YAW[size][count[size] % len(SHOW_YAW[size])]
        count[size] += 1
        t = bpy.data.objects.new(f"turret_{part.name.split('_')[0]}_{tid}_{seat.name.split('_')[3]}", meshes[tid])
        sc.collection.objects.link(t)
        t.parent, t.location, t.rotation_euler = part, seat.location, (0, 0, math.radians(yaw))
        for n, x in enumerate(xs, 1):
            hp = bpy.data.objects.new(f"HardpointEmpty_{t.name}_hp_{n}_OMF120", None)
            sc.collection.objects.link(hp)
            hp.parent, hp.location, hp.empty_display_size = t, (x, 0.0, BARREL_Z), 0.4
            g = gun_root.copy()
            sc.collection.objects.link(g)
            g.parent, g.location, g.rotation_euler = hp, (0, 0, 0), (0, 0, 0)
            for child in gun_root.children:
                c = child.copy()
                sc.collection.objects.link(c)
                c.parent = g
        report.append((t.name, size, len(xs), yaw))
        bpy.data.objects.remove(seat)
    for o in template:
        bpy.data.objects.remove(o)
    print("TURRETS", report)
    bpy.ops.wm.save_as_mainfile(filepath=D + "accord_turret_demo.blend")
    cam = bpy.data.cameras.new("c")
    cam.type, cam.ortho_scale = "ORTHO", 22
    co = bpy.data.objects.new("c", cam)
    sc.collection.objects.link(co)
    sc.camera = co
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light, sh.color_type, sh.show_cavity, sh.show_object_outline = "STUDIO", "MATERIAL", True, True
    sh.background_type, sh.background_color = "VIEWPORT", (0.12, 0.13, 0.16)
    for name, view in (("angle", V((-0.6, -0.45, 0.65))), ("top", V((0, 0, 1)))):
        view = view.normalized()
        x_axis = V((0, 1, 0)).cross(view).normalized() if name == "angle" else V((1, 0, 0))
        rot = mathutils.Matrix((x_axis, view.cross(x_axis), view)).transposed().to_quaternion()
        co.location, co.rotation_euler = view * 60, rot.to_euler()
        sc.render.resolution_x, sc.render.resolution_y = 1600, 1600
        sc.render.filepath = D + f"journal/accord_turret_demo_{name}.png"
        bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(co)
    bpy.ops.wm.save_as_mainfile(filepath=D + "accord_turret_demo.blend")


main()

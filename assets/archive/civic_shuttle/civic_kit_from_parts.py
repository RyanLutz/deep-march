"""Builds content/ships/civic_shuttle/kit.blend from the user's hand-built A01 parts in parts.blend.
Run:  Blender -b --python civic_kit_from_parts.py
parts.blend: nose to -Y, one mesh for both wings and one for both engines. The kit needs +Y forward and _L / _R parts.
The turret is kept from the current kit.blend.
Then run civic_variants.py: this script drops the shape and tier variants."""
import os
import bpy, bmesh
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

DIR = os.path.dirname(os.path.abspath(__file__)) + "/../../../content/ships/civic_shuttle/"
SOURCES = {"hull_A01": "hull_A01", "cab_A01": "nose_A01", "wing_A01": "wing_A01", "nacelle_A01": "engine_A01"}
TURRET = "turret_hull_A01_1"

bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
with bpy.data.libraries.load(DIR + "parts.blend") as (src, dst):
    dst.objects = list(SOURCES.values())
with bpy.data.libraries.load(DIR + "kit.blend") as (src, dst):
    dst.objects = [TURRET, f"HardpointEmpty_{TURRET}_hp_1_small"]
turret, turret_hp = dst.objects
loaded = {name: bpy.data.objects[src_name] for name, src_name in SOURCES.items()}


def link(ob):
    bpy.context.scene.collection.objects.link(ob)
    return ob


def islands(bm):
    seen = set()
    for v in bm.verts:
        if v in seen:
            continue
        seen.add(v)
        todo, island = [v], []
        while todo:
            a = todo.pop()
            island.append(a)
            for e in a.link_edges:
                b = e.other_vert(a)
                if b not in seen:
                    seen.add(b)
                    todo.append(b)
        xs = [a.co.x for a in island]
        yield island, 1 if min(xs) > 0 else -1 if max(xs) < 0 else 0


def part(name, mesh, side=None):
    """New part at the origin. `side` keeps only the loose pieces on +x (1), on -x (-1) or across the middle (0)."""
    me = mesh.copy()
    me.name = name
    if side is not None:
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.delete(bm, geom=[v for island, s in list(islands(bm)) if s != side for v in island], context="VERTS")
        print("PART", name, len(bm.faces))
        bm.to_mesh(me)
        bm.free()
    return link(bpy.data.objects.new(name, me))


parts = {}
for name, ob in loaded.items():
    me = ob.data.copy()
    me.transform(Matrix.Rotation(3.141592653589793, 4, "Z") @ ob.matrix_basis)
    me.color_attributes[0].name = "Color"
    me.color_attributes.active_color_index = 0
    me.color_attributes.render_color_index = 0
    loaded[name] = me
for ob in [o for o in bpy.data.objects if o.name in SOURCES.values()]:
    bpy.data.objects.remove(ob)
parts["hull_A01"] = part("hull_A01", loaded["hull_A01"])
parts["cab_A01"] = part("cab_A01", loaded["cab_A01"])
parts["engine_A01"] = part("engine_A01", loaded["nacelle_A01"], 0)
for kind, mesh in (("wing", "wing_A01"), ("nacelle", "nacelle_A01")):
    for side, s in (("L", -1), ("R", 1)):
        parts[f"{kind}_{side}_A01"] = part(f"{kind}_{side}_A01", loaded[mesh], s)


def empty(name, loc, parent):
    ob = link(bpy.data.objects.new(name, None))
    ob.parent, ob.location = parent, loc
    return ob


# All parts share one frame, so every mount is at the origin.
hull = parts["hull_A01"]
for mark, child in (("fore", "cab_A01"), ("engine", "engine_A01"), ("wing_l", "wing_L_A01"), ("wing_r", "wing_R_A01"),
                    ("nacelle_l", "nacelle_L_A01"), ("nacelle_r", "nacelle_R_A01")):
    empty(f"Mount_{mark}__hull_A01", (0, 0, 0), hull)
    empty(f"Mount_{'aft' if child == 'cab_A01' else 'hull'}__{child}", (0, 0, 0), parts[child])

tree = BVHTree.FromPolygons([v.co for v in hull.data.vertices], [p.vertices for p in hull.data.polygons])
def top(x, y):
    return tree.ray_cast(Vector((x, y, 20)), Vector((0, 0, -1)))[0].z

link(turret)
link(turret_hp)
turret.parent, turret.location = hull, (0, 1.0, top(0, 1.0) - 0.02)
turret_hp.parent = turret
for ob in bpy.data.objects:
    if ob.type == "MESH" and ob.name not in parts and ob != turret:
        bpy.data.objects.remove(ob)
# kit.blend is still loaded as a library (turret), so write beside it and swap.
bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(DIR + "kit_new.blend"))
os.replace(DIR + "kit_new.blend", DIR + "kit.blend")

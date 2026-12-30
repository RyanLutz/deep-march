"""Align each cockpit mesh (hull + cab) to the hauler hull and measure the cab above the hull."""
import bpy, bmesh, math, os
from mathutils import Matrix, Vector
S = os.getcwd()          # run from an empty scratch folder; writes guide_cab.blend there
bpy.ops.wm.read_factory_settings(use_empty=True)
TOP = [(17.33, 1.39), (16.34, 1.83), (11.39, 3.17), (7.67, 3.96), (4.21, 4.16), (.5, 4.16), (-1.24, 4.85)]
def top(y):
    for (ya, za), (yb, zb) in zip(TOP, TOP[1:]):
        if y >= yb: return za + (zb - za) * (ya - y) / (ya - yb)
    return TOP[-1][1]
for r in "ABCD":
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=f"/Users/ryan/image-to-3dlab/output/hauler-cab-{r}__pixal3d/cab.glb")
    new = [o for o in bpy.data.objects if o not in before]
    ob = next(o for o in new if o.type == "MESH")
    me = ob.data; me.transform(ob.matrix_world); ob.parent = None; ob.matrix_world = Matrix()
    for o in new:
        if o is not ob: bpy.data.objects.remove(o)
    me.transform(Matrix.Rotation(math.pi / 2, 4, "Z"))
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.001); bm.to_mesh(me); bm.free()
    m = ob.modifiers.new("d", "DECIMATE"); m.ratio = min(1.0, 60000 / len(me.polygons))
    bpy.context.view_layer.objects.active = ob; bpy.ops.object.modifier_apply(modifier=m.name); me = ob.data
    co = [v.co.copy() for v in me.vertices]
    ys = [v.y for v in co]; ymax, ymin = max(ys), min(ys); s = 32.08 / (ymax - ymin)
    me.transform(Matrix.Translation((0, 17.33 - ymax * s, 0)) @ Matrix.Scale(s, 4))
    # cargo box (y -12..-4) must match the hull: width 8.32, z -3.27..4.85
    cargo = [v.co.copy() for v in me.vertices if -12 < v.co.y < -4]
    x0, x1 = min(v.x for v in cargo), max(v.x for v in cargo); z0, z1 = min(v.z for v in cargo), max(v.z for v in cargo)
    sx, sz = 8.32 / (x1 - x0), 8.12 / (z1 - z0)
    me.transform(Matrix.Translation((0, 0, -3.27 - z0 * sz)) @ Matrix.Diagonal((sx, 1, sz, 1)) @ Matrix.Translation((-(x0 + x1) / 2, 0, 0)))
    ob.name = f"Guide_{r}"
    pts = [v.co for v in me.vertices]
    print("MESH", r, "x/z scale", round(sx / s, 2), round(sz / s, 2))
    for y in (15, 13, 11, 9, 7, 5, 3, 1, -1):
        sl = [p for p in pts if abs(p.y - y) < .4 and p.z > top(y) + .25]
        if sl:
            z = max(p.z for p in sl)
            print(f"  y {y:3}: roof +{z - top(y):.1f}  half {max(abs(p.x) for p in sl):.1f}  roofhalf {max(abs(p.x) for p in sl if p.z > z - .3):.1f}")
        else: print(f"  y {y:3}: -")
bpy.ops.wm.save_as_mainfile(filepath=S + "/guide_cab.blend")

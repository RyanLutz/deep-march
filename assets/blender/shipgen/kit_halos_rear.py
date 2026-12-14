"""Kit of the picked Luminary rear halos: left and right parts with hitboxes. Origin at the core centre.
Run:  Blender -b --python kit_halos_rear.py    Writes kit/<faction>/kit_halos_rear.blend and halo_rear_params.json."""
import json, math, os, sys
import bmesh, bpy
from mathutils.bvhtree import BVHTree

D = os.path.dirname(os.path.abspath(__file__)) + "/"
sys.path.insert(0, D)
import kit_hulls
import halos_melt      # the spikes melted into the arch

FACTION = "sol"
K = D + "kit/" + FACTION + "/"
PICKS = "H02 H04 H05 H07 H08 H12".split()

g = {"__file__": D + "halos_rear.py"}
exec(open(D + "halos_rear.py").read().replace("\nmain()\n", "\n"), g)
g.update(ARC_CUTS=16)

CLEAR = 0.1            # m between a halo and the nearest of the Luminary engines


def engine_surface():
    """All the picked engines as one set of points and one tree."""
    with bpy.data.libraries.load(K + "kit_engines_rear.blend") as (src, dst):
        dst.objects = [n for n in src.objects if n.startswith("engine_") and "hitbox" not in n]
    verts, faces = [], []
    for ob in dst.objects:
        first = len(verts)
        verts += [ob.matrix_basis @ v.co for v in ob.data.vertices]
        faces += [[first + i for i in p.vertices] for p in ob.data.polygons]
    return verts, BVHTree.FromPolygons(verts, faces)


def clearance(p, verts, tree):
    hv, hf, _ = g["halo"](p)
    halo_tree = BVHTree.FromPolygons(hv, hf)
    if tree.overlap(halo_tree):
        return 0.0
    near = min(tree.find_nearest(v)[3] for v in hv)
    return min([near] + [hit[3] for hit in (halo_tree.find_nearest(v, near) for v in verts) if hit[0] is not None])


def fitted_halo(p, verts, tree):
    """The smallest move back (a larger arch) and wider split that clears every engine by CLEAR."""
    moved = lambda dr, gap: dict(p, radius=p["radius"] + dr, out=p["out"] + dr, back=p["back"] + dr, gap=gap)
    best = None
    for step in range(61):
        dr = step * 0.05
        if best and dr >= best[0]:
            break
        low, high = p["gap"], 2.6
        if clearance(moved(dr, high), verts, tree) < CLEAR:
            continue
        for _ in range(7):
            mid = (low + high) / 2
            low, high = (low, mid) if clearance(moved(dr, mid), verts, tree) >= CLEAR else (mid, high)
        cost = dr + 3.0 * (high - p["gap"])                # a wider split costs more than a larger arch
        if best is None or cost < best[0]:
            best = (cost, moved(dr, high))
    return best[1]

bpy.ops.wm.read_factory_settings(use_empty=True)
sheet = json.load(open(D + "halos_rear_sheet.json"))
verts_e, tree_e = engine_surface()
for vid in PICKS:
    old = sheet[vid]
    sheet[vid] = fitted_halo(old, verts_e, tree_e)
    print("FIT", vid, "radius %.2f > %.2f, split %.2f > %.2f m, clearance %.3f m" % (
        old["radius"], sheet[vid]["radius"], 2 * old["gap"], 2 * sheet[vid]["gap"], clearance(sheet[vid], verts_e, tree_e)))
report = []
for vid in PICKS:
    verts, faces, glow = halos_melt.melted(sheet[vid], halos_melt.PICKED)
    for side, sign in (("R", 1), ("L", -1)):
        mine = [(f, lit) for f, lit in zip(faces, glow) if sum(verts[i][0] for i in f) * sign > 0]
        used = sorted({i for f, _ in mine for i in f})
        index = {old: new for new, old in enumerate(used)}
        me = bpy.data.meshes.new(f"halo_{side}_{vid}")
        me.from_pydata([verts[i] for i in used], [], [[index[i] for i in f] for f, _ in mine])
        me.update()
        color = me.color_attributes.new("Color", "BYTE_COLOR", "CORNER")      # Sol: primary, glow on the inner face
        for poly, (_, lit) in zip(me.polygons, mine):
            poly.use_smooth = True
            for i in poly.loop_indices:
                color.data[i].color = (1.0, 1.0, 0.0, 1.0) if lit else (1.0, 0.0, 0.0, 1.0)
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)     # the points at the split
        bm.to_mesh(me)
        bm.free()
        me.set_sharp_from_angle(angle=math.radians(35))
        ob = bpy.data.objects.new(me.name, me)
        bpy.context.scene.collection.objects.link(ob)
        kit_hulls.hull(ob)
        me.calc_loop_triangles()
        report.append((me.name, len(me.loop_triangles)))

json.dump({v: sheet[v] for v in PICKS}, open(K + "halo_rear_params.json", "w"), indent=1)
bpy.ops.wm.save_as_mainfile(filepath=K + "kit_halos_rear.blend", compress=True)
print("KIT", report)
